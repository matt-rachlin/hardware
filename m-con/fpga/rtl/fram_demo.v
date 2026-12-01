// fram_demo.v -- Mojo V3 top: bring up the FM16W08 F-RAM, the DS3231 RTC, and an SD card (v2, MC-35/36/37).
//
// Three peripherals on the FPGA now: the FM16W08 parallel F-RAM (self-tested), the DS3231 RTC on I2C
// (read continuously), and an SD card in SPI mode (init + block-0 read, once). It streams a three-line
// report over the Mojo's AVR USB-serial bridge (500000 baud on `uart_tx`, read on /dev/mojo) -- line 1
// FRAM pass/fail, line 2 the live RTC date/time/temperature, line 3 the SD bring-up status -- rebuilt
// each cycle so the clock ticks. At reset the FRAM runs, in order:
//   1. persistence : read a magic byte at MAGIC_ADDR *before* touching it -> HELD (survived a power
//                    cycle) or FRESH; the magic is (re)written last, and MAGIC_ADDR is excluded from
//                    the march so the march never clobbers it. Power-cycle and re-run to see HELD.
//   2. data lines  : at one address, write/read 00, FF, 55, AA and a walking 1 -- catches stuck or
//                    shorted DQ lines.
//   3. address     : write a per-address signature to every address 0..MARCH_N-1, then read them all
//                    back -- catches stuck/shorted/aliased address lines.
// Results (and the first failing address/expected/got) are latched and transmitted once a second, so
// opening the serial port any time after power-up catches a fresh report.
//
// generated_by: claude-opus-4-8 (D-61)
`default_nettype none

module fram_demo #(
    parameter integer MARCH_N       = 8191,        // addresses 0..8190 marched; 0x1FFF reserved
    parameter [12:0]  MAGIC_ADDR    = 13'h1FFF,    // persistence signature (outside the march)
    parameter [7:0]   MAGIC         = 8'hA5,
    parameter [12:0]  DATA_ADDR     = 13'd0,       // where the data-line patterns are exercised
    parameter integer CLKS_PER_BIT  = 100,         // UART: 50 MHz / 500000
    parameter integer REPORT_GAP    = 50_000_000,  // ~1 s between report transmissions
    // FRAM bus timing (50 MHz clocks) -- generous vs the datasheet; TB shrinks all of these
    parameter integer T_SETUP  = 2,
    parameter integer T_ACTIVE = 8,
    parameter integer T_HOLD   = 2,
    parameter integer T_PRE    = 4,
    // DS3231 I2C timing (passed to ds3231); TB shrinks these
    parameter integer RTC_QUARTER = 125,
    parameter integer RTC_REFRESH = 2_000_000,
    // SD-SPI timing (passed to sd_spi); TB shrinks these
    parameter integer SD_CLK_DIV      = 64,   // SD init clock divider (~390 kHz)
    parameter integer SD_CLK_DIV_FAST = 2,    // SD post-init clock divider (/4 = 12.5 MHz)
    parameter integer SD_ACMD41       = 4000
)(
    input  wire        clk,          // 50 MHz (P56)
    input  wire        rst_n,        // active-low reset (P38)
    // FM16W08 parallel bus
    output wire [12:0] fram_a,
    inout  wire [7:0]  fram_dq,
    output wire        fram_ce_n,
    output wire        fram_oe_n,
    output wire        fram_we_n,
    // report out, via the Mojo AVR serial bridge -> /dev/mojo
    output wire        uart_tx,
    // DS3231 RTC on I2C (open-drain; the module carries its own pull-ups) + its INT/SQW
    inout  wire        scl,
    inout  wire        sda,
    input  wire        rtc_int,
    // SD card in SPI mode (3.3 V straight to the card); DET reserved, not wired here
    output wire        sd_cs,
    output wire        sd_clk,
    output wire        sd_mosi,
    input  wire        sd_miso
);
    // ---- reset synchroniser ----
    reg [1:0] rs;
    always @(posedge clk) rs <= {rs[0], rst_n};
    wire rst_sync_n = rs[1];

    // ---- FRAM controller ----
    reg         fr_start, fr_we;
    reg  [12:0] fr_addr;
    reg  [7:0]  fr_wdata;
    wire [7:0]  fr_rdata;
    wire        fr_done, fr_busy;
    fm16w08 #(.T_SETUP(T_SETUP), .T_ACTIVE(T_ACTIVE), .T_HOLD(T_HOLD), .T_PRE(T_PRE)) u_fram (
        .clk(clk), .rst_n(rst_sync_n),
        .start(fr_start), .we(fr_we), .addr(fr_addr), .wdata(fr_wdata),
        .rdata(fr_rdata), .done(fr_done), .busy(fr_busy),
        .a(fram_a), .dq(fram_dq), .ce_n(fram_ce_n), .oe_n(fram_oe_n), .we_n(fram_we_n));
    wire _unused_busy = &{1'b1, fr_busy};    // handshaking uses `done`; sink `busy` to keep lint quiet

    // ---- UART reporter ----
    reg  [7:0] u_data;
    reg        u_wr;
    wire       u_busy;
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_uart (
        .clk(clk), .rst_n(rst_sync_n), .data(u_data), .wr(u_wr), .tx(uart_tx), .busy(u_busy));

    // ---- DS3231 RTC over I2C, read continuously; its fields go into report line 2 ----
    wire [7:0] rtc_sec, rtc_min, rtc_hour, rtc_date, rtc_month, rtc_year;
    wire       rtc_osf, rtc_tick, rtc_err;
    wire signed [9:0] rtc_temp_q;
    wire       ds_scl_oe, ds_sda_oe;
    assign scl = ds_scl_oe ? 1'b0 : 1'bz;          // open-drain: pull low or release (external pull-ups)
    assign sda = ds_sda_oe ? 1'b0 : 1'bz;
    ds3231 #(.QUARTER(RTC_QUARTER), .REFRESH(RTC_REFRESH)) u_rtc (
        .clk(clk), .rst_n(rst_sync_n),
        .scl_oe(ds_scl_oe), .sda_oe(ds_sda_oe), .sda_i(sda),
        .sec(rtc_sec), .min(rtc_min), .hour(rtc_hour), .date(rtc_date), .month(rtc_month),
        .year(rtc_year), .osf(rtc_osf), .temp_q(rtc_temp_q), .tick(rtc_tick), .i2c_err(rtc_err));
    wire _unused_rtc = &{1'b1, rtc_tick, rtc_temp_q[1:0]};   // tick + quarter-degree bits unused here
    // temperature integer part (signed) -> sign + magnitude for decimal printing
    wire [7:0] rtc_tint = rtc_temp_q[9:2];
    wire       rtc_tneg = rtc_tint[7];
    wire [7:0] rtc_tmag = rtc_tneg ? (~rtc_tint + 8'd1) : rtc_tint;

    // ---- SD card over SPI: run init + read block 0 once (kicked after reset), report in line 3 ----
    reg  sd_start, sd_kicked;
    always @(posedge clk) begin
        if (!rst_sync_n) begin sd_start<=1'b0; sd_kicked<=1'b0; end
        else begin sd_start<=1'b0; if (!sd_kicked) begin sd_start<=1'b1; sd_kicked<=1'b1; end end
    end
    wire       sd_done, sd_init_ok, sd_hc, sd_rd_ok;
    wire [7:0] sd_sig_hi, sd_sig_lo, sd_r1;
    wire [3:0] sd_stage;
    sd_spi #(.CLK_DIV(SD_CLK_DIV), .CLK_DIV_FAST(SD_CLK_DIV_FAST), .ACMD41_MAX(SD_ACMD41)) u_sd (
        .clk(clk), .rst_n(rst_sync_n), .start(sd_start),
        .done(sd_done), .init_ok(sd_init_ok), .card_hc(sd_hc), .rd_ok(sd_rd_ok),
        .sig_hi(sd_sig_hi), .sig_lo(sd_sig_lo), .stage(sd_stage), .last_r1(sd_r1),
        .sck(sd_clk), .cs_n(sd_cs), .mosi(sd_mosi), .miso(sd_miso));
    wire _unused_sd = &{1'b1, sd_done};    // individual flags used in the report; sink `done`

    // ---- data-line patterns and the per-address signature ----
    localparam integer NPATT = 12;
    function [7:0] patt(input [3:0] i);
        case (i)
            4'd0: patt=8'h00; 4'd1: patt=8'hFF; 4'd2: patt=8'h55;  4'd3: patt=8'hAA;
            4'd4: patt=8'h01; 4'd5: patt=8'h02; 4'd6: patt=8'h04;  4'd7: patt=8'h08;
            4'd8: patt=8'h10; 4'd9: patt=8'h20; 4'd10:patt=8'h40;  4'd11:patt=8'h80;
            default: patt=8'h00;
        endcase
    endfunction
    function [7:0] mexp(input [12:0] ad);          // mixes all 13 address bits into 8
        mexp = ad[7:0] ^ {3'b000, ad[12:8]};
    endfunction
    function [7:0] hx(input [3:0] n);
        hx = (n < 4'd10) ? (8'h30 + {4'd0,n}) : (8'h41 + {4'd0,(n-4'd10)});
    endfunction
    function [7:0] dtens(input [7:0] v); dtens = 8'h30 + (v / 8'd10); endfunction   // ASCII tens digit
    function [7:0] dones(input [7:0] v); dones = 8'h30 + (v % 8'd10); endfunction   // ASCII ones digit

    // ---- master FSM ----
    localparam [4:0]
        M_PRD_I=5'd0,  M_PRD_W=5'd1,   // persistence read
        M_DAT_WI=5'd2, M_DAT_WW=5'd3, M_DAT_RI=5'd4, M_DAT_RW=5'd5,   // data-line test
        M_MAW_I=5'd6,  M_MAW_W=5'd7,   // march write
        M_MAR_I=5'd8,  M_MAR_W=5'd9,   // march read
        M_PWR_I=5'd10, M_PWR_W=5'd11,  // persistence write (last)
        M_BUILD=5'd12, M_SND_LD=5'd13, M_SND_WT=5'd14, M_GAP=5'd15;
    localparam [3:0]  DI_M1 = NPATT[3:0]   - 4'd1;
    localparam [12:0] MA_M1 = MARCH_N[12:0] - 13'd1;
    reg [4:0]  st;
    reg [3:0]  di;                 // data-pattern index
    reg [12:0] ma;                 // march address
    reg        data_ok, march_ok, persist_held, fail_set;
    reg [12:0] fail_addr;
    reg [7:0]  fail_exp, fail_got;
    reg [7:0]  r00, rFF;           // read-back after writing 0x00 / 0xFF at DATA_ADDR (line diagnosis)

    // report buffer (three lines: FRAM + RTC + SD)
    reg  [7:0] rpt [0:255];
    reg  [7:0] rpt_len, sidx;
    reg [25:0] gap;

    always @(posedge clk) begin
        if (!rst_sync_n) begin
            st<=M_PRD_I; fr_start<=1'b0; fr_we<=1'b0; fr_addr<=13'd0; fr_wdata<=8'd0;
            u_wr<=1'b0; u_data<=8'd0; di<=4'd0; ma<=13'd0;
            data_ok<=1'b1; march_ok<=1'b1; persist_held<=1'b0; fail_set<=1'b0;
            fail_addr<=13'd0; fail_exp<=8'd0; fail_got<=8'd0; r00<=8'd0; rFF<=8'd0;
            rpt_len<=8'd0; sidx<=8'd0; gap<=26'd0;
        end else begin
            fr_start<=1'b0; u_wr<=1'b0;                 // default: one-clock pulses
            case (st)
                // ---- persistence: read MAGIC_ADDR before anything writes it ----
                M_PRD_I: begin fr_we<=1'b0; fr_addr<=MAGIC_ADDR; fr_start<=1'b1; st<=M_PRD_W; end
                M_PRD_W: if (fr_done) begin persist_held<=(fr_rdata==MAGIC); di<=4'd0; st<=M_DAT_WI; end

                // ---- data-line patterns at DATA_ADDR ----
                M_DAT_WI: begin fr_we<=1'b1; fr_addr<=DATA_ADDR; fr_wdata<=patt(di); fr_start<=1'b1; st<=M_DAT_WW; end
                M_DAT_WW: if (fr_done) st<=M_DAT_RI;
                M_DAT_RI: begin fr_we<=1'b0; fr_addr<=DATA_ADDR; fr_start<=1'b1; st<=M_DAT_RW; end
                M_DAT_RW: if (fr_done) begin
                    if (di == 4'd0) r00 <= fr_rdata;      // read-back of a written 0x00 -> stuck-high bits
                    if (di == 4'd1) rFF <= fr_rdata;      // read-back of a written 0xFF -> stuck-low bits
                    if (fr_rdata != patt(di)) begin
                        data_ok<=1'b0;
                        if (!fail_set) begin fail_set<=1'b1; fail_addr<=DATA_ADDR; fail_exp<=patt(di); fail_got<=fr_rdata; end
                    end
                    if (di == DI_M1) begin ma<=13'd0; st<=M_MAW_I; end
                    else begin di<=di+4'd1; st<=M_DAT_WI; end
                end

                // ---- address march: write every address ... ----
                M_MAW_I: begin fr_we<=1'b1; fr_addr<=ma; fr_wdata<=mexp(ma); fr_start<=1'b1; st<=M_MAW_W; end
                M_MAW_W: if (fr_done) begin
                    if (ma == MA_M1) begin ma<=13'd0; st<=M_MAR_I; end
                    else begin ma<=ma+13'd1; st<=M_MAW_I; end
                end
                // ---- ... then read every address back ----
                M_MAR_I: begin fr_we<=1'b0; fr_addr<=ma; fr_start<=1'b1; st<=M_MAR_W; end
                M_MAR_W: if (fr_done) begin
                    if (fr_rdata != mexp(ma)) begin
                        march_ok<=1'b0;
                        if (!fail_set) begin fail_set<=1'b1; fail_addr<=ma; fail_exp<=mexp(ma); fail_got<=fr_rdata; end
                    end
                    if (ma == MA_M1) st<=M_PWR_I;
                    else begin ma<=ma+13'd1; st<=M_MAR_I; end
                end

                // ---- (re)write the persistence magic last, so a power cycle can prove retention ----
                M_PWR_I: begin fr_we<=1'b1; fr_addr<=MAGIC_ADDR; fr_wdata<=MAGIC; fr_start<=1'b1; st<=M_PWR_W; end
                M_PWR_W: if (fr_done) st<=M_BUILD;

                // ---- assemble the report line ----
                M_BUILD: begin
                    rpt[0]<="F"; rpt[1]<="M"; rpt[2]<="1"; rpt[3]<="6"; rpt[4]<="W"; rpt[5]<="0"; rpt[6]<="8"; rpt[7]<=" ";
                    rpt[8]<="P"; rpt[9]<=":"; rpt[10]<= persist_held?"H":"F"; rpt[11]<=" ";
                    rpt[12]<="D"; rpt[13]<=":"; rpt[14]<= data_ok?"P":"F"; rpt[15]<=" ";
                    rpt[16]<="M"; rpt[17]<=":"; rpt[18]<= march_ok?"P":"F"; rpt[19]<=" ";
                    rpt[20]<="@"; rpt[21]<=hx({3'b000,fail_addr[12]}); rpt[22]<=hx(fail_addr[11:8]);
                    rpt[23]<=hx(fail_addr[7:4]); rpt[24]<=hx(fail_addr[3:0]); rpt[25]<=" ";
                    rpt[26]<="e"; rpt[27]<=hx(fail_exp[7:4]); rpt[28]<=hx(fail_exp[3:0]); rpt[29]<=" ";
                    rpt[30]<="g"; rpt[31]<=hx(fail_got[7:4]); rpt[32]<=hx(fail_got[3:0]); rpt[33]<=" ";
                    rpt[34]<="w"; rpt[35]<="0"; rpt[36]<="="; rpt[37]<=hx(r00[7:4]); rpt[38]<=hx(r00[3:0]); rpt[39]<=" ";
                    rpt[40]<="w"; rpt[41]<="F"; rpt[42]<="="; rpt[43]<=hx(rFF[7:4]); rpt[44]<=hx(rFF[3:0]); rpt[45]<=" ";
                    rpt[46]<="R"; rpt[47]<=":"; rpt[48]<= (data_ok & march_ok)?"P":"F";
                    rpt[49]<=8'h0D; rpt[50]<=8'h0A;
                    // ---- line 2: live DS3231 date / time / temperature (sampled now) ----
                    rpt[51]<="R"; rpt[52]<="T"; rpt[53]<="C"; rpt[54]<=" ";
                    rpt[55]<="2"; rpt[56]<="0"; rpt[57]<=dtens(rtc_year);  rpt[58]<=dones(rtc_year);  rpt[59]<="-";
                    rpt[60]<=dtens(rtc_month); rpt[61]<=dones(rtc_month); rpt[62]<="-";
                    rpt[63]<=dtens(rtc_date);  rpt[64]<=dones(rtc_date);  rpt[65]<=" ";
                    rpt[66]<=dtens(rtc_hour);  rpt[67]<=dones(rtc_hour);  rpt[68]<=":";
                    rpt[69]<=dtens(rtc_min);   rpt[70]<=dones(rtc_min);   rpt[71]<=":";
                    rpt[72]<=dtens(rtc_sec);   rpt[73]<=dones(rtc_sec);   rpt[74]<=" ";
                    rpt[75]<="T"; rpt[76]<="="; rpt[77]<= rtc_tneg?"-":"+";
                    rpt[78]<=dtens(rtc_tmag);  rpt[79]<=dones(rtc_tmag);  rpt[80]<="C"; rpt[81]<=" ";
                    rpt[82]<="O"; rpt[83]<=":"; rpt[84]<= rtc_osf?"1":"0"; rpt[85]<=" ";
                    rpt[86]<="E"; rpt[87]<=":"; rpt[88]<= rtc_err?"1":"0"; rpt[89]<=" ";
                    rpt[90]<="I"; rpt[91]<=":"; rpt[92]<= rtc_int?"1":"0";
                    rpt[93]<=8'h0D; rpt[94]<=8'h0A;
                    // ---- line 3: SD-card bring-up status ----
                    rpt[95]<="S"; rpt[96]<="D"; rpt[97]<=" ";
                    rpt[98]<="i"; rpt[99]<=":"; rpt[100]<= sd_init_ok?"K":"F"; rpt[101]<=" ";
                    rpt[102]<="t"; rpt[103]<=":"; rpt[104]<= sd_hc?"H":"S"; rpt[105]<=" ";
                    rpt[106]<="r"; rpt[107]<="d"; rpt[108]<=":"; rpt[109]<= sd_rd_ok?"K":"F"; rpt[110]<=" ";
                    rpt[111]<="s"; rpt[112]<="g"; rpt[113]<=":";
                    rpt[114]<=hx(sd_sig_hi[7:4]); rpt[115]<=hx(sd_sig_hi[3:0]);
                    rpt[116]<=hx(sd_sig_lo[7:4]); rpt[117]<=hx(sd_sig_lo[3:0]); rpt[118]<=" ";
                    rpt[119]<="s"; rpt[120]<="t"; rpt[121]<=":"; rpt[122]<=hx(sd_stage); rpt[123]<=" ";
                    rpt[124]<="r"; rpt[125]<="1"; rpt[126]<=":"; rpt[127]<=hx(sd_r1[7:4]); rpt[128]<=hx(sd_r1[3:0]);
                    rpt[129]<=8'h0D; rpt[130]<=8'h0A;
                    rpt_len<=8'd131; sidx<=8'd0; st<=M_SND_LD;
                end

                // ---- stream the report, then wait REPORT_GAP and repeat ----
                M_SND_LD: if (!u_busy) begin u_data<=rpt[sidx]; u_wr<=1'b1; st<=M_SND_WT; end
                M_SND_WT: if (u_busy) begin      // byte accepted by the UART
                    if (sidx == rpt_len-8'd1) begin gap<=REPORT_GAP[25:0]; st<=M_GAP; end
                    else begin sidx<=sidx+8'd1; st<=M_SND_LD; end
                end
                M_GAP: if (gap > 26'd1) gap<=gap-26'd1; else st<=M_BUILD;   // rebuild -> live RTC clock

                default: st<=M_PRD_I;
            endcase
        end
    end
endmodule
`default_nettype wire
