// fm16w08.v -- parallel controller for the FM16W08 (8K x 8, 2.7-5.5 V, SRAM-like F-RAM).
//
// One transaction per `start`: `we`=1 writes `wdata` at `addr`, `we`=0 reads into `rdata`.
// WE-controlled write, OE-controlled read; /CE is asserted for the access and released after for a
// clean precharge. Each phase runs a parameterised number of 50 MHz clocks (down-counted, the repo
// idiom), sized well past the datasheet minima (tACE <= 80 ns, tOE <= 15 ns, tWP >= 50 ns, tAH 15 ns,
// tPC >= 65 ns, tRC/tWC 145 ns); the testbench shrinks them. The DQ bus is tri-stated except during
// writes; on reads the controller floats it and the FRAM drives (with /OE low).
//
// generated_by: claude-opus-4-8 (D-61)
`default_nettype none

module fm16w08 #(
    parameter integer T_SETUP  = 2,    // address + /CE (+ write data) settle before /OE|/WE active
    parameter integer T_ACTIVE = 8,    // read: 160 ns >= tACE(80) + tOE; write: 160 ns >= tWP(50)
    parameter integer T_HOLD   = 2,    // 40 ns >= tAH(15)/tDH(0) after /WE|/OE deassert
    parameter integer T_PRE    = 4     // 80 ns >= tPC(65): /CE high between accesses
)(
    input  wire        clk,
    input  wire        rst_n,
    // command interface
    input  wire        start,          // 1-clock pulse; ignored unless idle
    input  wire        we,             // 1 = write, 0 = read
    input  wire [12:0] addr,
    input  wire [7:0]  wdata,
    output reg  [7:0]  rdata,
    output reg         done,           // 1-clock pulse when the transaction completes
    output wire        busy,
    // physical bus to the FM16W08
    output reg  [12:0] a,
    inout  wire [7:0]  dq,
    output reg         ce_n,
    output reg         oe_n,
    output reg         we_n
);
    localparam [2:0] S_IDLE=3'd0, S_SETUP=3'd1, S_ACT=3'd2, S_HOLD=3'd3, S_PRE=3'd4;
    reg [2:0]  st;
    reg [15:0] cnt;               // phase down-counter (loaded from a T_* param, counts to 1)
    reg        we_lat, dq_oe;
    reg [7:0]  dout;

    assign dq   = dq_oe ? dout : 8'bz;    // drive only during writes; float for reads
    assign busy = (st != S_IDLE);

    always @(posedge clk) begin
        if (!rst_n) begin
            st<=S_IDLE; cnt<=16'd0; done<=1'b0; rdata<=8'd0; a<=13'd0;
            ce_n<=1'b1; oe_n<=1'b1; we_n<=1'b1; dq_oe<=1'b0; dout<=8'd0; we_lat<=1'b0;
        end else begin
            done <= 1'b0;
            case (st)
                S_IDLE: if (start) begin
                    a<=addr; we_lat<=we; dout<=wdata;
                    ce_n<=1'b0;                    // select
                    oe_n<=we ? 1'b1 : 1'b0;        // read: enable FRAM output; write: keep it off
                    dq_oe<=we;                     // write: drive data now (>= tDS before /WE rises)
                    we_n<=1'b1;
                    cnt<=T_SETUP[15:0]; st<=S_SETUP;
                end
                S_SETUP: if (cnt > 16'd1) cnt<=cnt-16'd1;
                    else begin
                        if (we_lat) we_n<=1'b0;    // begin the WE-controlled write pulse
                        cnt<=T_ACTIVE[15:0]; st<=S_ACT;
                    end
                S_ACT: if (cnt > 16'd1) cnt<=cnt-16'd1;
                    else begin
                        if (we_lat) we_n<=1'b1;    // rising edge latches the write
                        else begin rdata<=dq; oe_n<=1'b1; end   // data valid by now (>= tACE)
                        cnt<=T_HOLD[15:0]; st<=S_HOLD;
                    end
                S_HOLD: if (cnt > 16'd1) cnt<=cnt-16'd1;
                    else begin
                        dq_oe<=1'b0;               // release the bus (data held past /WE rising)
                        ce_n<=1'b1;                // deselect -> precharge
                        cnt<=T_PRE[15:0]; st<=S_PRE;
                    end
                S_PRE: if (cnt > 16'd1) cnt<=cnt-16'd1;
                    else begin done<=1'b1; st<=S_IDLE; end
                default: st<=S_IDLE;
            endcase
        end
    end
endmodule
`default_nettype wire
