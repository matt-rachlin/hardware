// mojo_top.v -- Mojo V3 top level: drive the SSD1305 128x32 OLED with several animated bar meters.
//
// The display half of the Mojo nexus node. Four horizontal bar meters, one per 8-pixel page, each
// 7 px tall with a 1 px gap below it. A meter is a framed bar from column BAR_L to BAR_R, filled
// from the left up to its level; the four levels sweep as triangle waves at different rates, so the
// bars bounce independently -- an "it's alive" display test until the Nano controller drives the
// levels over the SPI link (see the architecture in docs/design/). Pixels are generated on the fly
// (no framebuffer RAM) and fed to the ssd1305 driver, which refreshes the panel continuously.
//
// COL_START=4: on this panel visible column 1 maps to controller column 4 (datasheet SEG map:
// "Segment 127 = Column 1 ... Segment 0 = Column 128" with segment remap A1), so writing the 128
// image columns to controller columns 4..131 lands them on the visible window.
//
// Verified in simulation (fpga/sim/mojo_top_tb.v); Spartan-6 bitstream via `just fpga-bitstream`.
//
// generated_by: claude-fable-5-1 (border demo); meters + column-offset fix, the Nano SPI link
// (spi_slave/spi_regs, MC-33) and the DS3231 RTC (MC-34) by claude-opus-4-8 (D-61)
`default_nettype none

module mojo_top #(
    parameter integer RES_LOW  = 500000,   // ~10 ms reset low at 50 MHz (real board); TB overrides
    parameter integer RES_WAIT = 500000,
    parameter integer WR_LOW   = 8,        // ~480 ns 8080 write cycle (>= SSD1305 minima)
    parameter integer WR_HIGH  = 8,
    parameter integer CS_SU    = 4,
    parameter [7:0]   COL_START = 8'd4     // visible col 1 = controller col 4 on this NHD panel
) (
    input  wire       clk,          // 50 MHz (P56)
    input  wire       rst_n,        // active-low reset from the AVR (P38)
    // SSD1305 8080 bus (3.3V, straight to the panel)
    output wire [7:0] oled_db,
    output wire       oled_wr_n,
    output wire       oled_cs_n,
    output wire       oled_dc,
    output wire       oled_res_n,
    output wire       frame_tick,   // pulses once per refreshed frame (scope / heartbeat point)
    // HCMS-2911 4-char LED display (logic 3.3V direct; VB=5V for the LEDs)
    output wire       hcms_din,
    output wire       hcms_clk,
    output wire       hcms_rs,
    output wire       hcms_ce_n,
    output wire       hcms_rst_n,
    output wire       hcms_blank,
    // Nano <-> FPGA SPI link (Nano master, level-shifted 5V<->3.3V) + attention IRQ
    input  wire       spi_sck,
    input  wire       spi_cs_n,
    input  wire       spi_mosi,
    output wire       spi_miso,
    output wire       spi_irq,
    // DS3231 RTC on I2C (open-drain; external pull-ups on the module)
    inout  wire       scl,
    inout  wire       sda
);
    // reset synchroniser: async assert, release two clocks after rst_n goes high
    reg [1:0] rs;
    always @(posedge clk) rs <= {rs[0], rst_n};
    wire rst_sync_n = rs[1];

    // ---- Nano link: SPI slave + register file. Once the host writes any register, host_active
    //      goes high and the meters + HCMS digits follow the registers instead of free-running. ----
    wire [7:0] rx_data, tx_data;
    wire       rx_stb, cs_start, cs_active;
    wire [6:0] meter0, meter1, meter2, meter3;
    wire [3:0] hdig0, hdig1, hdig2, hdig3;
    wire       reg_hcms_load, host_active;

    // DS3231 RTC reader (Phase C, MC-26): open-drain I2C, its fields read back over the registers
    wire [7:0] rtc_sec, rtc_min, rtc_hour, rtc_date, rtc_month, rtc_year;
    wire       rtc_osf, rtc_tick, rtc_err;
    wire signed [9:0] rtc_temp_q;
    wire       ds_scl_oe, ds_sda_oe;
    assign scl = ds_scl_oe ? 1'b0 : 1'bz;      // open-drain: pull low or release (external pull-ups)
    assign sda = ds_sda_oe ? 1'b0 : 1'bz;
    ds3231 u_rtc (
        .clk(clk), .rst_n(rst_sync_n),
        .scl_oe(ds_scl_oe), .sda_oe(ds_sda_oe), .sda_i(sda),
        .sec(rtc_sec), .min(rtc_min), .hour(rtc_hour), .date(rtc_date), .month(rtc_month),
        .year(rtc_year), .osf(rtc_osf), .temp_q(rtc_temp_q), .tick(rtc_tick), .i2c_err(rtc_err));

    spi_slave u_spi (
        .clk(clk), .rst_n(rst_sync_n), .sck(spi_sck), .cs_n(spi_cs_n), .mosi(spi_mosi), .miso(spi_miso),
        .rx_data(rx_data), .rx_stb(rx_stb), .cs_start(cs_start), .cs_active(cs_active), .tx_data(tx_data));

    spi_regs u_regs (
        .clk(clk), .rst_n(rst_sync_n), .rx_data(rx_data), .rx_stb(rx_stb), .cs_start(cs_start),
        .cs_active(cs_active), .tx_data(tx_data),
        .meter0(meter0), .meter1(meter1), .meter2(meter2), .meter3(meter3),
        .hdig0(hdig0), .hdig1(hdig1), .hdig2(hdig2), .hdig3(hdig3),
        .hcms_load(reg_hcms_load), .host_active(host_active),
        .rtc_sec(rtc_sec), .rtc_min(rtc_min), .rtc_hour(rtc_hour), .rtc_date(rtc_date),
        .rtc_month(rtc_month), .rtc_year(rtc_year), .rtc_osf(rtc_osf), .rtc_temp_q(rtc_temp_q),
        .rtc_tick(rtc_tick), .rtc_err(rtc_err));

    assign spi_irq = 1'b0;   // no event sources wired yet (IRQ_EN reserved)

    // ---- meter geometry (image space: 128 columns x 4 pages, 8 rows/page) ----
    localparam [6:0] BAR_L  = 7'd4;    // left end of every bar
    localparam [6:0] BAR_R  = 7'd123;  // right end
    localparam [7:0] FILLED = 8'h7F;   // rows 0..6 lit (solid column; row 7 = gap to next meter)
    localparam [7:0] FRAME  = 8'h41;   // rows 0 and 6 lit (top + bottom rail only)

    // ---- animation: a free-running counter feeds four triangle waves at different rates ----
    reg [25:0] t;
    always @(posedge clk) if (!rst_sync_n) t <= 26'd0; else t <= t + 26'd1;
    wire _unused_lowbits = &{1'b1, t[14:0]};   // low bits are the prescale, not read directly

    // triangle 0..127 from an 8-bit phase, offset to the bar's left and clamped to its right
    function [7:0] meter_level(input [7:0] ph);
        reg [7:0] tw;
        begin
            tw = ph[7] ? {1'b0, ~ph[6:0]} : {1'b0, ph[6:0]};   // triangle 0..127
            tw = tw + {1'b0, BAR_L};
            meter_level = (tw > {1'b0, BAR_R}) ? {1'b0, BAR_R} : tw;
        end
    endfunction

    reg [7:0] lvl0, lvl1, lvl2, lvl3;
    always @(posedge clk)
        if (!rst_sync_n) begin
            lvl0 <= {1'b0, BAR_L}; lvl1 <= {1'b0, BAR_L};   // reset: empty bars (a deterministic
            lvl2 <= {1'b0, BAR_L}; lvl3 <= {1'b0, BAR_L};   // first frame for the testbench)
        end else if (frame_tick) begin      // host levels when it's driving, else the animation
            lvl0 <= host_active ? {1'b0, meter0} : meter_level(t[24:17]);
            lvl1 <= host_active ? {1'b0, meter1} : meter_level(t[23:16]);
            lvl2 <= host_active ? {1'b0, meter2} : meter_level(t[25:18]);
            lvl3 <= host_active ? {1'b0, meter3} : meter_level(t[22:15]);
        end

    // ---- framebuffer read port: synthesise the byte for (page, column) on the fly ----
    wire [8:0] fb_addr;                 // {page[1:0], column[6:0]} from the driver
    wire [1:0] pg = fb_addr[8:7];
    wire [6:0] cx = fb_addr[6:0];
    reg  [7:0] lvl_sel;
    always @* case (pg)
        2'd0:    lvl_sel = lvl0;
        2'd1:    lvl_sel = lvl1;
        2'd2:    lvl_sel = lvl2;
        default: lvl_sel = lvl3;
    endcase

    reg [7:0] fb_data;
    always @(posedge clk) begin         // one-cycle read latency, as the driver expects
        if (cx < BAR_L || cx > BAR_R)
            fb_data <= 8'h00;                                        // margins outside the bar
        else if (cx == BAR_L || cx == BAR_R || {1'b0, cx} <= lvl_sel)
            fb_data <= FILLED;                                       // end caps + the filled portion
        else
            fb_data <= FRAME;                                        // empty portion: rails only
    end

    ssd1305 #(
        .WR_LOW(WR_LOW), .WR_HIGH(WR_HIGH), .CS_SU(CS_SU),
        .RES_LOW(RES_LOW), .RES_WAIT(RES_WAIT), .COL_START(COL_START)
    ) u_oled (
        .clk(clk), .rst_n(rst_sync_n),
        .fb_addr(fb_addr), .fb_data(fb_data),
        .oled_db(oled_db), .oled_wr_n(oled_wr_n), .oled_cs_n(oled_cs_n),
        .oled_dc(oled_dc), .oled_res_n(oled_res_n),
        .frame_tick(frame_tick)
    );

    // ---- HCMS-2911: cycle four random decimal digits (~0.7 s); the Nano drives these later ----
    reg [15:0] lfsr;
    always @(posedge clk)
        if (!rst_sync_n) lfsr <= 16'hACE1;
        else lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};   // maximal-length 16-bit

    reg [24:0] updcnt;                 // wraps every ~0.67 s at 50 MHz
    reg        upd, load_r;
    always @(posedge clk)
        if (!rst_sync_n) begin updcnt <= 25'd0; upd <= 1'b0; load_r <= 1'b0; end
        else begin updcnt <= updcnt + 25'd1; upd <= (updcnt == 25'd0); load_r <= upd; end

    function [3:0] to_dig(input [3:0] nib);   // fold 0..15 into 0..9
        to_dig = (nib >= 4'd10) ? (nib - 4'd10) : nib;
    endfunction

    reg [3:0] hd0, hd1, hd2, hd3;
    always @(posedge clk)
        if (!rst_sync_n) begin hd0 <= 4'd0; hd1 <= 4'd0; hd2 <= 4'd0; hd3 <= 4'd0; end
        else if (upd) begin
            hd0 <= to_dig(lfsr[3:0]);   hd1 <= to_dig(lfsr[7:4]);
            hd2 <= to_dig(lfsr[11:8]);  hd3 <= to_dig(lfsr[15:12]);
        end

    hcms_display u_hcms (
        .clk(clk), .rst_n(rst_sync_n),
        .d0(host_active ? hdig0 : hd0), .d1(host_active ? hdig1 : hd1),
        .d2(host_active ? hdig2 : hd2), .d3(host_active ? hdig3 : hd3),
        .load(host_active ? reg_hcms_load : load_r),
        .hcms_din(hcms_din), .hcms_clk(hcms_clk), .hcms_rs(hcms_rs),
        .hcms_ce_n(hcms_ce_n), .hcms_rst_n(hcms_rst_n), .hcms_blank(hcms_blank));
endmodule
`default_nettype wire
