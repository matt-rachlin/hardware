// ds3231_tb.v -- verifies the DS3231 reader: a behavioral I2C slave at 0x68 with a known register
// file answers the master's burst read, and the testbench checks the decoded time, OSF and
// temperature. Open-drain bus modelled with pull-ups and wired-AND drivers. Icarus Verilog.
// generated_by: claude-fable-5-1 (D-61)
`default_nettype none
`timescale 1ns/1ps

module ds3231_tb;
    reg clk = 1'b0, rst_n = 1'b0;
    always #10 clk = ~clk;

    // ---- open-drain bus ----
    tri1 scl, sda;                 // pulled high
    wire m_scl_oe, m_sda_oe;       // from the DUT
    reg  s_drv = 1'b0;             // slave pulls SDA low
    assign scl = m_scl_oe ? 1'b0 : 1'bz;
    assign sda = m_sda_oe ? 1'b0 : 1'bz;
    assign sda = s_drv    ? 1'b0 : 1'bz;

    // ---- DUT ----
    wire [7:0] sec, min, hour, date, month, year;
    wire       osf, tick, i2c_err;
    wire signed [9:0] temp_q;
    ds3231 #(.QUARTER(2), .REFRESH(4)) dut (
        .clk(clk), .rst_n(rst_n),
        .scl_oe(m_scl_oe), .sda_oe(m_sda_oe), .sda_i(sda),
        .sec(sec), .min(min), .hour(hour), .date(date), .month(month), .year(year),
        .osf(osf), .temp_q(temp_q), .tick(tick), .i2c_err(i2c_err));

    // ---- behavioral DS3231 slave at 0x68 ----
    reg [7:0] mem [0:18];
    integer i;
    initial begin
        for (i=0;i<19;i=i+1) mem[i]=8'h00;
        mem[0]=8'h45; mem[1]=8'h30; mem[2]=8'h12;   // 12:30:45 (BCD)
        mem[4]=8'h27; mem[5]=8'h09; mem[6]=8'h26;   // date 27, month 09, year 26
        mem[15]=8'h00;                              // status: OSF clear
        mem[17]=8'h15; mem[18]=8'h40;               // temp 21 C + 0.25 -> temp_q = 85
    end

    localparam SL_IDLE=2'd0, SL_ADDR=2'd1, SL_REGW=2'd2, SL_READ=2'd3;
    reg [1:0] mode = SL_IDLE;
    reg [3:0] nbit = 0;
    reg [7:0] rxsh = 0, txsh = 0;
    reg [4:0] ptr = 0;

    // START / STOP: SDA edges while SCL is high
    always @(negedge sda) if (scl === 1'b1) begin mode<=SL_ADDR; nbit<=0; s_drv<=0; end
    always @(posedge sda) if (scl === 1'b1) begin mode<=SL_IDLE; s_drv<=0; end

    // set up SDA on SCL low
    always @(negedge scl) begin
        case (mode)
            SL_ADDR, SL_REGW: s_drv <= (nbit==8) ? ((mode==SL_ADDR) ? (rxsh[7:1]==7'h68) : 1'b1) : 1'b0;
            SL_READ:          s_drv <= (nbit<8) ? ~txsh[7] : 1'b0;
            default:          s_drv <= 1'b0;
        endcase
    end

    // sample / advance on SCL high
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
                             if (rxsh[0]) begin mode<=SL_READ; txsh<=mem[ptr]; end else mode<=SL_REGW;
                         end else mode<=SL_IDLE;
                SL_REGW: begin ptr <= rxsh[4:0]; mode<=SL_IDLE; end   // await repeated start
                SL_READ: if (sda===1'b1) mode<=SL_IDLE;               // master NACK
                         else begin ptr<=ptr+5'd1; txsh<=mem[ptr+5'd1]; end
                default: ;
            endcase
        end else nbit <= nbit + 4'd1;
    end

    // ---- check ----
    task chk(input [15:0] got, input [15:0] exp, input [127:0] name);
        if (got !== exp) begin $display("FAIL %0s: got %0d, expected %0d", name, got, exp); $finish; end
    endtask

    initial begin
        repeat (4) @(posedge clk); rst_n <= 1'b1;
        @(posedge tick);            // first complete reading
        #1;
        if (i2c_err) begin $display("FAIL: i2c_err set (a byte was not acked)"); $finish; end
        chk(sec, 45, "sec"); chk(min, 30, "min"); chk(hour, 12, "hour");
        chk(date, 27, "date"); chk(month, 9, "month"); chk(year, 26, "year");
        chk({15'd0, osf}, 0, "osf");
        chk(temp_q, 85, "temp_q");   // 21.25 C in 0.25 C units
        $display("PASS: DS3231 read 12:30:45 2026-09-27, OSF=0, temp_q=85 (21.25 C) over I2C");
        $finish;
    end
    initial begin #2000000; $display("FAIL: timeout (tick=%b)", tick); $finish; end
endmodule
`default_nettype wire
