// spi_regs_tb.v -- drive spi_regs at the byte level: writes to meters/HCMS, host_active, ID readback.
// generated_by: claude-opus-4-8 (D-61)
`default_nettype none
`timescale 1ns/1ps

module spi_regs_tb;
    reg clk = 1'b0; always #10 clk = ~clk;
    reg rst_n = 1'b0;
    reg [7:0] rx_data = 8'd0; reg rx_stb = 1'b0, cs_start = 1'b0, cs_active = 1'b0;
    wire [7:0] tx_data;
    wire [6:0] meter0, meter1, meter2, meter3;
    wire [3:0] hdig0, hdig1, hdig2, hdig3;
    wire hcms_load, host_active;
    reg [7:0] rtc_sec=8'd45, rtc_min=8'd30, rtc_hour=8'd12, rtc_date=8'd27, rtc_month=8'd9, rtc_year=8'd26;
    reg rtc_osf=1'b0, rtc_err=1'b0, rtc_tick=1'b0; reg signed [9:0] rtc_temp_q=10'sd85;   // 21.25 C

    spi_regs dut (
        .clk(clk), .rst_n(rst_n), .rx_data(rx_data), .rx_stb(rx_stb), .cs_start(cs_start),
        .cs_active(cs_active), .tx_data(tx_data),
        .meter0(meter0), .meter1(meter1), .meter2(meter2), .meter3(meter3),
        .hdig0(hdig0), .hdig1(hdig1), .hdig2(hdig2), .hdig3(hdig3),
        .hcms_load(hcms_load), .host_active(host_active),
        .rtc_sec(rtc_sec), .rtc_min(rtc_min), .rtc_hour(rtc_hour), .rtc_date(rtc_date),
        .rtc_month(rtc_month), .rtc_year(rtc_year), .rtc_osf(rtc_osf), .rtc_temp_q(rtc_temp_q),
        .rtc_tick(rtc_tick), .rtc_err(rtc_err));

    reg hcms_pulsed = 1'b0;
    always @(posedge clk) if (hcms_load) hcms_pulsed <= 1'b1;

    task start; begin @(posedge clk); cs_active <= 1'b1; cs_start <= 1'b1; @(posedge clk); cs_start <= 1'b0; end endtask
    task stop;  begin @(posedge clk); cs_active <= 1'b0; repeat (3) @(posedge clk); end endtask
    task bin(input [7:0] b); begin @(posedge clk); rx_data <= b; rx_stb <= 1'b1; @(posedge clk); rx_stb <= 1'b0; @(posedge clk); end endtask

    integer errs = 0;
    task chk(input [31:0] g, input [31:0] e, input [127:0] w);
        if (g !== e) begin $display("FAIL %0s: got %0h exp %0h", w, g, e); errs = errs + 1; end
    endtask

    initial begin
        repeat (3) @(posedge clk); rst_n <= 1'b1; repeat (2) @(posedge clk);
        rtc_tick <= 1'b1; @(posedge clk); rtc_tick <= 1'b0; repeat (2) @(posedge clk);   // latch RTC snapshot
        chk(host_active, 0, "host_active idle");

        start; bin(8'h90); bin(8'd64); stop;                 // write meter0 = 64 (addr 0x10)
        chk(meter0, 64, "meter0"); chk(host_active, 1, "host_active after write");

        start; bin(8'h91); bin(8'd10); bin(8'd20); bin(8'd30); stop;   // meters 1,2,3 burst (0x11..)
        chk(meter1, 10, "meter1"); chk(meter2, 20, "meter2"); chk(meter3, 30, "meter3");

        hcms_pulsed <= 1'b0;
        start; bin(8'hC0); bin(8'd3); bin(8'd1); bin(8'd4); bin(8'd1); stop;   // HCMS digits 3,1,4,1 (0x40..)
        chk(hdig0, 3, "hdig0"); chk(hdig1, 1, "hdig1"); chk(hdig2, 4, "hdig2"); chk(hdig3, 1, "hdig3");
        chk(hcms_pulsed, 1, "hcms_load pulsed at end of transaction");

        start; bin(8'h00); chk(tx_data, 8'h6D, "ID readback"); bin(8'h00); stop;   // read ID (addr 0)

        // burst read from 0x20: the address auto-increments, so one transaction returns a coherent
        // RTC snapshot (sec, min, hour, date, ...) -- this is how the Nano reads the clock.
        start; bin(8'h20);
        chk(tx_data, 8'd45, "RTC burst sec");  bin(8'h00);
        chk(tx_data, 8'd30, "RTC burst min");  bin(8'h00);
        chk(tx_data, 8'd12, "RTC burst hour"); bin(8'h00);
        chk(tx_data, 8'd27, "RTC burst date"); bin(8'h00);
        stop;

        start; bin(8'h27); chk(tx_data, 8'd21, "RTC temp C");  bin(8'h00); stop;   // temp int = 85>>2 = 21

        if (errs == 0) $display("PASS: spi_regs -- meters/HCMS/host_active, ID=0x6D, RTC sec=45 temp=21C");
        else           $display("FAIL: %0d error(s)", errs);
        $finish;
    end
    initial begin #300000; $display("FAIL: timeout"); $finish; end
endmodule
`default_nettype wire
