// hcms_display.v -- driver for a Broadcom HCMS-29xx (e.g. HCMS-2911) 4-character 5x7 LED display,
// attached to the Mojo nexus. Displays four decimal digits d0..d3 (left to right).
//
// Wiring (owner's call): the display's LOGIC supply runs at 3.3 V, so the FPGA drives DIN/CLK/RS/CE/
// RESET/BLANK directly with no level shifting; only VB (the LED anode supply) is 5 V. BLANK is tied
// low here (never blanked).
//
// Protocol (HCMS-29xx datasheet): data shifts in on DIN, MSB first, sampled on the rising CLK edge,
// while CE is low; RS selects the control register (1) or the 160-bit dot register (0); CE high
// latches. Control Word 0 = {D7=0, D6=1 wake, D5:D4 peak current, D3:D0 PWM} -> 0x7F is wake + full
// brightness. The dot register is 20 column-bytes (4 chars x 5 columns), left character first; in a
// column byte the top row is the MSB and the bottom (row 0) latch is unused, so byte = {rows, 1'b0}.
// RESET sets the control register low (sleep), so we pulse RESET then load CW0 to wake it. CLK is
// generated at ~1 MHz (<= the 5 MHz max) from the 50 MHz clock.
//
// generated_by: claude-opus-4-8 (D-61)
`default_nettype none

module hcms_display #(
    parameter integer CLKDIV   = 25,   // 50 MHz / (2*25) = 1 MHz serial clock
    parameter integer RST_LOW  = 1000, // hold /RESET low this many clocks (~20 us)
    parameter integer RST_DONE = 50000 // release + settle before loading (~1 ms); TB overrides
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire [3:0] d0, d1, d2, d3,  // four digits, 0..9, left to right
    input  wire       load,            // pulse to (re)load the dot register with the current digits
    output reg        hcms_din,
    output reg        hcms_clk,
    output reg        hcms_rs,
    output reg        hcms_ce_n,
    output reg        hcms_rst_n,
    output wire       hcms_blank
);
    assign hcms_blank = 1'b0;          // never blank

    // ---- 5x7 digit font: 5 columns per digit, 7-bit column, bit0 = TOP row (classic font5x7) ----
    // Pure function of its arguments only (so yosys is happy).
    function [6:0] fcol(input [3:0] digit, input [2:0] col);
        reg [34:0] g;                  // col0 in g[34:28] ... col4 in g[6:0]
        begin
            case (digit)
                4'd0: g = {7'h3E,7'h51,7'h49,7'h45,7'h3E};
                4'd1: g = {7'h00,7'h42,7'h7F,7'h40,7'h00};
                4'd2: g = {7'h42,7'h61,7'h51,7'h49,7'h46};
                4'd3: g = {7'h21,7'h41,7'h45,7'h4B,7'h31};
                4'd4: g = {7'h18,7'h14,7'h12,7'h7F,7'h10};
                4'd5: g = {7'h27,7'h45,7'h45,7'h45,7'h39};
                4'd6: g = {7'h3C,7'h4A,7'h49,7'h49,7'h30};
                4'd7: g = {7'h01,7'h71,7'h09,7'h05,7'h03};
                4'd8: g = {7'h36,7'h49,7'h49,7'h49,7'h36};
                4'd9: g = {7'h06,7'h49,7'h49,7'h29,7'h1E};
                default: g = 35'd0;
            endcase
            case (col)
                3'd0: fcol = g[34:28];
                3'd1: fcol = g[27:21];
                3'd2: fcol = g[20:14];
                3'd3: fcol = g[13:7];
                default: fcol = g[6:0];
            endcase
        end
    endfunction

    // ---- build the 20 dot bytes from the four digits (combinational) ----
    // position p = 0..19; character = p/5 (0 leftmost), column = p%5. Reverse the 7 font rows so the
    // top row is the MSB and the unused bottom latch is bit0: byte = {f[0..6], 1'b0}.
    reg  [7:0] dot [0:19];
    integer p;
    reg  [3:0] dv;
    reg  [6:0] f;
    always @* begin
        for (p = 0; p < 20; p = p + 1) begin
            case (p / 5)
                0: dv = d0; 1: dv = d1; 2: dv = d2; default: dv = d3;
            endcase
            /* verilator lint_off WIDTHTRUNC */
            f = fcol(dv, (p % 5));          // p%5 is 0..4, fits the 3-bit column argument
            /* verilator lint_on WIDTHTRUNC */
            dot[p] = {f[0], f[1], f[2], f[3], f[4], f[5], f[6], 1'b0};
        end
    end

    // ---- serial shift-out FSM ----
    localparam [2:0] S_RST=3'd0, S_CW=3'd1, S_DOT=3'd2, S_LATCH=3'd3, S_HOLD=3'd4;
    reg [2:0]  st;
    reg [15:0] rstcnt;
    reg [7:0]  cur;                    // byte being shifted, MSB first
    reg [2:0]  bitc;
    reg [4:0]  bytec;                  // 0..19 for the dot register
    reg [7:0]  div;
    reg        phase;                  // 0 = CLK low / DIN setup, 1 = CLK high (sample)
    reg        is_ctrl;

    wire tick = (div == CLKDIV[7:0] - 8'd1);

    task begin_byte(input [7:0] b);    // load a new byte, CLK low, present its MSB
        begin cur <= b; bitc <= 3'd0; div <= 8'd0; phase <= 1'b0; hcms_clk <= 1'b0; hcms_din <= b[7]; end
    endtask

    always @(posedge clk) begin
        if (!rst_n) begin
            st <= S_RST; rstcnt <= 16'd0; hcms_rst_n <= 1'b0; hcms_ce_n <= 1'b1; hcms_rs <= 1'b0;
            hcms_clk <= 1'b0; hcms_din <= 1'b0; div <= 8'd0; phase <= 1'b0; bitc <= 3'd0;
            bytec <= 5'd0; cur <= 8'd0; is_ctrl <= 1'b0;
        end else begin
            case (st)
                S_RST: begin
                    hcms_ce_n <= 1'b1; hcms_clk <= 1'b0;
                    if (rstcnt < RST_DONE[15:0]) begin rstcnt <= rstcnt + 16'd1; hcms_rst_n <= (rstcnt >= RST_LOW[15:0]); end
                    else begin
                        hcms_rst_n <= 1'b1; hcms_rs <= 1'b1; hcms_ce_n <= 1'b0; is_ctrl <= 1'b1;
                        begin_byte(8'h7F); st <= S_CW;              // Control Word 0: wake + full brightness
                    end
                end
                S_CW: if (!tick) div <= div + 8'd1;
                      else begin
                          div <= 8'd0; phase <= ~phase;
                          if (!phase) hcms_clk <= 1'b1;             // rising: display samples DIN
                          else begin
                              hcms_clk <= 1'b0;
                              if (bitc == 3'd7) st <= S_LATCH;
                              else begin bitc <= bitc + 3'd1; hcms_din <= cur[6 - bitc]; end
                          end
                      end
                S_DOT: if (!tick) div <= div + 8'd1;
                       else begin
                           div <= 8'd0; phase <= ~phase;
                           if (!phase) hcms_clk <= 1'b1;
                           else begin
                               hcms_clk <= 1'b0;
                               if (bitc == 3'd7) begin
                                   if (bytec == 5'd19) st <= S_LATCH;
                                   else begin bytec <= bytec + 5'd1; begin_byte(dot[bytec + 5'd1]); end
                               end else begin bitc <= bitc + 3'd1; hcms_din <= cur[6 - bitc]; end
                           end
                       end
                S_LATCH: begin
                    hcms_ce_n <= 1'b1; hcms_clk <= 1'b0;
                    if (div < 8'd10) div <= div + 8'd1;            // hold CE high to latch
                    else begin
                        div <= 8'd0;
                        if (is_ctrl) begin                          // next: load the dot register
                            is_ctrl <= 1'b0; hcms_rs <= 1'b0; hcms_ce_n <= 1'b0;
                            bytec <= 5'd0; begin_byte(dot[0]); st <= S_DOT;
                        end else st <= S_HOLD;
                    end
                end
                S_HOLD: if (load) begin
                    hcms_rs <= 1'b0; hcms_ce_n <= 1'b0; bytec <= 5'd0;
                    begin_byte(dot[0]); st <= S_DOT;
                end
                default: st <= S_RST;
            endcase
        end
    end
endmodule
`default_nettype wire
