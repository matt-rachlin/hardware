// mojo_top_tb.v -- integration test for mojo_top: the framebuffer border pattern must reach the
// SSD1305 8080 bus correctly, after the init sequence, with display-on at the end. Icarus Verilog.
// generated_by: claude-fable-5-1 (D-61)
`default_nettype none
`timescale 1ns/1ps

module mojo_top_tb;
    reg clk = 1'b0, rst_n = 1'b0;
    always #10 clk = ~clk;                 // 50 MHz

    wire [7:0] oled_db;
    wire       oled_wr_n, oled_cs_n, oled_dc, oled_res_n;
    tri1       scl, sda;   // DS3231 I2C, pulled high; no slave here so the RTC path just idles

    // short reset/timing so the sim is quick
    mojo_top #(.RES_LOW(3), .RES_WAIT(3), .WR_LOW(2), .WR_HIGH(2), .CS_SU(2)) dut (
        .clk(clk), .rst_n(rst_n),
        .oled_db(oled_db), .oled_wr_n(oled_wr_n), .oled_cs_n(oled_cs_n),
        .oled_dc(oled_dc), .oled_res_n(oled_res_n),
        .spi_sck(1'b0), .spi_cs_n(1'b1), .spi_mosi(1'b0),    // SPI idle -> host inactive -> meters free-run
        .scl(scl), .sda(sda));

    // The pattern mojo_top emits for the FIRST frame: the meter levels reset to BAR_L (empty bars),
    // so every meter shows just its frame -- end caps at columns 4 and 123, top+bottom rails between,
    // margins blank. Later frames animate; the first is deterministic, which is what we check here.
    function [7:0] fbbyte(input integer pg, input integer cc);
        begin
            if (cc < 4 || cc > 123)         fbbyte = 8'h00;   // margins
            else if (cc == 4 || cc == 123)  fbbyte = 8'h7F;   // end caps (full 7 px)
            else                            fbbyte = 8'h41;   // rails only (rows 0 and 6)
        end
    endfunction

    function [7:0] init_byte(input [7:0] k);
        case (k)
            8'd0:init_byte=8'hAE;8'd1:init_byte=8'hD5;8'd2:init_byte=8'h10;8'd3:init_byte=8'hA8;8'd4:init_byte=8'h1F;
            8'd5:init_byte=8'hD3;8'd6:init_byte=8'h00;8'd7:init_byte=8'h40;8'd8:init_byte=8'hAD;8'd9:init_byte=8'h8E;
            8'd10:init_byte=8'hD8;8'd11:init_byte=8'h05;8'd12:init_byte=8'h20;8'd13:init_byte=8'h02;8'd14:init_byte=8'hA1;
            8'd15:init_byte=8'hC8;8'd16:init_byte=8'hDA;8'd17:init_byte=8'h12;8'd18:init_byte=8'h91;8'd19:init_byte=8'h3F;
            8'd20:init_byte=8'h3F;8'd21:init_byte=8'h3F;8'd22:init_byte=8'h3F;8'd23:init_byte=8'h81;8'd24:init_byte=8'hBF;
            8'd25:init_byte=8'h82;8'd26:init_byte=8'hBF;8'd27:init_byte=8'hD9;8'd28:init_byte=8'hD2;8'd29:init_byte=8'hDB;
            8'd30:init_byte=8'h08;8'd31:init_byte=8'hA4;8'd32:init_byte=8'hA6;default:init_byte=8'hE3;
        endcase
    endfunction

    localparam integer TOTAL = 33 + 4*(3+128) + 1;
    reg        exp_dc [0:1023];
    reg  [7:0] exp_db [0:1023];
    integer k, pg, cc;
    initial begin
        k = 0;
        for (k = 0; k < 33; k = k + 1) begin exp_dc[k]=1'b0; exp_db[k]=init_byte(k[7:0]); end
        for (pg = 0; pg < 4; pg = pg + 1) begin
            exp_dc[k]=1'b0; exp_db[k]=8'hB0|pg[7:0]; k=k+1;
            exp_dc[k]=1'b0; exp_db[k]=8'h04;         k=k+1;   // lower col nibble = COL_START(4)
            exp_dc[k]=1'b0; exp_db[k]=8'h10;         k=k+1;   // higher col nibble = 0
            for (cc = 0; cc < 128; cc = cc + 1) begin exp_dc[k]=1'b1; exp_db[k]=fbbyte(pg,cc); k=k+1; end
        end
        exp_dc[k]=1'b0; exp_db[k]=8'hAF; k=k+1;
    end

    reg     prev_wr = 1'b1, saw_res_low = 1'b0;
    integer nchk = 0;
    always @(posedge clk) begin
        if (oled_res_n == 1'b0) saw_res_low <= 1'b1;
        prev_wr <= oled_wr_n;
        if (prev_wr == 1'b0 && oled_wr_n == 1'b1 && oled_cs_n == 1'b0) begin
            if (nchk < TOTAL) begin
                if (oled_dc !== exp_dc[nchk] || oled_db !== exp_db[nchk]) begin
                    $display("FAIL txn %0d: got dc=%b db=0x%02h, expected dc=%b db=0x%02h",
                             nchk, oled_dc, oled_db, exp_dc[nchk], exp_db[nchk]);
                    $finish;
                end
                nchk = nchk + 1;
                if (nchk == TOTAL) begin
                    if (!saw_res_low) begin $display("FAIL: /RES never asserted"); $finish; end
                    $display("PASS: reset + init + meter frame (COL_START=4) + display-on, %0d writes matched", TOTAL);
                    $finish;
                end
            end
        end
    end

    initial begin #2000000; $display("FAIL: timeout at %0d/%0d", nchk, TOTAL); $finish; end
    initial begin repeat (4) @(posedge clk); rst_n <= 1'b1; end
endmodule
`default_nettype wire
