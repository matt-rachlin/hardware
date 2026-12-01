// oled_wr8080.v -- one timed 8080-mode byte write to an SSD1305-class parallel display.
//
// A write is: CS low, D/C set (0=command, 1=data), the byte on DB[7:0], /WR low then high -- the
// byte is latched on the RISING edge of /WR -- then CS high. /RD is tied high on the board
// (write-only). Timing is in FPGA clock cycles, parameterised to meet the controller's write
// pulse and cycle minima. Used by ssd1305.v; kept separate so it can be reused and linted alone.
//
// generated_by: claude-fable-5-1 (D-61)
`default_nettype none

module oled_wr8080 #(
    parameter integer WR_LOW  = 4,   // /WR held low (>= controller write-low pulse)
    parameter integer WR_HIGH = 4,   // /WR high before releasing CS (pads the write cycle)
    parameter integer CS_SU   = 2    // CS setup before /WR, and hold after
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       start,         // pulse to begin a write; ignored while busy
    input  wire       dc,            // 0 = command, 1 = data
    input  wire [7:0] data,
    output reg        busy,
    output reg        done,          // one-cycle pulse when the write completes
    output reg  [7:0] oled_db,
    output reg        oled_wr_n,
    output reg        oled_cs_n,
    output reg        oled_dc
);
    localparam [2:0] S_IDLE=3'd0, S_SU=3'd1, S_LOW=3'd2, S_HIGH=3'd3, S_HOLD=3'd4;
    reg [2:0]  st;
    reg [15:0] cnt;
    always @(posedge clk) begin      // synchronous reset (Xilinx-recommended for Spartan-6)
        if (!rst_n) begin
            st <= S_IDLE; busy <= 1'b0; done <= 1'b0;
            oled_db <= 8'h00; oled_wr_n <= 1'b1; oled_cs_n <= 1'b1; oled_dc <= 1'b0; cnt <= 16'd0;
        end else begin
            done <= 1'b0;
            case (st)
                S_IDLE: begin
                    oled_wr_n <= 1'b1; oled_cs_n <= 1'b1;
                    if (start) begin
                        busy <= 1'b1; oled_dc <= dc; oled_db <= data; oled_cs_n <= 1'b0;
                        cnt <= CS_SU[15:0]; st <= S_SU;
                    end else busy <= 1'b0;
                end
                S_SU:   if (cnt > 16'd1) cnt <= cnt - 16'd1;
                        else begin oled_wr_n <= 1'b0; cnt <= WR_LOW[15:0];  st <= S_LOW;  end
                S_LOW:  if (cnt > 16'd1) cnt <= cnt - 16'd1;
                        else begin oled_wr_n <= 1'b1; cnt <= WR_HIGH[15:0]; st <= S_HIGH; end // rising edge latches
                S_HIGH: if (cnt > 16'd1) cnt <= cnt - 16'd1;
                        else begin oled_cs_n <= 1'b1; cnt <= CS_SU[15:0];   st <= S_HOLD; end
                S_HOLD: if (cnt > 16'd1) cnt <= cnt - 16'd1;
                        else begin busy <= 1'b0; done <= 1'b1; st <= S_IDLE; end
                default: st <= S_IDLE;
            endcase
        end
    end
endmodule
`default_nettype wire
