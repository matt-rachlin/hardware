// net_link.v -- SPI-slave port for the `net` node (Arduino Uno + W5100 Ethernet shield, MC-11/17/MC-24).
//
// The net Uno is the SPI master on its shield bus; the W5100 and this FPGA port are two slaves, each
// with its own chip-select (W5100 = Uno D10, this port = Uno D9). MISO is driven OPEN-DRAIN: it pulls
// low for a 0 and releases (Hi-Z) for a 1, so an external pull-up to the Uno's 5 V rail lifts a '1' to
// a solid logic-high the 5 V Uno reads reliably (a plain 3.3 V push-pull output sits right at the Uno's
// ~3.0 V threshold and reads as 0). It only ever pulls low while selected, so it also shares the W5100's
// MISO wire cleanly. REQUIRES an external pull-up (~4.7k-10k) on the MISO line to +5 V.
//
// The Uno pushes its gateway status here as register writes, same command/address protocol as
// spi_regs (MC-31): byte0 = {rw, addr[6:0]}, then data bytes with the address auto-incrementing.
// Registers:
//   0x00 ID (r, 0x4E 'N')   0x01 FLAGS (bit0 up, bit1 w5100, bit2 link, bit3 sd, bit4 alarm, bit5 time ok, bit6 inv)
//   0x02..05 IP a.b.c.d      0x06 REQ low   0x07 REQ high   (16-bit HTTP request counter)   -- written by net
//   0x10..0x15 nexus RTC sec min hour date month year (binary)  0x16 status (bit0 OSF, bit1 I2C err)
//   0x17 RTC temperature, integer degC signed                                              -- read-only, from the top
//   0x20..0x25 set time sec min hour date month year (binary, UTC)  0x26 write 1 = set the RTC now  -- written by net
// A write to 0x26 pulses `set_req` for one clock with the six set_* fields valid (v2, MC-44).
// `fresh` stays high while a byte has arrived from the Uno within STALE clocks, so a dashboard can show
// a distinct "no gateway" state when the Uno is unplugged or silent. generated_by: claude-opus-4-8 (D-61)
`default_nettype none

module net_link #(
    parameter integer STALE = 150_000_000     // ~3 s at 50 MHz with no net traffic -> not fresh
)(
    input  wire        clk,
    input  wire        rst_n,
    // SPI slave pins (net Uno is master; sck/cs/mosi arrive level-shifted to 3.3 V). MISO is released
    // (Hi-Z) unless this port is selected, because the W5100 shares the same MISO wire.
    input  wire        sck,
    input  wire        cs_n,
    input  wire        mosi,
    output wire        miso,
    // decoded gateway status (all in the clk domain -- spi_slave already synchronised the pins)
    output reg  [7:0]  flags,
    output reg  [7:0]  ip0, ip1, ip2, ip3,
    output reg  [15:0] req,
    output wire        fresh,
    // v2: nexus RTC fields for the Uno to read back (binary, from the top's ds3231 instance)
    input  wire [7:0]  rtc_sec, rtc_min, rtc_hour, rtc_date, rtc_month, rtc_year,
    input  wire [7:0]  rtc_status,
    input  wire [7:0]  rtc_temp,
    // v2: time the Uno asks the nexus to load into the RTC (binary); set_req is a one-clock pulse
    output reg  [7:0]  set_sec, set_min, set_hour, set_date, set_month, set_year,
    output reg         set_req
);
    localparam [7:0] ID_BYTE = 8'h4E;          // 'N' -- lets the Uno confirm the link

    wire [7:0] rx_data;
    wire       rx_stb, cs_start, cs_active;
    wire       miso_int;
    reg  [7:0] tx_data;
    spi_slave u_ss (
        .clk(clk), .rst_n(rst_n), .sck(sck), .cs_n(cs_n), .mosi(mosi), .miso(miso_int),
        .rx_data(rx_data), .rx_stb(rx_stb), .cs_start(cs_start), .cs_active(cs_active),
        .tx_data(tx_data));
    assign miso = (cs_active & ~miso_int) ? 1'b0 : 1'bz;  // open-drain: low=0, release=1 (ext. pull-up to +5V)

    reg        have_cmd, rw;
    reg  [6:0] addr;
    reg [27:0] stale_cnt;
    assign fresh = |stale_cnt;

    function [7:0] rdreg(input [6:0] a);
        case (a)
            7'h00:   rdreg = ID_BYTE;
            7'h01:   rdreg = flags;
            7'h02:   rdreg = ip0;
            7'h03:   rdreg = ip1;
            7'h04:   rdreg = ip2;
            7'h05:   rdreg = ip3;
            7'h06:   rdreg = req[7:0];
            7'h07:   rdreg = req[15:8];
            7'h10:   rdreg = rtc_sec;
            7'h11:   rdreg = rtc_min;
            7'h12:   rdreg = rtc_hour;
            7'h13:   rdreg = rtc_date;
            7'h14:   rdreg = rtc_month;
            7'h15:   rdreg = rtc_year;
            7'h16:   rdreg = rtc_status;
            7'h17:   rdreg = rtc_temp;
            7'h20:   rdreg = set_sec;
            7'h21:   rdreg = set_min;
            7'h22:   rdreg = set_hour;
            7'h23:   rdreg = set_date;
            7'h24:   rdreg = set_month;
            7'h25:   rdreg = set_year;
            default: rdreg = 8'h00;
        endcase
    endfunction

    always @(posedge clk) begin
        if (!rst_n) begin
            have_cmd<=1'b0; rw<=1'b0; addr<=7'd0; tx_data<=ID_BYTE;
            flags<=8'd0; ip0<=8'd0; ip1<=8'd0; ip2<=8'd0; ip3<=8'd0; req<=16'd0; stale_cnt<=28'd0;
            set_sec<=8'd0; set_min<=8'd0; set_hour<=8'd0; set_date<=8'd1; set_month<=8'd1; set_year<=8'd0; set_req<=1'b0;
        end else begin
            set_req <= 1'b0;
            if (stale_cnt != 28'd0) stale_cnt <= stale_cnt - 28'd1;   // age out (overridden on activity)
            if (cs_start) begin
                have_cmd <= 1'b0;
            end else if (rx_stb) begin
                stale_cnt <= STALE[27:0];                             // any byte addressed to us = alive
                if (!have_cmd) begin
                    have_cmd <= 1'b1; rw <= rx_data[7]; addr <= rx_data[6:0];
                    tx_data  <= rdreg(rx_data[6:0]);
                end else begin
                    if (rw) case (addr)
                        7'h01: flags    <= rx_data;
                        7'h02: ip0      <= rx_data;
                        7'h03: ip1      <= rx_data;
                        7'h04: ip2      <= rx_data;
                        7'h05: ip3      <= rx_data;
                        7'h06: req[7:0] <= rx_data;
                        7'h07: req[15:8]<= rx_data;
                        7'h20: set_sec  <= rx_data;
                        7'h21: set_min  <= rx_data;
                        7'h22: set_hour <= rx_data;
                        7'h23: set_date <= rx_data;
                        7'h24: set_month<= rx_data;
                        7'h25: set_year <= rx_data;
                        7'h26: set_req  <= rx_data[0];
                        default: ;
                    endcase
                    addr    <= addr + 7'd1;
                    tx_data <= rdreg(addr + 7'd1);
                end
            end
        end
    end
endmodule
`default_nettype wire
