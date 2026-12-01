// spi_slave_tb.v -- drives spi_slave as a mode-0 SPI master: check received bytes and MISO readback.
// generated_by: claude-opus-4-8 (D-61)
`default_nettype none
`timescale 1ns/1ps

module spi_slave_tb;
    reg clk = 1'b0; always #10 clk = ~clk;      // 50 MHz
    reg rst_n = 1'b0;

    reg  sck = 1'b0, cs_n = 1'b1, mosi = 1'b0;
    wire miso;
    wire [7:0] rx_data;
    wire       rx_stb, cs_start, cs_active;
    reg  [7:0] tx_data = 8'h6D;                  // the byte the DUT will shift back ('m')

    spi_slave dut (
        .clk(clk), .rst_n(rst_n), .sck(sck), .cs_n(cs_n), .mosi(mosi), .miso(miso),
        .rx_data(rx_data), .rx_stb(rx_stb), .cs_start(cs_start), .cs_active(cs_active),
        .tx_data(tx_data));

    // capture bytes the DUT reports
    reg [7:0] got [0:7];
    integer ngot = 0;
    always @(posedge clk) if (rx_stb) begin got[ngot] = rx_data; ngot = ngot + 1; end

    localparam HALF = 200;                        // SCK half-period (ns) >> clk, so the synchroniser sees edges
    reg [7:0] rdback;

    // one mode-0 byte: set MOSI, rising edge (DUT samples MOSI, we sample MISO), falling edge
    task xfer(input [7:0] tx);
        integer i;
        begin
            rdback = 8'h00;
            for (i = 7; i >= 0; i = i - 1) begin
                mosi = tx[i];
                #HALF; sck = 1'b1;                // rising
                rdback[i] = miso;                 // master samples MISO on the rising edge
                #HALF; sck = 1'b0;                // falling
            end
        end
    endtask

    integer errors = 0;
    task expect8(input [7:0] a, input [7:0] b, input [127:0] what);
        if (a !== b) begin $display("FAIL %0s: got 0x%02h expected 0x%02h", what, a, b); errors = errors + 1; end
    endtask

    initial begin
        repeat (4) @(posedge clk); rst_n = 1'b1;
        repeat (4) @(posedge clk);

        cs_n = 1'b0;                              // begin transaction
        #HALF;
        xfer(8'h81);                              // command byte (write reg 0x01)
        xfer(8'h3C);                              // data byte
        xfer(8'hA5);                              // another
        #HALF; cs_n = 1'b1;                       // end transaction
        repeat (8) @(posedge clk);

        // checks
        if (ngot !== 3) begin $display("FAIL: got %0d bytes, expected 3", ngot); errors = errors + 1; end
        else begin
            expect8(got[0], 8'h81, "byte0");
            expect8(got[1], 8'h3C, "byte1");
            expect8(got[2], 8'hA5, "byte2");
        end
        // MISO readback of the last byte should be the DUT's tx_data (0x6D), reloaded each byte
        expect8(rdback, 8'h6D, "miso readback");

        if (errors == 0) $display("PASS: spi_slave received 0x81 0x3C 0xA5, MISO returned 0x6D");
        else             $display("FAIL: %0d error(s)", errors);
        $finish;
    end
    initial begin #500000; $display("FAIL: timeout"); $finish; end
endmodule
`default_nettype wire
