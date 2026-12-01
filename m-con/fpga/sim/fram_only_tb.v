// fram_only_tb.v -- verifies fram_only against a behavioural FM16W08 and decodes the one-line report.
// generated_by: claude-opus-4-8 (D-61)
`default_nettype none
`timescale 1ns/1ps

module fram_only_tb;
    localparam integer CPB=8, BIT_NS=CPB*20, MARCHN=512, RLEN=51;
    localparam [12:0] MAGIC_ADDR = 13'h1FFF;
    localparam [7:0]  MAGIC = 8'hA5;

    reg clk=1'b0; always #10 clk=~clk;
    reg rst_n=1'b0;
    wire [12:0] a; wire [7:0] dq; wire ce_n, oe_n, we_n, tx;

    fram_only #(.MARCH_N(MARCHN), .CLKS_PER_BIT(CPB), .REPORT_GAP(50),
                .T_SETUP(1), .T_ACTIVE(2), .T_HOLD(1), .T_PRE(1)) dut (
        .clk(clk), .rst_n(rst_n),
        .fram_a(a), .fram_dq(dq), .fram_ce_n(ce_n), .fram_oe_n(oe_n), .fram_we_n(we_n), .uart_tx(tx));

    reg [7:0] mem [0:8191];
    reg [7:0] dq_out; reg dq_drv;
    assign dq = dq_drv ? dq_out : 8'bz;
    always @(*) begin
        if (!ce_n && !oe_n && we_n) begin dq_drv=1'b1; dq_out=mem[a]; end
        else dq_drv=1'b0;
    end
    always @(posedge we_n) if (!ce_n) mem[a] <= dq;
    integer j; initial begin for (j=0;j<8192;j=j+1) mem[j]=8'hXX; mem[MAGIC_ADDR]=MAGIC; end

    reg [7:0] rx [0:63]; integer rxn=0; reg [7:0] b; integer i;
    initial begin : decode
        forever begin
            @(negedge tx); #(BIT_NS*3/2);
            for (i=0;i<8;i=i+1) begin b[i]=tx; #(BIT_NS); end
            if (rxn<64) begin rx[rxn]=b; rxn=rxn+1; end
        end
    end

    integer t;
    initial begin
        repeat (4) @(posedge clk); rst_n<=1'b1;
        t=0; while (rxn<RLEN && t<4000000) begin @(posedge clk); t=t+1; end
        if (rxn<RLEN) begin $display("FAIL: timeout, %0d bytes", rxn); $finish; end
        $write("report: "); for (i=0;i<49;i=i+1) $write("%c", rx[i]); $write("\n");
        if (rx[10]!=="H") begin $display("FAIL: persist %c", rx[10]); $finish; end
        if (rx[14]!=="P") begin $display("FAIL: data %c",    rx[14]); $finish; end
        if (rx[18]!=="P") begin $display("FAIL: march %c",   rx[18]); $finish; end
        if (rx[48]!=="P") begin $display("FAIL: result %c",  rx[48]); $finish; end
        $display("PASS: fram_only -- persist HELD, data + 512-march PASS, R:P over UART");
        $finish;
    end
    initial begin #20000000; $display("FAIL: global timeout"); $finish; end
endmodule
`default_nettype wire
