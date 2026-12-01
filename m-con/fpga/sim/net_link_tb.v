// net_link_tb.v -- drives net_link as the net Uno would: an SPI master (mode 0, MSB-first) writes a
// gateway status block (flags + IP + request count), reads the ID and the block back to prove the
// register file, and finally checks that `fresh` ages out after STALE clocks of silence.
// generated_by: claude-opus-4-8 (D-61); v2 checks generated_by: claude-fable-5-1
`default_nettype none
`timescale 1ns/1ps

module net_link_tb;
    localparam integer STALE = 2000;       // small so the freshness timeout is quick to observe
    localparam integer HALF  = 300;        // SPI half-bit (ns); >> the 3-FF sync so the slave keeps up

    reg clk=1'b0; always #10 clk=~clk;     // 50 MHz
    reg rst_n=1'b0;

    reg  sck=1'b0, cs_n=1'b1, mosi=1'b0;
    tri1 miso;                              // external pull-up on the MISO line (open-drain slave output)
    wire [7:0]  flags, ip0, ip1, ip2, ip3;
    wire [15:0] req;
    wire        fresh;
    wire [7:0]  set_sec, set_min, set_hour, set_date, set_month, set_year;
    wire        set_req;
    integer     set_pulses = 0;
    always @(posedge clk) if (set_req) set_pulses = set_pulses + 1;

    net_link #(.STALE(STALE)) dut (
        .clk(clk), .rst_n(rst_n), .sck(sck), .cs_n(cs_n), .mosi(mosi), .miso(miso),
        .flags(flags), .ip0(ip0), .ip1(ip1), .ip2(ip2), .ip3(ip3), .req(req), .fresh(fresh),
        // v2: the top feeds the RTC fields; fixed values here so the read-back can be checked
        .rtc_sec(8'd45), .rtc_min(8'd30), .rtc_hour(8'd12), .rtc_date(8'd27), .rtc_month(8'd9), .rtc_year(8'd26),
        .rtc_status(8'h02), .rtc_temp(8'd21),
        .set_sec(set_sec), .set_min(set_min), .set_hour(set_hour), .set_date(set_date),
        .set_month(set_month), .set_year(set_year), .set_req(set_req));

    // one SPI byte, mode 0: MOSI set while SCK low, slave samples on the rising edge; the master
    // samples MISO at the rising edge (the slave set it up on the previous falling edge / at CS).
    task spi_byte(input [7:0] d, output [7:0] q);
        integer bi;
        begin
            q = 8'h00;
            for (bi=7; bi>=0; bi=bi-1) begin
                mosi = d[bi];  #(HALF);
                sck  = 1'b1;   q[bi] = miso;  #(HALF);
                sck  = 1'b0;
            end
        end
    endtask

    reg [7:0] scratch;
    task spi_open; begin cs_n=1'b0; #(HALF*2); end endtask     // let the slave register CS + load ID
    task spi_close; begin #(HALF); cs_n=1'b1; mosi=1'b0; #(HALF*2); end endtask

    integer k;
    reg [7:0] rd [0:8];
    initial begin
        repeat (4) @(posedge clk); rst_n<=1'b1; repeat (4) @(posedge clk);

        // ---- write: cmd 0x81 (write @0x01), flags=0x05, ip=192.168.1.42, req=0x1234 ----
        spi_open;
        spi_byte(8'h81, scratch);                 // write, addr 0x01
        spi_byte(8'h05, scratch);                 // FLAGS: up | w5100 present
        spi_byte(8'd192, scratch);
        spi_byte(8'd168, scratch);
        spi_byte(8'd1,   scratch);
        spi_byte(8'd42,  scratch);
        spi_byte(8'h34,  scratch);                // REQ low
        spi_byte(8'h12,  scratch);                // REQ high
        spi_close;

        if (flags!==8'h05)               begin $display("FAIL: flags=%02x", flags); $finish; end
        if (ip0!==8'd192||ip1!==8'd168||ip2!==8'd1||ip3!==8'd42)
            begin $display("FAIL: ip=%0d.%0d.%0d.%0d", ip0,ip1,ip2,ip3); $finish; end
        if (req!==16'h1234)              begin $display("FAIL: req=%04x", req); $finish; end
        if (fresh!==1'b1)                begin $display("FAIL: not fresh after a write"); $finish; end

        // ---- read back: cmd 0x00, then 8 dummy bytes -> ID, flags, ip0..3, reqlo, reqhi ----
        spi_open;
        spi_byte(8'h00, scratch);                 // read, addr 0x00
        for (k=0;k<9;k=k+1) spi_byte(8'h00, rd[k]);
        spi_close;
        // rd[0] is shifted out during the command's own byte window -> it is the ID already
        if (rd[0]!==8'h4E) begin $display("FAIL: ID readback=%02x (want 4E)", rd[0]); $finish; end
        if (rd[1]!==8'h05) begin $display("FAIL: flags readback=%02x", rd[1]); $finish; end
        if (rd[2]!==8'd192||rd[3]!==8'd168||rd[4]!==8'd1||rd[5]!==8'd42)
            begin $display("FAIL: ip readback %0d.%0d.%0d.%0d", rd[2],rd[3],rd[4],rd[5]); $finish; end

        // ---- v2: RTC read-back 0x10..0x17 (values the top feeds in) ----
        spi_open;
        spi_byte(8'h10, scratch);
        for (k=0;k<9;k=k+1) spi_byte(8'h00, rd[k]);
        spi_close;
        if (rd[0]!==8'd45||rd[1]!==8'd30||rd[2]!==8'd12||rd[3]!==8'd27||rd[4]!==8'd9||rd[5]!==8'd26)
            begin $display("FAIL: rtc readback %0d %0d %0d %0d %0d %0d", rd[0],rd[1],rd[2],rd[3],rd[4],rd[5]); $finish; end
        if (rd[6]!==8'h02||rd[7]!==8'd21) begin $display("FAIL: rtc status/temp %02x %0d", rd[6], rd[7]); $finish; end

        // ---- v2: host sets the time: write 0x20..0x26, expect fields latched and one set_req pulse ----
        spi_open;
        spi_byte(8'hA0, scratch);                 // write, addr 0x20
        spi_byte(8'd7,  scratch);                 // sec
        spi_byte(8'd8,  scratch);                 // min
        spi_byte(8'd9,  scratch);                 // hour
        spi_byte(8'd28, scratch);                 // date
        spi_byte(8'd10, scratch);                 // month
        spi_byte(8'd26, scratch);                 // year
        spi_byte(8'd1,  scratch);                 // 0x26: set now
        spi_close;
        repeat (8) @(posedge clk);
        if (set_sec!==8'd7||set_min!==8'd8||set_hour!==8'd9||set_date!==8'd28||set_month!==8'd10||set_year!==8'd26)
            begin $display("FAIL: set fields %0d %0d %0d %0d %0d %0d", set_sec,set_min,set_hour,set_date,set_month,set_year); $finish; end
        if (set_pulses!==1) begin $display("FAIL: set_req pulses=%0d (want 1)", set_pulses); $finish; end

        // ---- freshness ages out after STALE clocks of no SPI activity ----
        repeat (STALE+200) @(posedge clk);
        if (fresh!==1'b0) begin $display("FAIL: still fresh after %0d idle clocks", STALE+200); $finish; end

        $display("PASS: net_link -- wrote/read flags+IP+req, ID=0x4E, RTC read-back, time set pulse, fresh aged out");
        $finish;
    end
    initial begin #5000000; $display("FAIL: global timeout"); $finish; end
endmodule
`default_nettype wire
