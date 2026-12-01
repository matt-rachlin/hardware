// ds3231_rw.v -- DS3231 RTC reader with one-shot "set time + clear OSF" on power-on. The read path is
// identical to ds3231.v (burst read 0x00..0x12, BCD decode, OSF, temperature). Added: when the first
// reading shows the oscillator-stop flag set -- the clock was never set, or lost its backup cell --
// the module does ONE burst write of registers 0x00..0x0F that seeds the time (parameters, BCD) and
// writes 0x0E=0x00 (EOSC=0, oscillator on) / 0x0F=0x00 (OSF cleared). It writes at most once per
// power-on (did_set), so a good coin cell keeps time and the write never recurs; a dead cell makes OSF
// return after every power loss, so the seed reappears each boot, which also diagnoses the battery.
// Drop-in for ds3231 (same ports); the seed params default to a sane build-era value but the top
// normally overrides them with the build time.
// v2: a host may also set the time on demand. Pulse `set_req` with binary `set_*` fields (UTC; day-of-week is
// derived as 1) and the same burst write runs at the next read cycle with those fields, as many times as asked.
// generated_by: claude-opus-4-8 (D-61); v2 set path generated_by: claude-fable-5-1
`default_nettype none

module ds3231_rw #(
    parameter integer QUARTER = 125,
    parameter integer REFRESH = 2000000,
    parameter [7:0] SEED_SEC   = 8'h00,   // all seed fields are BCD
    parameter [7:0] SEED_MIN   = 8'h00,
    parameter [7:0] SEED_HOUR  = 8'h12,   // 24-hour (bit6 = 0)
    parameter [7:0] SEED_DOW   = 8'h02,
    parameter [7:0] SEED_DATE  = 8'h06,
    parameter [7:0] SEED_MONTH = 8'h10,
    parameter [7:0] SEED_YEAR  = 8'h26
)(
    input  wire        clk,
    input  wire        rst_n,
    output wire        scl_oe,
    output wire        sda_oe,
    input  wire        sda_i,
    output reg  [7:0]  sec,
    output reg  [7:0]  min,
    output reg  [7:0]  hour,
    output reg  [7:0]  date,
    output reg  [7:0]  month,
    output reg  [7:0]  year,
    output reg         osf,
    output reg signed [9:0] temp_q,
    output reg         tick,
    output reg         i2c_err,
    // v2: host-requested set (binary fields, latched on set_req)
    input  wire        set_req,
    input  wire [7:0]  set_sec, set_min, set_hour, set_date, set_month, set_year
);
    localparam [6:0] ADDR = 7'h68;

    function [7:0] bcd2bin(input [7:0] b);
        bcd2bin = ({4'd0, b[7:4]} * 8'd10) + {4'd0, b[3:0]};
    endfunction
    function [7:0] bin2bcd(input [7:0] v);      // 0..99
        bin2bcd = ((v / 8'd10) << 4) | (v % 8'd10);
    endfunction
    reg        host_pend;                        // a set_req arrived, burst not yet run
    reg        host_src;                         // the running burst carries host fields, not the seed params
    reg  [7:0] h_sec, h_min, h_hour, h_date, h_month, h_year;
    function [7:0] hostb(input [3:0] i);
        case (i)
            4'd0: hostb = bin2bcd(h_sec);  4'd1: hostb = bin2bcd(h_min);   4'd2: hostb = bin2bcd(h_hour);
            4'd3: hostb = 8'h01;           4'd4: hostb = bin2bcd(h_date);  4'd5: hostb = bin2bcd(h_month);
            4'd6: hostb = bin2bcd(h_year);
            default: hostb = 8'h00;
        endcase
    endfunction
    // seed byte for register index 0x00..0x0F (0x07..0x0D alarms, 0x0E ctrl, 0x0F status all 0)
    function [7:0] seedb(input [3:0] i);
        case (i)
            4'd0: seedb = SEED_SEC;  4'd1: seedb = SEED_MIN;   4'd2: seedb = SEED_HOUR;
            4'd3: seedb = SEED_DOW;  4'd4: seedb = SEED_DATE;  4'd5: seedb = SEED_MONTH;
            4'd6: seedb = SEED_YEAR;
            default: seedb = 8'h00;
        endcase
    endfunction

    reg  [1:0] i_op; reg i_go, i_nack; reg [7:0] i_wr;
    wire       i_busy, i_done, i_ackn; wire [7:0] i_rd;
    localparam [1:0] OP_START=2'd0, OP_STOP=2'd1, OP_WRITE=2'd2, OP_READ=2'd3;
    i2c_master #(.QUARTER(QUARTER)) u_i2c (
        .clk(clk), .rst_n(rst_n), .op(i_op), .go(i_go), .wr_byte(i_wr), .rd_nack(i_nack),
        .busy(i_busy), .done(i_done), .rd_byte(i_rd), .ack_n(i_ackn),
        .scl_oe(scl_oe), .sda_oe(sda_oe), .sda_i(sda_i));

    reg [7:0]  regs [0:18];
    reg [4:0]  ridx;
    reg [3:0]  widx;
    reg [31:0] wait_cnt;
    reg        did_set;

    localparam [4:0] S_START=5'd1, S_ADDRW=5'd2, S_REG=5'd3, S_RSTART=5'd4, S_ADDRR=5'd5,
                     S_READ=5'd6, S_STOP=5'd7, S_LATCH=5'd8, S_WAIT=5'd9,
                     S_WSTART=5'd10, S_WADDR=5'd11, S_WPTR=5'd12, S_WDATA=5'd13, S_WSTOP=5'd14;
    reg [4:0] st;
    reg       pend;

    task issue(input [1:0] o, input [7:0] d, input n);
        begin i_op <= o; i_wr <= d; i_nack <= n; i_go <= 1'b1; pend <= 1'b1; end
    endtask

    always @(posedge clk) begin
        if (!rst_n) begin
            st <= S_START; pend <= 1'b0; i_go <= 1'b0; ridx <= 5'd0; widx <= 4'd0; tick <= 1'b0;
            i2c_err <= 1'b0; i_op <= OP_START; i_wr <= 8'h00; i_nack <= 1'b0; wait_cnt <= 32'd0;
            did_set <= 1'b0; host_pend <= 1'b0; host_src <= 1'b0;
            h_sec<=8'd0; h_min<=8'd0; h_hour<=8'd0; h_date<=8'd1; h_month<=8'd1; h_year<=8'd0;
            sec<=8'd0; min<=8'd0; hour<=8'd0; date<=8'd0; month<=8'd0; year<=8'd0; osf<=1'b0; temp_q<=10'sd0;
        end else begin
            i_go <= 1'b0; tick <= 1'b0;
            if (set_req) begin
                host_pend <= 1'b1;
                h_sec<=set_sec; h_min<=set_min; h_hour<=set_hour; h_date<=set_date; h_month<=set_month; h_year<=set_year;
            end
            case (st)
                S_START:  if (!pend && !i_busy) issue(OP_START, 8'h00, 1'b0);
                          else if (pend && i_done) begin pend<=1'b0; st<=S_ADDRW; end
                S_ADDRW:  if (!pend && !i_busy) issue(OP_WRITE, {ADDR,1'b0}, 1'b0);
                          else if (pend && i_done) begin pend<=1'b0; if (i_ackn) i2c_err<=1'b1; st<=S_REG; end
                S_REG:    if (!pend && !i_busy) issue(OP_WRITE, 8'h00, 1'b0);
                          else if (pend && i_done) begin pend<=1'b0; if (i_ackn) i2c_err<=1'b1; st<=S_RSTART; end
                S_RSTART: if (!pend && !i_busy) issue(OP_START, 8'h00, 1'b0);
                          else if (pend && i_done) begin pend<=1'b0; st<=S_ADDRR; end
                S_ADDRR:  if (!pend && !i_busy) issue(OP_WRITE, {ADDR,1'b1}, 1'b0);
                          else if (pend && i_done) begin pend<=1'b0; if (i_ackn) i2c_err<=1'b1; ridx<=5'd0; st<=S_READ; end
                S_READ:   if (!pend && !i_busy) issue(OP_READ, 8'h00, (ridx==5'd18));
                          else if (pend && i_done) begin
                              pend<=1'b0; regs[ridx] <= i_rd;
                              if (ridx==5'd18) st<=S_STOP; else ridx<=ridx+5'd1;
                          end
                S_STOP:   if (!pend && !i_busy) issue(OP_STOP, 8'h00, 1'b0);
                          else if (pend && i_done) begin pend<=1'b0; st<=S_LATCH; end
                S_LATCH: begin
                    sec    <= bcd2bin(regs[0]  & 8'h7F);
                    min    <= bcd2bin(regs[1]  & 8'h7F);
                    hour   <= bcd2bin(regs[2]  & 8'h3F);
                    date   <= bcd2bin(regs[4]  & 8'h3F);
                    month  <= bcd2bin(regs[5]  & 8'h1F);
                    year   <= bcd2bin(regs[6]);
                    osf    <= regs[15][7];
                    temp_q <= $signed({regs[17], regs[18][7:6]});
                    tick   <= 1'b1;
                    if (host_pend) begin host_pend<=1'b0; host_src<=1'b1; widx<=4'd0; st<=S_WSTART; end   // host asked: set now
                    else if (regs[15][7] && !did_set) begin host_src<=1'b0; widx<=4'd0; st<=S_WSTART; end  // OSF set: seed once
                    else begin wait_cnt <= 32'd0; st <= S_WAIT; end
                end
                S_WAIT:   if (wait_cnt >= REFRESH-1) st <= S_START;
                          else wait_cnt <= wait_cnt + 32'd1;
                // ---- one-shot burst write 0x00..0x0F: seed time, EOSC=0, clear OSF ----
                S_WSTART: if (!pend && !i_busy) issue(OP_START, 8'h00, 1'b0);
                          else if (pend && i_done) begin pend<=1'b0; st<=S_WADDR; end
                S_WADDR:  if (!pend && !i_busy) issue(OP_WRITE, {ADDR,1'b0}, 1'b0);
                          else if (pend && i_done) begin pend<=1'b0; if (i_ackn) i2c_err<=1'b1; st<=S_WPTR; end
                S_WPTR:   if (!pend && !i_busy) issue(OP_WRITE, 8'h00, 1'b0);
                          else if (pend && i_done) begin pend<=1'b0; if (i_ackn) i2c_err<=1'b1; widx<=4'd0; st<=S_WDATA; end
                S_WDATA:  if (!pend && !i_busy) issue(OP_WRITE, host_src ? hostb(widx) : seedb(widx), 1'b0);
                          else if (pend && i_done) begin
                              pend<=1'b0; if (i_ackn) i2c_err<=1'b1;
                              if (widx==4'd15) st<=S_WSTOP; else widx<=widx+4'd1;
                          end
                S_WSTOP:  if (!pend && !i_busy) issue(OP_STOP, 8'h00, 1'b0);
                          else if (pend && i_done) begin pend<=1'b0; did_set<=1'b1; wait_cnt<=32'd0; st<=S_WAIT; end
                default:  st <= S_START;
            endcase
        end
    end
endmodule
`default_nettype wire
