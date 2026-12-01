// sd_spi_tb.v -- verifies sd_spi against a behavioural SD-card SPI slave: the card answers CMD0/8/55/
// ACMD41/CMD58/CMD16 and a CMD17 block-0 read (0x55AA signature at offsets 510/511). Checks the
// controller initialises (SDHC), reads the block, and captures the signature. generated_by: claude-opus-4-8 (D-61)
`default_nettype none
`timescale 1ns/1ps

module sd_spi_tb;
    reg clk=1'b0; always #10 clk=~clk;      // 50 MHz
    reg rst_n=1'b0, start=1'b0;

    wire done, init_ok, card_hc, rd_ok;
    wire [7:0] sig_hi, sig_lo, last_r1;
    wire [3:0] stage;
    wire sck, cs_n, mosi;
    wire miso;

    sd_spi #(.CLK_DIV(2), .ACMD41_MAX(64)) dut (
        .clk(clk), .rst_n(rst_n), .start(start),
        .done(done), .init_ok(init_ok), .card_hc(card_hc), .rd_ok(rd_ok),
        .sig_hi(sig_hi), .sig_lo(sig_lo), .stage(stage), .last_r1(last_r1),
        .sck(sck), .cs_n(cs_n), .mosi(mosi), .miso(miso));

    // ---- behavioural SD-card SPI slave (mode 0) ----
    reg  miso_r = 1'b1;
    assign miso = cs_n ? 1'b1 : miso_r;     // idle high when deselected
    reg [7:0] insh=0, outsh=8'hFF;
    reg [3:0] rbit=0, tcnt=0;
    reg [7:0] cmdbuf [0:5];
    integer   ci=0; reg incmd=1'b0;
    reg [7:0] q [0:599];
    integer   qlen=0, qptr=0, a41=0, i;

    task build_resp;                         // decode cmdbuf -> response queue q[0..qlen-1]
        integer c, k;
        begin
            c = cmdbuf[0] & 8'h3F; qptr = 0;
            case (c)
                6'd0:  begin q[0]=8'h01; qlen=1; end                                   // CMD0 -> idle
                6'd8:  begin q[0]=8'h01; q[1]=8'h00; q[2]=8'h00; q[3]=8'h01; q[4]=8'hAA; qlen=5; end // CMD8 R7
                6'd55: begin q[0]=8'h01; qlen=1; end                                   // CMD55
                6'd41: begin a41=a41+1; q[0]=(a41>=3)?8'h00:8'h01; qlen=1; end          // ACMD41 ready after 3
                6'd58: begin q[0]=8'h00; q[1]=8'hC0; q[2]=8'hFF; q[3]=8'h80; q[4]=8'h00; qlen=5; end // CMD58 OCR, CCS=1
                6'd16: begin q[0]=8'h00; qlen=1; end                                   // CMD16
                6'd17: begin                                                           // CMD17 block read
                    q[0]=8'h00; q[1]=8'hFF; q[2]=8'hFF; q[3]=8'hFE;                     // R1, gap, gap, data token
                    for (k=0;k<512;k=k+1) q[4+k]=k[7:0];
                    q[4+510]=8'h55; q[4+511]=8'hAA;                                     // boot signature
                    q[516]=8'h00; q[517]=8'h00; qlen=518;                               // CRC
                end
                default: begin q[0]=8'h05; qlen=1; end                                 // illegal command
            endcase
        end
    endtask

    always @(negedge cs_n) begin rbit<=0; tcnt<=0; outsh<=8'hFF; miso_r<=1'b1; qptr=0; qlen=0; incmd<=0; ci<=0; end

    // present MISO on the falling edge; a byte's MSB is presented on the PREVIOUS byte's last falling
    always @(negedge sck) if (!cs_n) begin
        if (tcnt==4'd7) begin                              // load next byte, present its MSB
            if (qptr < qlen) begin outsh <= q[qptr]; miso_r <= q[qptr][7]; qptr = qptr+1; end
            else            begin outsh <= 8'hFF;    miso_r <= 1'b1; end
            tcnt <= 4'd0;
        end else begin                                     // shift out the next bit of the current byte
            outsh <= {outsh[6:0],1'b1}; miso_r <= outsh[6]; tcnt <= tcnt+4'd1;
        end
    end

    // sample MOSI on rising edge; decode commands at byte boundaries
    always @(posedge sck) if (!cs_n) begin
        if (rbit==4'd7) begin
            rbit <= 4'd0;
            if (!incmd) begin
                if ({insh[6:0],mosi}==8'h40 || ({insh[6:0],mosi} & 8'hC0)==8'h40) begin
                    incmd<=1'b1; ci<=1; cmdbuf[0]<={insh[6:0],mosi};
                end
            end else begin
                cmdbuf[ci] <= {insh[6:0],mosi};
                if (ci==5) begin incmd<=1'b0; build_resp; end
                else ci<=ci+1;
            end
        end else rbit <= rbit+4'd1;
        insh <= {insh[6:0], mosi};
    end

    // ---- check ----
    integer t;
    initial begin
        repeat (4) @(posedge clk); rst_n<=1'b1;
        @(posedge clk); start<=1'b1; @(posedge clk); start<=1'b0;
        t=0; while (!done && t<8000000) begin @(posedge clk); t=t+1; end
        if (!done) begin $display("FAIL: timeout, stage=%0d r1=%02h", stage, last_r1); $finish; end
        $display("done: init_ok=%b hc=%b rd_ok=%b stage=%0d sig=%02h%02h r1=%02h",
                 init_ok, card_hc, rd_ok, stage, sig_hi, sig_lo, last_r1);
        if (!init_ok)               begin $display("FAIL: init not ok (stage %0d)", stage); $finish; end
        if (!card_hc)               begin $display("FAIL: card_hc not set");   $finish; end
        if (!rd_ok)                 begin $display("FAIL: block read not ok");  $finish; end
        if (sig_hi!==8'h55 || sig_lo!==8'hAA) begin $display("FAIL: sig %02h%02h != 55AA", sig_hi, sig_lo); $finish; end
        $display("PASS: sd_spi -- init SDHC, read block 0, signature 55AA over SPI");
        $finish;
    end
    initial begin #40000000; $display("FAIL: global timeout (stage=%0d)", stage); $finish; end
endmodule
`default_nettype wire
