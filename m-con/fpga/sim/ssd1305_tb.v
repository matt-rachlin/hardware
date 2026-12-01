// ssd1305_tb.v -- self-checking testbench for the SSD1305 driver (Icarus Verilog).
//
// It models the panel side of the 8080 bus: a byte is latched on the rising edge of /WR while /CS
// is low, and D/C says command (0) or data (1). It builds the exact expected transaction stream --
// the 33-byte init sequence, then four page-addressed pages of 128 framebuffer bytes each, then the
// display-on command -- and checks every write the driver emits against it, failing on the first
// mismatch. The framebuffer is a synchronous memory with a known pattern, so the data phase is
// checked byte for byte.
//
// generated_by: claude-fable-5-1 (D-61)
`default_nettype none
`timescale 1ns/1ps

module ssd1305_tb;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    always #10 clk = ~clk;            // 50 MHz

    // DUT connections
    wire [8:0] fb_addr;
    reg  [7:0] fb_data;
    wire [7:0] oled_db;
    wire       oled_wr_n, oled_cs_n, oled_dc, oled_res_n, frame_tick;

    ssd1305 #(.WR_LOW(2), .WR_HIGH(2), .CS_SU(2), .RES_LOW(3), .RES_WAIT(3), .COL_START(8'h00)) dut (
        .clk(clk), .rst_n(rst_n),
        .fb_addr(fb_addr), .fb_data(fb_data),
        .oled_db(oled_db), .oled_wr_n(oled_wr_n), .oled_cs_n(oled_cs_n),
        .oled_dc(oled_dc), .oled_res_n(oled_res_n), .frame_tick(frame_tick));

    // synchronous framebuffer with a known pattern: byte i = i mod 256
    reg [7:0] fbmem [0:511];
    integer i;
    initial for (i = 0; i < 512; i = i + 1) fbmem[i] = i[7:0];
    always @(posedge clk) fb_data <= fbmem[fb_addr];

    // ---- expected transaction stream ----
    localparam integer TOTAL = 33 + 4*(3+128) + 1;   // init + 4 pages(3 cmd + 128 data) + display-on
    reg        exp_dc [0:1023];
    reg  [7:0] exp_db [0:1023];

    function [7:0] init_byte(input [7:0] k);
        case (k)
            8'd0: init_byte=8'hAE; 8'd1: init_byte=8'hD5; 8'd2: init_byte=8'h10;
            8'd3: init_byte=8'hA8; 8'd4: init_byte=8'h1F; 8'd5: init_byte=8'hD3; 8'd6: init_byte=8'h00;
            8'd7: init_byte=8'h40; 8'd8: init_byte=8'hAD; 8'd9: init_byte=8'h8E;
            8'd10:init_byte=8'hD8; 8'd11:init_byte=8'h05; 8'd12:init_byte=8'h20; 8'd13:init_byte=8'h02;
            8'd14:init_byte=8'hA1; 8'd15:init_byte=8'hC8; 8'd16:init_byte=8'hDA; 8'd17:init_byte=8'h12;
            8'd18:init_byte=8'h91; 8'd19:init_byte=8'h3F; 8'd20:init_byte=8'h3F; 8'd21:init_byte=8'h3F; 8'd22:init_byte=8'h3F;
            8'd23:init_byte=8'h81; 8'd24:init_byte=8'hBF; 8'd25:init_byte=8'h82; 8'd26:init_byte=8'hBF;
            8'd27:init_byte=8'hD9; 8'd28:init_byte=8'hD2; 8'd29:init_byte=8'hDB; 8'd30:init_byte=8'h08;
            8'd31:init_byte=8'hA4; 8'd32:init_byte=8'hA6; default: init_byte=8'hE3;
        endcase
    endfunction

    integer k, pg, cc;
    initial begin
        k = 0;
        for (i = 0; i < 33; i = i + 1) begin exp_dc[k]=1'b0; exp_db[k]=init_byte(i[7:0]); k=k+1; end
        for (pg = 0; pg < 4; pg = pg + 1) begin
            exp_dc[k]=1'b0; exp_db[k]=8'hB0 | pg[7:0]; k=k+1;   // set page
            exp_dc[k]=1'b0; exp_db[k]=8'h00;           k=k+1;   // lower column (COL_START=0)
            exp_dc[k]=1'b0; exp_db[k]=8'h10;           k=k+1;   // higher column
            for (cc = 0; cc < 128; cc = cc + 1) begin
                exp_dc[k]=1'b1; exp_db[k]=fbmem[pg*128+cc]; k=k+1;   // data
            end
        end
        exp_dc[k]=1'b0; exp_db[k]=8'hAF; k=k+1;                // display on
    end

    // ---- monitor: capture on the rising edge of /WR while /CS low, check against expected ----
    reg        prev_wr = 1'b1;
    reg        saw_res_low = 1'b0;
    integer    nchk = 0;
    integer    fails = 0;

    always @(posedge clk) begin
        if (oled_res_n == 1'b0) saw_res_low <= 1'b1;
        prev_wr <= oled_wr_n;
        if (prev_wr == 1'b0 && oled_wr_n == 1'b1 && oled_cs_n == 1'b0) begin
            if (nchk < TOTAL) begin
                if (oled_dc !== exp_dc[nchk] || oled_db !== exp_db[nchk]) begin
                    $display("FAIL txn %0d: got dc=%b db=0x%02h, expected dc=%b db=0x%02h",
                             nchk, oled_dc, oled_db, exp_dc[nchk], exp_db[nchk]);
                    fails = fails + 1;
                    $finish;
                end
                nchk = nchk + 1;
                if (nchk == TOTAL) begin
                    if (!saw_res_low) begin
                        $display("FAIL: /RES was never asserted low before init");
                        $finish;
                    end
                    $display("PASS: reset seen, and all %0d 8080 writes matched", TOTAL);
                    $display("      (33 init commands + 4 pages x 128 data + display-on)");
                    $finish;
                end
            end
        end
    end

    // timeout guard
    initial begin
        #2000000;
        $display("FAIL: timeout after %0d of %0d transactions", nchk, TOTAL);
        $finish;
    end

    // release reset after a few cycles
    initial begin
        repeat (4) @(posedge clk);
        rst_n <= 1'b1;
    end
endmodule
`default_nettype wire
