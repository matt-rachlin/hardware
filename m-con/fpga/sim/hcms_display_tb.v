// hcms_display_tb.v -- capture the HCMS serial stream and check the control word + dot bytes.
// Samples DIN on each rising CLK while CE is low, assembles bytes (MSB first), and checks that the
// first byte is Control Word 0 = 0x7F (RS=1) and the dot register that follows (RS=0) is the digits.
// generated_by: claude-opus-4-8 (D-61)
`default_nettype none
`timescale 1ns/1ps

module hcms_display_tb;
    reg clk = 1'b0; always #10 clk = ~clk;      // 50 MHz
    reg rst_n = 1'b0;

    reg [3:0] d0, d1, d2, d3;                    // set after t=0 so the combinational @* fires
    initial begin #1 d0 = 4'd8; d1 = 4'd1; d2 = 4'd2; d3 = 4'd3; end   // 8 = non-trivial first column
    reg load = 1'b0;
    wire din, sclk, rs, ce_n, drst_n, blank;

    hcms_display #(.CLKDIV(2), .RST_LOW(2), .RST_DONE(6)) dut (
        .clk(clk), .rst_n(rst_n), .d0(d0), .d1(d1), .d2(d2), .d3(d3), .load(load),
        .hcms_din(din), .hcms_clk(sclk), .hcms_rs(rs), .hcms_ce_n(ce_n),
        .hcms_rst_n(drst_n), .hcms_blank(blank));

    // capture bytes: sample DIN on rising CLK while CE low, MSB first
    reg [7:0] cap = 8'd0; integer capbits = 0;
    reg [7:0] bytes [0:31]; reg rsbit [0:31]; integer nbytes = 0;
    reg prev = 1'b0;
    always @(posedge clk) begin
        prev <= sclk;
        if (!ce_n && sclk && !prev) begin        // rising SCK edge, CE asserted
            cap = {cap[6:0], din};
            capbits = capbits + 1;
            if (capbits == 8) begin
                if (nbytes < 32) begin bytes[nbytes] = cap; rsbit[nbytes] = rs; end
                nbytes = nbytes + 1; capbits = 0;
            end
        end
    end

    integer errors = 0;
    task chk(input [31:0] got, input [31:0] exp, input [127:0] what);
        if (got !== exp) begin $display("FAIL %0s: got 0x%0h expected 0x%0h", what, got, exp); errors = errors + 1; end
    endtask

    initial begin
        repeat (4) @(posedge clk); rst_n <= 1'b1;
        wait (nbytes >= 21);                     // 1 control word + 20 dot bytes
        repeat (20) @(posedge clk);
        chk(nbytes, 21, "byte count");
        chk({7'd0, rsbit[0]}, 1, "CW is control (RS=1)");
        chk(bytes[0], 8'h7F, "control word 0");
        chk({7'd0, rsbit[1]}, 0, "dots are data (RS=0)");
        // digit 8, column 0: font 0x36 -> reversed+shifted -> 0x6C
        chk(bytes[1], 8'h6C, "first dot byte (digit 8, col 0)");
        if (errors == 0) $display("PASS: HCMS control word 0x7F then 20 dot bytes; digit-8 col0 = 0x6C");
        else             $display("FAIL: %0d error(s)", errors);
        $finish;
    end
    initial begin #2000000; $display("FAIL: timeout at nbytes=%0d", nbytes); $finish; end
endmodule
`default_nettype wire
