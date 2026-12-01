// fram_only.v -- FRAM-only bring-up top (v2 perfboard test): just the FM16W08 self-test + UART report,
// no RTC/SD, so the FRAM can be verified in isolation on a fresh board. Same self-test and one-line
// report as fram_demo's line 1 (persistence / data-line / 8191-address march), streamed at 500000 baud
// over the Mojo AVR bridge. generated_by: claude-opus-4-8 (D-61)
`default_nettype none

module fram_only #(
    parameter integer MARCH_N       = 8191,
    parameter [12:0]  MAGIC_ADDR    = 13'h1FFF,
    parameter [7:0]   MAGIC         = 8'hA5,
    parameter [12:0]  DATA_ADDR     = 13'd0,
    parameter integer CLKS_PER_BIT  = 100,
    parameter integer REPORT_GAP    = 50_000_000,
    parameter integer T_SETUP  = 2,
    parameter integer T_ACTIVE = 8,
    parameter integer T_HOLD   = 2,
    parameter integer T_PRE    = 4
)(
    input  wire        clk,
    input  wire        rst_n,
    output wire [12:0] fram_a,
    inout  wire [7:0]  fram_dq,
    output wire        fram_ce_n,
    output wire        fram_oe_n,
    output wire        fram_we_n,
    output wire        uart_tx
);
    reg [1:0] rs;
    always @(posedge clk) rs <= {rs[0], rst_n};
    wire rst_sync_n = rs[1];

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
    wire _unused_busy = &{1'b1, fr_busy};

    reg  [7:0] u_data;
    reg        u_wr;
    wire       u_busy;
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_uart (
        .clk(clk), .rst_n(rst_sync_n), .data(u_data), .wr(u_wr), .tx(uart_tx), .busy(u_busy));

    localparam integer NPATT = 12;
    function [7:0] patt(input [3:0] i);
        case (i)
            4'd0: patt=8'h00; 4'd1: patt=8'hFF; 4'd2: patt=8'h55;  4'd3: patt=8'hAA;
            4'd4: patt=8'h01; 4'd5: patt=8'h02; 4'd6: patt=8'h04;  4'd7: patt=8'h08;
            4'd8: patt=8'h10; 4'd9: patt=8'h20; 4'd10:patt=8'h40;  4'd11:patt=8'h80;
            default: patt=8'h00;
        endcase
    endfunction
    function [7:0] mexp(input [12:0] ad); mexp = ad[7:0] ^ {3'b000, ad[12:8]}; endfunction
    function [7:0] hx(input [3:0] n);
        hx = (n < 4'd10) ? (8'h30 + {4'd0,n}) : (8'h41 + {4'd0,(n-4'd10)});
    endfunction

    localparam [4:0]
        M_PRD_I=5'd0,  M_PRD_W=5'd1,
        M_DAT_WI=5'd2, M_DAT_WW=5'd3, M_DAT_RI=5'd4, M_DAT_RW=5'd5,
        M_MAW_I=5'd6,  M_MAW_W=5'd7, M_MAR_I=5'd8,  M_MAR_W=5'd9,
        M_PWR_I=5'd10, M_PWR_W=5'd11, M_BUILD=5'd12, M_SND_LD=5'd13, M_SND_WT=5'd14, M_GAP=5'd15;
    localparam [3:0]  DI_M1 = NPATT[3:0]   - 4'd1;
    localparam [12:0] MA_M1 = MARCH_N[12:0] - 13'd1;
    reg [4:0]  st;
    reg [3:0]  di;
    reg [12:0] ma;
    reg        data_ok, march_ok, persist_held, fail_set;
    reg [12:0] fail_addr;
    reg [7:0]  fail_exp, fail_got, r00, rFF;
    reg  [7:0] rpt [0:63];
    reg  [6:0] rpt_len, sidx;
    reg [25:0] gap;

    always @(posedge clk) begin
        if (!rst_sync_n) begin
            st<=M_PRD_I; fr_start<=1'b0; fr_we<=1'b0; fr_addr<=13'd0; fr_wdata<=8'd0;
            u_wr<=1'b0; u_data<=8'd0; di<=4'd0; ma<=13'd0;
            data_ok<=1'b1; march_ok<=1'b1; persist_held<=1'b0; fail_set<=1'b0;
            fail_addr<=13'd0; fail_exp<=8'd0; fail_got<=8'd0; r00<=8'd0; rFF<=8'd0;
            rpt_len<=7'd0; sidx<=7'd0; gap<=26'd0;
        end else begin
            fr_start<=1'b0; u_wr<=1'b0;
            case (st)
                M_PRD_I: begin fr_we<=1'b0; fr_addr<=MAGIC_ADDR; fr_start<=1'b1; st<=M_PRD_W; end
                M_PRD_W: if (fr_done) begin persist_held<=(fr_rdata==MAGIC); di<=4'd0; st<=M_DAT_WI; end
                M_DAT_WI: begin fr_we<=1'b1; fr_addr<=DATA_ADDR; fr_wdata<=patt(di); fr_start<=1'b1; st<=M_DAT_WW; end
                M_DAT_WW: if (fr_done) st<=M_DAT_RI;
                M_DAT_RI: begin fr_we<=1'b0; fr_addr<=DATA_ADDR; fr_start<=1'b1; st<=M_DAT_RW; end
                M_DAT_RW: if (fr_done) begin
                    if (di == 4'd0) r00 <= fr_rdata;
                    if (di == 4'd1) rFF <= fr_rdata;
                    if (fr_rdata != patt(di)) begin
                        data_ok<=1'b0;
                        if (!fail_set) begin fail_set<=1'b1; fail_addr<=DATA_ADDR; fail_exp<=patt(di); fail_got<=fr_rdata; end
                    end
                    if (di == DI_M1) begin ma<=13'd0; st<=M_MAW_I; end
                    else begin di<=di+4'd1; st<=M_DAT_WI; end
                end
                M_MAW_I: begin fr_we<=1'b1; fr_addr<=ma; fr_wdata<=mexp(ma); fr_start<=1'b1; st<=M_MAW_W; end
                M_MAW_W: if (fr_done) begin
                    if (ma == MA_M1) begin ma<=13'd0; st<=M_MAR_I; end
                    else begin ma<=ma+13'd1; st<=M_MAW_I; end
                end
                M_MAR_I: begin fr_we<=1'b0; fr_addr<=ma; fr_start<=1'b1; st<=M_MAR_W; end
                M_MAR_W: if (fr_done) begin
                    if (fr_rdata != mexp(ma)) begin
                        march_ok<=1'b0;
                        if (!fail_set) begin fail_set<=1'b1; fail_addr<=ma; fail_exp<=mexp(ma); fail_got<=fr_rdata; end
                    end
                    if (ma == MA_M1) st<=M_PWR_I;
                    else begin ma<=ma+13'd1; st<=M_MAR_I; end
                end
                M_PWR_I: begin fr_we<=1'b1; fr_addr<=MAGIC_ADDR; fr_wdata<=MAGIC; fr_start<=1'b1; st<=M_PWR_W; end
                M_PWR_W: if (fr_done) st<=M_BUILD;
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
                    rpt_len<=7'd51; sidx<=7'd0; st<=M_SND_LD;
                end
                M_SND_LD: if (!u_busy) begin u_data<=rpt[sidx]; u_wr<=1'b1; st<=M_SND_WT; end
                M_SND_WT: if (u_busy) begin
                    if (sidx == rpt_len-7'd1) begin gap<=REPORT_GAP[25:0]; st<=M_GAP; end
                    else begin sidx<=sidx+7'd1; st<=M_SND_LD; end
                end
                M_GAP: if (gap > 26'd1) gap<=gap-26'd1; else begin sidx<=7'd0; st<=M_SND_LD; end
                default: st<=M_PRD_I;
            endcase
        end
    end
endmodule
`default_nettype wire
