// spi_regs.v -- register file behind spi_slave: the Nano (SPI master) reads/writes m-con registers.
//
// Protocol: each transaction is byte 0 = command (bit7 = R/W, 1=write; bits6:0 = address), then data
// bytes with the address auto-incrementing. On a read the slave returns reg[addr] on the byte after
// the command. Writing any register sets `host_active`, which mojo_top uses to hand the meters and
// the HCMS digits over to the host (until then they free-run). Registers:
//   0x00 ID (r, 0x6D 'm')  0x01 STATUS (r)  0x02 IRQ_EN (w)
//   0x10..13 meter0..3 level (w, 0..127)    0x40..43 HCMS digit0..3 (w, 0..9)
// A single `hcms_load` pulse fires at the end of a transaction that wrote any HCMS digit, so all four
// settle before the display reloads.
//
// generated_by: claude-opus-4-8 (D-61)
`default_nettype none

module spi_regs (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [7:0] rx_data,     // from spi_slave
    input  wire       rx_stb,
    input  wire       cs_start,
    input  wire       cs_active,
    output reg  [7:0] tx_data,     // to spi_slave (byte to shift back)
    // register outputs
    output reg  [6:0] meter0, meter1, meter2, meter3,
    output reg  [3:0] hdig0, hdig1, hdig2, hdig3,
    output reg        hcms_load,
    output reg        host_active,
    // live RTC fields from ds3231; snapshotted here on rtc_tick so a read is coherent
    input  wire [7:0] rtc_sec, rtc_min, rtc_hour, rtc_date, rtc_month, rtc_year,
    input  wire       rtc_osf,
    input  wire signed [9:0] rtc_temp_q,   // temperature in 0.25 C units
    input  wire       rtc_tick,
    input  wire       rtc_err
);
    localparam [7:0] ID_BYTE = 8'h6D;   // 'm' -- lets the Nano confirm the link

    reg       have_cmd, rw;
    reg [6:0] addr;
    reg [7:0] irq_en;
    reg       hcms_dirty, cs_active_d;
    reg [7:0] s_sec, s_min, s_hour, s_date, s_month, s_year;   // RTC snapshot
    reg       s_osf, s_err;
    reg signed [9:0] s_temp;

    function [7:0] rdreg(input [6:0] a);
        case (a)
            7'h00:   rdreg = ID_BYTE;
            7'h01:   rdreg = {host_active, 7'd0};      // STATUS (placeholder: host_active in bit7)
            7'h02:   rdreg = irq_en;
            7'h10:   rdreg = {1'b0, meter0};
            7'h11:   rdreg = {1'b0, meter1};
            7'h12:   rdreg = {1'b0, meter2};
            7'h13:   rdreg = {1'b0, meter3};
            7'h40:   rdreg = {4'd0, hdig0};
            7'h41:   rdreg = {4'd0, hdig1};
            7'h42:   rdreg = {4'd0, hdig2};
            7'h43:   rdreg = {4'd0, hdig3};
            7'h20:   rdreg = s_sec;
            7'h21:   rdreg = s_min;
            7'h22:   rdreg = s_hour;
            7'h23:   rdreg = s_date;
            7'h24:   rdreg = s_month;
            7'h25:   rdreg = s_year;
            7'h26:   rdreg = {6'd0, s_err, s_osf};   // RTC status
            7'h27:   rdreg = s_temp[9:2];            // temperature, integer degrees C (signed)
            7'h28:   rdreg = {6'd0, s_temp[1:0]};    // quarter-degrees (0..3)
            default: rdreg = 8'h00;
        endcase
    endfunction

    always @(posedge clk) begin
        if (!rst_n) begin
            have_cmd <= 1'b0; rw <= 1'b0; addr <= 7'd0; irq_en <= 8'd0; tx_data <= ID_BYTE;
            meter0 <= 7'd30; meter1 <= 7'd60; meter2 <= 7'd90; meter3 <= 7'd115;   // visible defaults
            hdig0 <= 4'd0; hdig1 <= 4'd0; hdig2 <= 4'd0; hdig3 <= 4'd0;
            hcms_load <= 1'b0; host_active <= 1'b0; hcms_dirty <= 1'b0; cs_active_d <= 1'b0;
            s_sec<=8'd0; s_min<=8'd0; s_hour<=8'd0; s_date<=8'd0; s_month<=8'd0; s_year<=8'd0;
            s_osf<=1'b0; s_err<=1'b0; s_temp<=10'sd0;
        end else begin
            hcms_load <= 1'b0;
            cs_active_d <= cs_active;
            if (rtc_tick) begin              // snapshot the RTC on each fresh reading
                s_sec<=rtc_sec; s_min<=rtc_min; s_hour<=rtc_hour; s_date<=rtc_date;
                s_month<=rtc_month; s_year<=rtc_year; s_osf<=rtc_osf; s_err<=rtc_err; s_temp<=rtc_temp_q;
            end
            if (cs_active_d && !cs_active && hcms_dirty) begin  // transaction ended, HCMS changed
                hcms_load <= 1'b1; hcms_dirty <= 1'b0;
            end
            if (cs_start) begin
                have_cmd <= 1'b0;
            end else if (rx_stb) begin
                if (!have_cmd) begin
                    have_cmd <= 1'b1; rw <= rx_data[7]; addr <= rx_data[6:0];
                    tx_data  <= rdreg(rx_data[6:0]);            // present reg for the first read byte
                end else begin
                    if (rw) begin
                        host_active <= 1'b1;
                        case (addr)
                            7'h02: irq_en <= rx_data;
                            7'h10: meter0 <= rx_data[6:0];
                            7'h11: meter1 <= rx_data[6:0];
                            7'h12: meter2 <= rx_data[6:0];
                            7'h13: meter3 <= rx_data[6:0];
                            7'h40: begin hdig0 <= rx_data[3:0]; hcms_dirty <= 1'b1; end
                            7'h41: begin hdig1 <= rx_data[3:0]; hcms_dirty <= 1'b1; end
                            7'h42: begin hdig2 <= rx_data[3:0]; hcms_dirty <= 1'b1; end
                            7'h43: begin hdig3 <= rx_data[3:0]; hcms_dirty <= 1'b1; end
                            default: ;
                        endcase
                    end
                    addr    <= addr + 7'd1;
                    tx_data <= rdreg(addr + 7'd1);              // next reg for the next read byte
                end
            end
        end
    end
endmodule
`default_nettype wire
