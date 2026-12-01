// ds3231.v -- DS3231 RTC reader for m-con's Mojo nexus node, moving the clock/temperature the `net`
// Uno read with RTClib onto the FPGA. It drives i2c_master to read registers 0x00..0x12 in one
// auto-incrementing burst (I2C address 0x68), then decodes the BCD time, the oscillator-stop flag,
// and the temperature -- the same fields `net` used (time, temperature, OSF/lostPower). Reads refresh
// continuously; set-time and the alarm interrupt are the next increment.
//
// Register map (Maxim/ADI DS3231): 0x00 sec, 0x01 min, 0x02 hour, 0x04 date, 0x05 month, 0x06 year
// (all BCD); 0x0F status (bit7 = OSF); 0x11 temp MSB (signed C), 0x12 temp LSB (bits[7:6] = 0.25 C).
//
// generated_by: claude-fable-5-1 (D-61)
`default_nettype none

module ds3231 #(
    parameter integer QUARTER = 125,       // i2c_master bit-quarter, clk/(4*fscl)
    parameter integer REFRESH = 2000000    // idle cycles between reads (~40 ms at 50 MHz); TB overrides
)(
    input  wire        clk,
    input  wire        rst_n,
    // open-drain I2C to the DS3231 (top ties these to IOBUFs)
    output wire        scl_oe,
    output wire        sda_oe,
    input  wire        sda_i,
    // decoded outputs, latched when `tick` pulses
    output reg  [7:0]  sec,       // 0..59  (BCD-decoded to binary)
    output reg  [7:0]  min,       // 0..59
    output reg  [7:0]  hour,      // 0..23 (24h assumed)
    output reg  [7:0]  date,      // 1..31
    output reg  [7:0]  month,     // 1..12
    output reg  [7:0]  year,      // 0..99
    output reg         osf,       // oscillator-stop flag (1 = lost time)
    output reg signed [9:0] temp_q, // temperature in 0.25 C units (signed): temp_C*4
    output reg         tick,      // one-cycle pulse when a fresh reading is latched
    output reg         i2c_err    // a byte was not acked
);
    localparam [6:0] ADDR = 7'h68;

    function [7:0] bcd2bin(input [7:0] b);
        bcd2bin = ({4'd0, b[7:4]} * 8'd10) + {4'd0, b[3:0]};
    endfunction

    // ---- i2c_master ----
    reg  [1:0] i_op;
    reg        i_go, i_nack;
    reg  [7:0] i_wr;
    wire       i_busy, i_done, i_ackn;
    wire [7:0] i_rd;
    localparam [1:0] OP_START=2'd0, OP_STOP=2'd1, OP_WRITE=2'd2, OP_READ=2'd3;
    i2c_master #(.QUARTER(QUARTER)) u_i2c (
        .clk(clk), .rst_n(rst_n), .op(i_op), .go(i_go), .wr_byte(i_wr), .rd_nack(i_nack),
        .busy(i_busy), .done(i_done), .rd_byte(i_rd), .ack_n(i_ackn),
        .scl_oe(scl_oe), .sda_oe(sda_oe), .sda_i(sda_i));

    reg [7:0]  regs [0:18];       // 0x00..0x12
    reg [4:0]  ridx;
    reg [31:0] wait_cnt;

    localparam [3:0] S_START=4'd1, S_ADDRW=4'd2, S_REG=4'd3, S_RSTART=4'd4, S_ADDRR=4'd5,
                     S_READ=4'd6, S_STOP=4'd7, S_LATCH=4'd8, S_WAIT=4'd9;
    reg [3:0] st;
    reg       pend;

    // issue one i2c primitive (op/byte/nack); the caller then waits for i_done
    task issue(input [1:0] o, input [7:0] d, input n);
        begin i_op <= o; i_wr <= d; i_nack <= n; i_go <= 1'b1; pend <= 1'b1; end
    endtask

    always @(posedge clk) begin
        if (!rst_n) begin
            st <= S_START; pend <= 1'b0; i_go <= 1'b0; ridx <= 5'd0; tick <= 1'b0; i2c_err <= 1'b0;
            i_op <= OP_START; i_wr <= 8'h00; i_nack <= 1'b0; wait_cnt <= 32'd0;
            sec<=8'd0; min<=8'd0; hour<=8'd0; date<=8'd0; month<=8'd0; year<=8'd0; osf<=1'b0; temp_q<=10'sd0;
        end else begin
            i_go <= 1'b0; tick <= 1'b0;
            case (st)
                S_START:  if (!pend && !i_busy) issue(OP_START, 8'h00, 1'b0);
                          else if (pend && i_done) begin pend<=1'b0; st<=S_ADDRW; end
                S_ADDRW:  if (!pend && !i_busy) issue(OP_WRITE, {ADDR,1'b0}, 1'b0);   // 0xD0 (write)
                          else if (pend && i_done) begin pend<=1'b0; if (i_ackn) i2c_err<=1'b1; st<=S_REG; end
                S_REG:    if (!pend && !i_busy) issue(OP_WRITE, 8'h00, 1'b0);          // set pointer to 0x00
                          else if (pend && i_done) begin pend<=1'b0; if (i_ackn) i2c_err<=1'b1; st<=S_RSTART; end
                S_RSTART: if (!pend && !i_busy) issue(OP_START, 8'h00, 1'b0);          // repeated start
                          else if (pend && i_done) begin pend<=1'b0; st<=S_ADDRR; end
                S_ADDRR:  if (!pend && !i_busy) issue(OP_WRITE, {ADDR,1'b1}, 1'b0);    // 0xD1 (read)
                          else if (pend && i_done) begin pend<=1'b0; if (i_ackn) i2c_err<=1'b1; ridx<=5'd0; st<=S_READ; end
                S_READ:   if (!pend && !i_busy) issue(OP_READ, 8'h00, (ridx==5'd18)); // NACK the last byte
                          else if (pend && i_done) begin
                              pend<=1'b0; regs[ridx] <= i_rd;
                              if (ridx==5'd18) st<=S_STOP; else ridx<=ridx+5'd1;
                          end
                S_STOP:   if (!pend && !i_busy) issue(OP_STOP, 8'h00, 1'b0);
                          else if (pend && i_done) begin pend<=1'b0; st<=S_LATCH; end
                S_LATCH: begin
                    sec    <= bcd2bin(regs[0]  & 8'h7F);
                    min    <= bcd2bin(regs[1]  & 8'h7F);
                    hour   <= bcd2bin(regs[2]  & 8'h3F);
                    date   <= bcd2bin(regs[4]  & 8'h3F);
                    month  <= bcd2bin(regs[5]  & 8'h1F);
                    year   <= bcd2bin(regs[6]);
                    osf    <= regs[15][7];
                    temp_q <= $signed({regs[17], regs[18][7:6]});   // temp_C * 4, sign-extended
                    tick   <= 1'b1;
                    wait_cnt <= 32'd0;
                    st <= S_WAIT;
                end
                S_WAIT: if (wait_cnt >= REFRESH-1) st <= S_START;
                        else wait_cnt <= wait_cnt + 32'd1;
                default: st <= S_START;
            endcase
        end
    end
endmodule
`default_nettype wire
