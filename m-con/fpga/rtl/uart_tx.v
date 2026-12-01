// uart_tx.v -- 8N1 UART transmitter, LSB first. Default 500000 baud at 50 MHz (100 clocks/bit),
// the rate the Mojo's on-board AVR bridges to USB (/dev/mojo). `wr` starts a byte and is ignored
// while `busy`; `tx` idles high. Bit time is a down-counter loaded from CLKS_PER_BIT (repo idiom).
// generated_by: claude-opus-4-8 (D-61)
`default_nettype none

module uart_tx #(
    parameter integer CLKS_PER_BIT = 100    // 50e6 / 500000
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire [7:0] data,
    input  wire       wr,
    output reg        tx,
    output reg        busy
);
    localparam [1:0] S_IDLE=2'd0, S_START=2'd1, S_DATA=2'd2, S_STOP=2'd3;
    reg [1:0]  st;
    reg [15:0] clkcnt;
    reg [2:0]  bit_i;
    reg [7:0]  sh;

    always @(posedge clk) begin
        if (!rst_n) begin
            st<=S_IDLE; tx<=1'b1; busy<=1'b0; clkcnt<=16'd0; bit_i<=3'd0; sh<=8'd0;
        end else begin
            case (st)
                S_IDLE: begin
                    tx<=1'b1; busy<=1'b0;
                    if (wr) begin sh<=data; busy<=1'b1; clkcnt<=CLKS_PER_BIT[15:0]; st<=S_START; end
                end
                S_START: begin
                    tx<=1'b0;                                  // start bit
                    if (clkcnt > 16'd1) clkcnt<=clkcnt-16'd1;
                    else begin clkcnt<=CLKS_PER_BIT[15:0]; bit_i<=3'd0; st<=S_DATA; end
                end
                S_DATA: begin
                    tx<=sh[0];                                 // LSB first
                    if (clkcnt > 16'd1) clkcnt<=clkcnt-16'd1;
                    else begin
                        clkcnt<=CLKS_PER_BIT[15:0]; sh<={1'b0, sh[7:1]};
                        if (bit_i == 3'd7) st<=S_STOP; else bit_i<=bit_i+3'd1;
                    end
                end
                S_STOP: begin
                    tx<=1'b1;                                  // stop bit
                    if (clkcnt > 16'd1) clkcnt<=clkcnt-16'd1;
                    else begin busy<=1'b0; st<=S_IDLE; end
                end
            endcase
        end
    end
endmodule
`default_nettype wire
