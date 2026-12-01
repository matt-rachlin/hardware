// fram_demo_fault_tb.v -- proves the demo REPORTS faults: the behavioural FM16W08 corrupts one cell
// (address 0x0055 reads back a flipped bit), and we confirm the report shows the march test FAIL with
// that exact failing address. Guards against a vacuous "always PASS". generated_by: claude-opus-4-8 (D-61)
`default_nettype none
`timescale 1ns/1ps

module fram_demo_fault_tb;
    localparam integer CPB=8, BIT_NS=CPB*20, MARCHN=512;
    localparam [12:0] BAD_ADDR = 13'h0055;

    reg clk=1'b0; always #10 clk=~clk;
    reg rst_n=1'b0;
    wire [12:0] a; wire [7:0] dq; wire ce_n, oe_n, we_n, tx;
    tri1 scl, sda, rtc_int;                        // no RTC/SD slaves here; the FRAM fault is what we check
    wire sd_cs, sd_clk, sd_mosi; wire sd_miso = 1'b1;

    fram_demo #(.MARCH_N(MARCHN), .CLKS_PER_BIT(CPB), .REPORT_GAP(50),
                .T_SETUP(1), .T_ACTIVE(2), .T_HOLD(1), .T_PRE(1),
                .RTC_QUARTER(2), .RTC_REFRESH(4), .SD_CLK_DIV(2), .SD_ACMD41(64)) dut (
        .clk(clk), .rst_n(rst_n),
        .fram_a(a), .fram_dq(dq), .fram_ce_n(ce_n), .fram_oe_n(oe_n), .fram_we_n(we_n),
        .uart_tx(tx), .scl(scl), .sda(sda), .rtc_int(rtc_int),
        .sd_cs(sd_cs), .sd_clk(sd_clk), .sd_mosi(sd_mosi), .sd_miso(sd_miso));

    reg [7:0] mem [0:8191];
    reg [7:0] dq_out; reg dq_drv;
    // corrupt reads at BAD_ADDR: flip bit 0
    always @(*) begin
        if (!ce_n && !oe_n && we_n) begin
            dq_drv=1'b1;
            dq_out = (a==BAD_ADDR) ? (mem[a]^8'h01) : mem[a];
        end else dq_drv=1'b0;
    end
    assign dq = dq_drv ? dq_out : 8'bz;
    always @(posedge we_n) if (!ce_n) mem[a] <= dq;
    integer j; initial begin for (j=0;j<8192;j=j+1) mem[j]=8'h00; end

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
        t=0; while (rxn<51 && t<4000000) begin @(posedge clk); t=t+1; end
        if (rxn<51) begin $display("FAIL: timeout, %0d bytes", rxn); $finish; end
        $write("report: "); for (i=0;i<51;i=i+1) $write("%c", rx[i]); $write("\n");
        if (rx[18]!=="F") begin $display("FAIL: march should be F, got %c", rx[18]); $finish; end
        if (rx[48]!=="F") begin $display("FAIL: result should be F, got %c", rx[48]); $finish; end
        // failing address must be 0x0055
        if (rx[21]!=="0"||rx[22]!=="0"||rx[23]!=="5"||rx[24]!=="5")
            begin $display("FAIL: bad fail-addr %c%c%c%c", rx[21],rx[22],rx[23],rx[24]); $finish; end
        $display("PASS: fram_demo reports the injected fault (M:F @0055) with correct diagnostics");
        $finish;
    end
    initial begin #20000000; $display("FAIL: global timeout"); $finish; end
endmodule
`default_nettype wire
