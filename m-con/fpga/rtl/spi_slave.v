// spi_slave.v -- byte-level SPI slave (mode 0, MSB-first) for the Nano <-> FPGA link.
//
// The Nano is the SPI master; this is the slave on the FPGA (Mojo nexus). SCK/CS/MOSI arrive from
// the 5 V Nano through level shifters and are asynchronous to the 50 MHz clock, so they are brought
// into the clock domain with 2-3 FF synchronisers before any edge is derived. Mode 0: MISO is set
// up on the falling edge of SCK (and the first bit at CS assertion), the master samples MOSI on the
// rising edge. This module is byte-oriented: it raises `rx_stb` for one clock with each received
// byte and presents `tx_data` (from the register file) as the byte to shift back. A higher-level
// register FSM turns the byte stream into the command/address/data protocol (see docs/design/).
//
// generated_by: claude-opus-4-8 (D-61)
`default_nettype none

module spi_slave (
    input  wire       clk,
    input  wire       rst_n,
    // asynchronous SPI pins from the Nano (level-shifted to 3.3 V)
    input  wire       sck,
    input  wire       cs_n,
    input  wire       mosi,
    output wire       miso,
    // byte-level interface to the register file
    output reg  [7:0] rx_data,     // last byte received from the master
    output reg        rx_stb,      // one-clock pulse when rx_data is valid
    output reg        cs_start,    // one-clock pulse on CS asserting (start of a transaction)
    output wire       cs_active,   // high for the whole transaction
    input  wire [7:0] tx_data      // byte to shift out next (register file drives this)
);
    // ---- synchronise the async inputs into the clk domain ----
    reg [2:0] sck_s;
    reg [1:0] cs_s, mosi_s;
    always @(posedge clk) begin
        sck_s  <= {sck_s[1:0], sck};
        cs_s   <= {cs_s[0], cs_n};
        mosi_s <= {mosi_s[0], mosi};
    end
    wire sck_rise = (sck_s[2:1] == 2'b01);
    wire sck_fall = (sck_s[2:1] == 2'b10);
    wire cs_fall  = (cs_s == 2'b10);   // CS_n 1 -> 0
    assign cs_active = ~cs_s[1];

    // ---- shift engine ----
    reg [2:0] bitcnt;
    reg [6:0] rxsh;                    // holds the 7 bits before the 8th, which forms rx_data directly
    reg [7:0] txsh;
    reg       reload;                  // load the next tx byte on the coming falling edge

    always @(posedge clk) begin
        if (!rst_n) begin
            bitcnt <= 3'd0; rxsh <= 7'd0; txsh <= 8'd0; reload <= 1'b0;
            rx_data <= 8'd0; rx_stb <= 1'b0; cs_start <= 1'b0;
        end else begin
            rx_stb <= 1'b0; cs_start <= 1'b0;
            if (cs_fall) begin
                bitcnt <= 3'd0; txsh <= tx_data; reload <= 1'b0; cs_start <= 1'b1;
            end else if (cs_active) begin
                if (sck_rise) begin
                    rxsh <= {rxsh[5:0], mosi_s[1]};              // sample MOSI (mode 0)
                    if (bitcnt == 3'd7) begin
                        rx_data <= {rxsh[6:0], mosi_s[1]};
                        rx_stb  <= 1'b1;
                        bitcnt  <= 3'd0;
                        reload  <= 1'b1;                         // fetch next tx byte on the falling edge
                    end else bitcnt <= bitcnt + 3'd1;
                end
                if (sck_fall) begin
                    if (reload) begin txsh <= tx_data; reload <= 1'b0; end
                    else            txsh <= {txsh[6:0], 1'b0};   // present the next MISO bit
                end
            end
        end
    end

    assign miso = txsh[7];             // MSB first; master ignores it while CS is high
endmodule
`default_nettype wire
