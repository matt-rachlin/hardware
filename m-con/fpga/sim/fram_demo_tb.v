// fram_demo_tb.v -- exercises fram_demo against a behavioural FM16W08 model AND a behavioural DS3231
// I2C slave, and decodes the two-line UART report to confirm the FRAM self-test PASSes and the RTC
// line reads back the slave's known time/temperature. MAGIC_ADDR is preloaded so persistence = HELD.
// generated_by: claude-opus-4-8 (D-61)
`default_nettype none
`timescale 1ns/1ps

module fram_demo_tb;
    localparam integer CPB    = 8;         // UART clocks/bit (fast for sim)
    localparam integer BIT_NS = CPB*20;    // 50 MHz -> 20 ns/clk
    localparam integer MARCHN = 512;
    localparam integer RLEN   = 131;       // three-line report length
    localparam [12:0]  MAGIC_ADDR = 13'h1FFF;
    localparam [7:0]   MAGIC = 8'hA5;

    reg clk=1'b0; always #10 clk=~clk;     // 50 MHz
    reg rst_n=1'b0;

    wire [12:0] a;
    wire [7:0]  dq;
    wire        ce_n, oe_n, we_n, tx;
    tri1        scl, sda;                  // I2C bus, pulled high
    tri1        rtc_int;                   // INT/SQW idle-high (no alarm)
    wire        sd_cs, sd_clk, sd_mosi;    // SD SPI (driven by the DUT)
    wire        sd_miso;                   // driven by the SD card model below

    fram_demo #(.MARCH_N(MARCHN), .CLKS_PER_BIT(CPB), .REPORT_GAP(50),
                .T_SETUP(1), .T_ACTIVE(2), .T_HOLD(1), .T_PRE(1),
                .RTC_QUARTER(2), .RTC_REFRESH(4),
                .SD_CLK_DIV(2), .SD_CLK_DIV_FAST(1), .SD_ACMD41(64)) dut (
        .clk(clk), .rst_n(rst_n),
        .fram_a(a), .fram_dq(dq), .fram_ce_n(ce_n), .fram_oe_n(oe_n), .fram_we_n(we_n),
        .uart_tx(tx), .scl(scl), .sda(sda), .rtc_int(rtc_int),
        .sd_cs(sd_cs), .sd_clk(sd_clk), .sd_mosi(sd_mosi), .sd_miso(sd_miso));

    // ---- behavioural SD-card SPI slave (mode 0): CMD0/8/55/ACMD41/CMD58/CMD16 + CMD17 block 0 ----
    reg  sd_miso_r = 1'b1;
    assign sd_miso = sd_cs ? 1'b1 : sd_miso_r;
    reg [7:0] sd_insh=0, sd_outsh=8'hFF;
    reg [3:0] sd_rbit=0, sd_tcnt=0;
    reg [7:0] sd_cmd [0:5];
    integer   sd_ci=0; reg sd_incmd=1'b0;
    reg [7:0] sq [0:599];
    integer   sqlen=0, sqptr=0, sd_a41=0;
    task sd_build; integer c, k; begin
        c = sd_cmd[0] & 8'h3F; sqptr=0;
        case (c)
            6'd0:  begin sq[0]=8'h01; sqlen=1; end
            6'd8:  begin sq[0]=8'h01; sq[1]=8'h00; sq[2]=8'h00; sq[3]=8'h01; sq[4]=8'hAA; sqlen=5; end
            6'd55: begin sq[0]=8'h01; sqlen=1; end
            6'd41: begin sd_a41=sd_a41+1; sq[0]=(sd_a41>=3)?8'h00:8'h01; sqlen=1; end
            6'd58: begin sq[0]=8'h00; sq[1]=8'hC0; sq[2]=8'hFF; sq[3]=8'h80; sq[4]=8'h00; sqlen=5; end
            6'd16: begin sq[0]=8'h00; sqlen=1; end
            6'd17: begin sq[0]=8'h00; sq[1]=8'hFF; sq[2]=8'hFF; sq[3]=8'hFE;
                         for (k=0;k<512;k=k+1) sq[4+k]=k[7:0];
                         sq[4+510]=8'h55; sq[4+511]=8'hAA; sq[516]=8'h00; sq[517]=8'h00; sqlen=518; end
            default: begin sq[0]=8'h05; sqlen=1; end
        endcase
    end endtask
    always @(negedge sd_cs) begin sd_rbit<=0; sd_tcnt<=0; sd_outsh<=8'hFF; sd_miso_r<=1'b1; sqptr=0; sqlen=0; sd_incmd<=0; sd_ci<=0; end
    always @(negedge sd_clk) if (!sd_cs) begin
        if (sd_tcnt==4'd7) begin
            if (sqptr<sqlen) begin sd_outsh<=sq[sqptr]; sd_miso_r<=sq[sqptr][7]; sqptr=sqptr+1; end
            else             begin sd_outsh<=8'hFF;     sd_miso_r<=1'b1; end
            sd_tcnt<=4'd0;
        end else begin sd_outsh<={sd_outsh[6:0],1'b1}; sd_miso_r<=sd_outsh[6]; sd_tcnt<=sd_tcnt+4'd1; end
    end
    always @(posedge sd_clk) if (!sd_cs) begin
        if (sd_rbit==4'd7) begin
            sd_rbit<=4'd0;
            if (!sd_incmd) begin
                if (({sd_insh[6:0],sd_mosi} & 8'hC0)==8'h40) begin sd_incmd<=1'b1; sd_ci<=1; sd_cmd[0]<={sd_insh[6:0],sd_mosi}; end
            end else begin
                sd_cmd[sd_ci]<={sd_insh[6:0],sd_mosi};
                if (sd_ci==5) begin sd_incmd<=1'b0; sd_build; end else sd_ci<=sd_ci+1;
            end
        end else sd_rbit<=sd_rbit+4'd1;
        sd_insh<={sd_insh[6:0],sd_mosi};
    end

    // ---- behavioural FM16W08 (async, SRAM-like) ----
    reg [7:0] mem [0:8191];
    reg [7:0] dq_out; reg dq_drv;
    assign dq = dq_drv ? dq_out : 8'bz;
    always @(*) begin
        if (!ce_n && !oe_n && we_n) begin dq_drv=1'b1; dq_out=mem[a]; end
        else dq_drv=1'b0;
    end
    always @(posedge we_n) if (!ce_n) mem[a] <= dq;
    integer j;
    initial begin
        for (j=0;j<8192;j=j+1) mem[j]=8'hXX;
        mem[MAGIC_ADDR]=MAGIC;                          // a previous run left the magic -> HELD
    end

    // ---- behavioural DS3231 slave at 0x68 (12:30:45 2026-09-27, 21.25 C) ----
    reg  s_drv = 1'b0;
    assign sda = s_drv ? 1'b0 : 1'bz;
    reg [7:0] rmem [0:18];
    integer k;
    initial begin
        for (k=0;k<19;k=k+1) rmem[k]=8'h00;
        rmem[0]=8'h45; rmem[1]=8'h30; rmem[2]=8'h12;    // 12:30:45 (BCD)
        rmem[4]=8'h27; rmem[5]=8'h09; rmem[6]=8'h26;    // date 27, month 09, year 26
        rmem[17]=8'h15; rmem[18]=8'h40;                 // temp 21 C + 0.25 -> temp_q = 85
    end
    localparam SL_IDLE=2'd0, SL_ADDR=2'd1, SL_REGW=2'd2, SL_READ=2'd3;
    reg [1:0] mode = SL_IDLE;
    reg [3:0] nbit = 0;
    reg [7:0] rxsh = 0, txsh = 0;
    reg [4:0] ptr = 0;
    always @(negedge sda) if (scl === 1'b1) begin mode<=SL_ADDR; nbit<=0; s_drv<=0; end
    always @(posedge sda) if (scl === 1'b1) begin mode<=SL_IDLE; s_drv<=0; end
    always @(negedge scl) begin
        case (mode)
            SL_ADDR, SL_REGW: s_drv <= (nbit==8) ? ((mode==SL_ADDR) ? (rxsh[7:1]==7'h68) : 1'b1) : 1'b0;
            SL_READ:          s_drv <= (nbit<8) ? ~txsh[7] : 1'b0;
            default:          s_drv <= 1'b0;
        endcase
    end
    always @(posedge scl) begin
        case (mode)
            SL_ADDR, SL_REGW: if (nbit<8) rxsh <= {rxsh[6:0], sda};
            SL_READ:          if (nbit<8) txsh <= {txsh[6:0], 1'b0};
            default: ;
        endcase
        if (nbit==8) begin
            nbit <= 0;
            case (mode)
                SL_ADDR: if (rxsh[7:1]==7'h68) begin
                             if (rxsh[0]) begin mode<=SL_READ; txsh<=rmem[ptr]; end else mode<=SL_REGW;
                         end else mode<=SL_IDLE;
                SL_REGW: begin ptr <= rxsh[4:0]; mode<=SL_IDLE; end
                SL_READ: if (sda===1'b1) mode<=SL_IDLE;
                         else begin ptr<=ptr+5'd1; txsh<=rmem[ptr+5'd1]; end
                default: ;
            endcase
        end else nbit <= nbit + 4'd1;
    end

    // ---- UART decoder ----
    reg [7:0] rx [0:511];
    integer   rxn=0;
    reg [7:0] b; integer i;
    initial begin : decode
        forever begin
            @(negedge tx); #(BIT_NS*3/2);
            for (i=0;i<8;i=i+1) begin b[i]=tx; #(BIT_NS); end
            if (rxn<512) begin rx[rxn]=b; rxn=rxn+1; end
        end
    end

    // ---- checker ---- SD init+read completes an unknown number of reports in (slow
    // init, then the 512-byte block read); scan the collected reports and validate the
    // newest one whose SD line shows the read done (rd:K, stage 8). Three reports fit rx[].
    integer t, o, rk;
    initial begin
        repeat (4) @(posedge clk); rst_n<=1'b1;
        t=0; while (rxn < 3*RLEN && t < 20000000) begin @(posedge clk); t=t+1; end
        if (rxn < 2*RLEN) begin $display("FAIL: only %0d report bytes (timeout)", rxn); $finish; end
        o = -1;
        for (rk=(rxn/RLEN)-1; rk>=0; rk=rk-1)
            if (o<0 && rx[rk*RLEN+109]==="K" && rx[rk*RLEN+122]==="8") o = rk*RLEN;
        if (o<0) begin
            o = RLEN;   // no completed SD read found; show report 2's SD line in the failure
            $display("FAIL: SD read never completed -- last SD line stage=%c rd=%c",
                     rx[o+122], rx[o+109]); $finish;
        end
        $write("line1: "); for (i=0;i<49;i=i+1)   $write("%c", rx[o+i]); $write("\n");
        $write("line2: "); for (i=51;i<93;i=i+1)  $write("%c", rx[o+i]); $write("\n");
        $write("line3: "); for (i=95;i<129;i=i+1) $write("%c", rx[o+i]); $write("\n");
        // FRAM line: [10]=persist [14]=data [18]=march [48]=result
        if (rx[o+10]!=="H") begin $display("FAIL: persist %c", rx[o+10]); $finish; end
        if (rx[o+14]!=="P") begin $display("FAIL: data %c",    rx[o+14]); $finish; end
        if (rx[o+18]!=="P") begin $display("FAIL: march %c",   rx[o+18]); $finish; end
        if (rx[o+48]!=="P") begin $display("FAIL: result %c",  rx[o+48]); $finish; end
        // RTC line: banner + key fields (sec=45, hour=12, temp=+21)
        if (rx[o+51]!=="R"||rx[o+52]!=="T"||rx[o+53]!=="C") begin $display("FAIL: no RTC banner"); $finish; end
        if (rx[o+66]!=="1"||rx[o+67]!=="2") begin $display("FAIL: hour!=12 (%c%c)", rx[o+66],rx[o+67]); $finish; end
        if (rx[o+72]!=="4"||rx[o+73]!=="5") begin $display("FAIL: sec!=45 (%c%c)",  rx[o+72],rx[o+73]); $finish; end
        if (rx[o+77]!=="+"||rx[o+78]!=="2"||rx[o+79]!=="1") begin $display("FAIL: temp!=+21 (%c%c%c)", rx[o+77],rx[o+78],rx[o+79]); $finish; end
        // SD line: [100]=init [104]=type [109]=rd [114..117]=signature [122]=stage
        if (rx[o+100]!=="K") begin $display("FAIL: SD init %c",  rx[o+100]); $finish; end
        if (rx[o+104]!=="H") begin $display("FAIL: SD type %c",  rx[o+104]); $finish; end
        if (rx[o+109]!=="K") begin $display("FAIL: SD read %c",  rx[o+109]); $finish; end
        if (rx[o+114]!=="5"||rx[o+115]!=="5"||rx[o+116]!=="A"||rx[o+117]!=="A")
            begin $display("FAIL: SD sig %c%c%c%c", rx[o+114],rx[o+115],rx[o+116],rx[o+117]); $finish; end
        if (rx[o+122]!=="8") begin $display("FAIL: SD stage %c", rx[o+122]); $finish; end
        if (mem[MAGIC_ADDR]!==MAGIC) begin $display("FAIL: magic not rewritten"); $finish; end
        $display("PASS: fram_demo -- FRAM R:P, RTC 12:30:45 21C, SD init SDHC + block0 sig 55AA");
        $finish;
    end
    initial begin #60000000; $display("FAIL: global timeout (rxn=%0d)", rxn); $finish; end
endmodule
`default_nettype wire
