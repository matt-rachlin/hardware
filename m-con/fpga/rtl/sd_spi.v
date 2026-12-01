// sd_spi.v -- SD card bring-up over SPI mode. Runs the init handshake (CMD0 -> CMD8 -> ACMD41 loop ->
// CMD58 -> CMD16 for standard cards) then reads block 0 and captures its 0x55AA boot signature. This is
// a self-contained bring-up sequencer (proves the card talks + one block reads), not yet a general
// block device -- read/write of arbitrary blocks is the next increment.
//
// SPI mode 0 (CPOL0/CPHA0), MSB first, ~390 kHz (init must be <= 400 kHz). MOSI changes while SCK is
// low; MISO is sampled on the rising edge. CS/MOSI/SCK are FPGA outputs (3.3 V straight to the card),
// MISO an input.
//
// generated_by: claude-opus-4-8 (D-61)
`default_nettype none

module sd_spi #(
    parameter integer CLK_DIV      = 64,   // init sck = clk/(2*CLK_DIV): 50/128 ~= 390 kHz (init <=400k)
    parameter integer CLK_DIV_FAST = 2,    // post-init sck = clk/(2*CLK_DIV_FAST): /4 = 12.5 MHz
    parameter integer ACMD41_MAX   = 4000, // init-poll attempts before giving up
    parameter integer INIT_RETRY   = 8     // retry the whole init+read on a failure this many times
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       start,           // pulse: run init + read block 0
    output reg        done,            // 1 = finished (see ok flags)
    output reg        init_ok,         // card initialised
    output reg        card_hc,         // 1 = SDHC/SDXC (block addressing), 0 = byte addressing
    output reg        rd_ok,           // block 0 read completed (data token seen, 512 bytes clocked)
    output reg  [7:0] sig_hi,          // block 0 byte 510 (expect 0x55)
    output reg  [7:0] sig_lo,          // block 0 byte 511 (expect 0xAA)
    output reg  [3:0] stage,           // farthest point reached (debug)
    output reg  [7:0] last_r1,         // last R1 response (debug)
    // SPI to the card
    output reg        sck,
    output reg        cs_n,
    output reg        mosi,
    input  wire       miso
);
    // ---- byte transfer engine: shift `tx` out / capture into `rxb`, mode 0 ----
    reg  [7:0] tx, rxb;
    reg  [6:0] sh;
    reg        xstart, xbusy, xdone;
    reg  [3:0] xbit;
    reg  [15:0] xdiv;
    localparam [1:0] X_IDLE=2'd0, X_LO=2'd1, X_HI=2'd2;
    reg  [1:0] xst;
    localparam [15:0] DIV_M1  = CLK_DIV[15:0] - 16'd1;
    localparam [15:0] FAST_M1 = CLK_DIV_FAST[15:0] - 16'd1;
    localparam [15:0] A41_M1  = ACMD41_MAX[15:0] - 16'd1;
    reg fast;                          // 0 = init clock (slow), 1 = fast clock (post-init)
    wire [15:0] half = fast ? FAST_M1 : DIV_M1;

    always @(posedge clk) begin
        if (!rst_n) begin
            xst<=X_IDLE; xbusy<=1'b0; xdone<=1'b0; sck<=1'b0; mosi<=1'b1;
            xbit<=4'd0; xdiv<=16'd0; rxb<=8'd0; sh<=7'd0;
        end else begin
            xdone<=1'b0;
            case (xst)
                X_IDLE: if (xstart) begin
                    xbusy<=1'b1; xbit<=4'd0; xdiv<=16'd0; sck<=1'b0; sh<=tx[6:0]; mosi<=tx[7]; xst<=X_LO;
                end
                X_LO: if (xdiv>=half) begin        // end of low half -> rising edge, sample MISO
                    xdiv<=16'd0; sck<=1'b1; rxb<={rxb[6:0], miso}; xst<=X_HI;
                end else xdiv<=xdiv+16'd1;
                X_HI: if (xdiv>=half) begin         // end of high half -> falling edge, next bit
                    xdiv<=16'd0; sck<=1'b0;
                    if (xbit==4'd7) begin xbusy<=1'b0; xdone<=1'b1; xst<=X_IDLE; end
                    else begin xbit<=xbit+4'd1; sh<={sh[5:0],1'b0}; mosi<=sh[6]; xst<=X_LO; end
                end else xdiv<=xdiv+16'd1;
                default: xst<=X_IDLE;
            endcase
        end
    end

    // ---- command bytes for the current command ----
    reg [7:0] cmdb [0:5];
    reg [2:0] resp_n;            // extra response bytes after R1 (0, or 4 for R3/R7)
    reg [7:0] resp [0:3];

    // ---- sequencer ----
    localparam [4:0]
        S_IDLE=5'd0, S_PWR=5'd1,
        S_C0=5'd2, S_C8=5'd3, S_A55=5'd4, S_A41=5'd5, S_C58=5'd6, S_C16=5'd7,
        S_RCMD=5'd8, S_RTOK=5'd9, S_RDAT=5'd10, S_RCRC=5'd11, S_END=5'd12, S_FAIL=5'd13,
        CR_SEND=5'd14, CR_R1=5'd15, CR_RESP=5'd16, CR_TRAIL=5'd17;
    reg [4:0]  st, ret;
    reg        ph;              // 0 = issue a byte, 1 = wait for it
    reg [2:0]  cbi;            // command byte index 0..5
    reg [4:0]  r1try;          // R1 poll attempts
    reg [1:0]  rbi;            // response byte index
    reg [3:0]  pwi;            // power-up dummy bytes
    reg [15:0] acnt;           // ACMD41 iterations
    reg [15:0] tok_wait;       // data-token wait (read latency)
    reg [3:0]  retries;        // whole-sequence retry count
    reg [9:0]  datai;          // data byte index 0..511
    reg        r1_ok;          // last command's R1 == 0x00

    // helper: load a 6-byte command
    task set_cmd(input [7:0] idx, input [31:0] arg, input [7:0] crc, input [2:0] rn);
        begin
            cmdb[0]<=idx; cmdb[1]<=arg[31:24]; cmdb[2]<=arg[23:16];
            cmdb[3]<=arg[15:8]; cmdb[4]<=arg[7:0]; cmdb[5]<=crc; resp_n<=rn;
        end
    endtask

    always @(posedge clk) begin
        if (!rst_n) begin
            st<=S_IDLE; ret<=S_IDLE; ph<=1'b0; xstart<=1'b0; cs_n<=1'b1; tx<=8'hFF;
            done<=1'b0; init_ok<=1'b0; card_hc<=1'b0; rd_ok<=1'b0; sig_hi<=8'd0; sig_lo<=8'd0;
            stage<=4'd0; last_r1<=8'hFF; cbi<=3'd0; r1try<=5'd0; rbi<=2'd0; pwi<=4'd0;
            acnt<=16'd0; tok_wait<=16'd0; datai<=10'd0; r1_ok<=1'b0; resp_n<=3'd0;
            fast<=1'b0; retries<=4'd0;
        end else begin
            xstart<=1'b0;                              // default: one-cycle pulse
            case (st)
                S_IDLE: if (start) begin
                    done<=1'b0; init_ok<=1'b0; rd_ok<=1'b0; card_hc<=1'b0; stage<=4'd0;
                    fast<=1'b0; retries<=4'd0;                       // fresh run: slow clock, no retries yet
                    cs_n<=1'b1; pwi<=4'd0; ph<=1'b0; st<=S_PWR;      // 80+ clocks, CS high
                end
                // ---- power-up: 10 x 0xFF with CS de-asserted ----
                S_PWR: if (!ph) begin
                        if (!xbusy) begin tx<=8'hFF; xstart<=1'b1; ph<=1'b1; end
                    end else if (xdone) begin
                        ph<=1'b0;
                        if (pwi==4'd9) begin cs_n<=1'b0; set_cmd(8'h40,32'd0,8'h95,3'd0); cbi<=3'd0; ret<=S_C0; st<=CR_SEND; end
                        else pwi<=pwi+4'd1;
                    end

                // ================= command runner =================
                CR_SEND: if (!ph) begin
                        if (!xbusy) begin tx<=cmdb[cbi]; xstart<=1'b1; ph<=1'b1; end
                    end else if (xdone) begin
                        ph<=1'b0;
                        if (cbi==3'd5) begin r1try<=5'd0; st<=CR_R1; end
                        else cbi<=cbi+3'd1;
                    end
                CR_R1: if (!ph) begin
                        if (!xbusy) begin tx<=8'hFF; xstart<=1'b1; ph<=1'b1; end
                    end else if (xdone) begin
                        ph<=1'b0;
                        if (!rxb[7]) begin                          // R1 seen (MSB clear)
                            last_r1<=rxb; r1_ok<=(rxb==8'h00); rbi<=2'd0;
                            st<=(resp_n!=3'd0) ? CR_RESP : CR_TRAIL;
                        end else if (r1try==5'd19) begin last_r1<=8'hFF; r1_ok<=1'b0; st<=CR_TRAIL; end
                        else r1try<=r1try+5'd1;
                    end
                CR_RESP: if (!ph) begin
                        if (!xbusy) begin tx<=8'hFF; xstart<=1'b1; ph<=1'b1; end
                    end else if (xdone) begin
                        ph<=1'b0; resp[rbi]<=rxb;
                        if (rbi==2'd3) st<=CR_TRAIL; else rbi<=rbi+2'd1;
                    end
                CR_TRAIL: if (!ph) begin                            // 8 trailing clocks, then return
                        if (!xbusy) begin tx<=8'hFF; xstart<=1'b1; ph<=1'b1; end
                    end else if (xdone) begin ph<=1'b0; st<=ret; end

                // ================= init sequence =================
                S_C0: if (r1_ok || last_r1==8'h01) begin            // idle state reached
                        stage<=4'd1; set_cmd(8'h48,32'h000001AA,8'h87,3'd4); cbi<=3'd0; ret<=S_C8; st<=CR_SEND;
                    end else st<=S_FAIL;
                S_C8: begin                                         // R7 echo in resp[]; v2 card if 0x1AA
                        stage<=4'd2; acnt<=16'd0;
                        set_cmd(8'h77,32'd0,8'h01,3'd0); cbi<=3'd0; ret<=S_A55; st<=CR_SEND;   // CMD55
                    end
                S_A55: begin set_cmd(8'h69,32'h40000000,8'h01,3'd0); cbi<=3'd0; ret<=S_A41; st<=CR_SEND; end  // ACMD41 (HCS)
                S_A41: if (r1_ok) begin                             // R1==0 -> initialised
                        stage<=4'd3; set_cmd(8'h7A,32'd0,8'h01,3'd4); cbi<=3'd0; ret<=S_C58; st<=CR_SEND;     // CMD58
                    end else if (acnt>=A41_M1) st<=S_FAIL;
                    else begin acnt<=acnt+16'd1; set_cmd(8'h77,32'd0,8'h01,3'd0); cbi<=3'd0; ret<=S_A55; st<=CR_SEND; end
                S_C58: begin
                        stage<=4'd4; card_hc<=resp[0][6];           // OCR bit30 (CCS) -> byte0 bit6
                        if (resp[0][6]) begin init_ok<=1'b1; fast<=1'b1; stage<=4'd5;   // init done -> go fast
                            set_cmd(8'h51,32'd0,8'h01,3'd0); cbi<=3'd0; ret<=S_RCMD; st<=CR_SEND; end // CMD17 blk0 (HC: block addr 0)
                        else begin set_cmd(8'h50,32'h00000200,8'h01,3'd0); cbi<=3'd0; ret<=S_C16; st<=CR_SEND; end // CMD16 512
                    end
                S_C16: begin init_ok<=1'b1; fast<=1'b1; stage<=4'd5;                    // init done -> go fast
                        set_cmd(8'h51,32'd0,8'h01,3'd0); cbi<=3'd0; ret<=S_RCMD; st<=CR_SEND;         // CMD17 blk0 (byte addr 0)
                    end
                // ---- read block 0 ----
                S_RCMD: if (r1_ok) begin stage<=4'd6; tok_wait<=16'd0; ph<=1'b0; st<=S_RTOK; end else st<=S_FAIL;
                S_RTOK: if (!ph) begin                              // wait for the 0xFE data token
                        if (!xbusy) begin tx<=8'hFF; xstart<=1'b1; ph<=1'b1; end
                    end else if (xdone) begin
                        ph<=1'b0;
                        if (rxb==8'hFE) begin stage<=4'd7; datai<=10'd0; st<=S_RDAT; end
                        else if (&tok_wait) st<=S_FAIL;         // ~1.3s at 390kHz
                        else tok_wait<=tok_wait+16'd1;
                    end
                S_RDAT: if (!ph) begin                              // clock 512 data bytes
                        if (!xbusy) begin tx<=8'hFF; xstart<=1'b1; ph<=1'b1; end
                    end else if (xdone) begin
                        ph<=1'b0;
                        if (datai==10'd510) sig_hi<=rxb;
                        if (datai==10'd511) sig_lo<=rxb;
                        if (datai==10'd511) begin rbi<=2'd0; st<=S_RCRC; end
                        else datai<=datai+10'd1;
                    end
                S_RCRC: if (!ph) begin                              // 2 CRC bytes (discarded)
                        if (!xbusy) begin tx<=8'hFF; xstart<=1'b1; ph<=1'b1; end
                    end else if (xdone) begin
                        ph<=1'b0; rd_ok<=1'b1; stage<=4'd8;
                        if (rbi==2'd1) st<=S_END; else rbi<=rbi+2'd1;
                    end
                S_END:  begin cs_n<=1'b1; done<=1'b1; st<=S_IDLE; end
                S_FAIL: if (retries < INIT_RETRY[3:0]) begin        // hiccup -> restart the whole sequence
                        retries<=retries+4'd1; init_ok<=1'b0; rd_ok<=1'b0; card_hc<=1'b0; fast<=1'b0;
                        cs_n<=1'b1; pwi<=4'd0; ph<=1'b0; st<=S_PWR;
                    end else begin cs_n<=1'b1; done<=1'b1; st<=S_IDLE; end
                default: st<=S_IDLE;
            endcase
        end
    end
endmodule
`default_nettype wire
