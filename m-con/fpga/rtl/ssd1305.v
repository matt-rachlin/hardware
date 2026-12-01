// ssd1305.v -- SSD1305 128x32 OLED driver, 8-bit 8080 parallel, for m-con's Mojo nexus node.
//
// The display is a Newhaven NHD-2.23-12832UCY3 (SSD1305 controller). Command bytes, the init
// sequence, and the 8080 write protocol are taken from its datasheet and Newhaven's own parallel
// example ("2.23 OLED 6800&8080"): a write is CS low, D/C set (0=command, 1=data), the byte on
// DB[7:0], /WR low then high -- the byte is latched on the RISING edge of /WR -- then CS high.
// /RD is tied high on the board (write-only), and BS2=BS1=1 selects 8-bit 8080. All I/O is 3.3V,
// wired straight to the SSD1305 (the Mojo's I/O is 3.3V; only the link to the 5V net node needs
// shifting, per the wiring notes).
//
// The 8080 byte-write engine is oled_wr8080.v; this file sequences reset, the init ROM, and a
// continuous page-addressed refresh of a 512-byte framebuffer (128x32 = 4 pages x 128 columns),
// read from an external synchronous memory (one-cycle latency).
//
// generated_by: claude-fable-5-1 (D-61)
`default_nettype none

module ssd1305 #(
    parameter integer WR_LOW   = 4,
    parameter integer WR_HIGH  = 4,
    parameter integer CS_SU    = 2,
    parameter integer RES_LOW  = 16,     // reset low cycles  (real board wants >=100us; sim overrides)
    parameter integer RES_WAIT = 16,     // settle after reset released
    parameter [7:0]   COL_START = 8'h00  // first visible column (some 128px panels offset by 4)
)(
    input  wire        clk,
    input  wire        rst_n,
    // framebuffer read port: byte at (page*128 + column), synchronous one-cycle read
    output reg  [8:0]  fb_addr,
    input  wire [7:0]  fb_data,
    // SSD1305 8080 bus (write-only; /RD tied high on the board)
    output wire [7:0]  oled_db,
    output wire        oled_wr_n,
    output wire        oled_cs_n,
    output wire        oled_dc,
    output reg         oled_res_n,
    output reg         frame_tick     // one-cycle pulse at the end of each refreshed frame
);
    // ---- init ROM: exact command bytes (all D/C=0), from the NHD parallel example ----
    localparam [7:0] INIT_LEN  = 8'd33;
    localparam [7:0] INIT_LAST = INIT_LEN - 8'd1;
    function [7:0] init_byte(input [7:0] i);
        case (i)
            8'd0:  init_byte = 8'hAE;                                   // display off
            8'd1:  init_byte = 8'hD5; 8'd2:  init_byte = 8'h10;         // clock divide / freq
            8'd3:  init_byte = 8'hA8; 8'd4:  init_byte = 8'h1F;         // multiplex 1/32
            8'd5:  init_byte = 8'hD3; 8'd6:  init_byte = 8'h00;         // display offset 0
            8'd7:  init_byte = 8'h40;                                   // start line 0
            8'd8:  init_byte = 8'hAD; 8'd9:  init_byte = 8'h8E;         // master config: external Vcc
            8'd10: init_byte = 8'hD8; 8'd11: init_byte = 8'h05;         // area color: monochrome, low power
            8'd12: init_byte = 8'h20; 8'd13: init_byte = 8'h02;         // page addressing mode
            8'd14: init_byte = 8'hA1;                                   // segment remap
            8'd15: init_byte = 8'hC8;                                   // COM scan direction remapped
            8'd16: init_byte = 8'hDA; 8'd17: init_byte = 8'h12;         // COM pins: alternative
            8'd18: init_byte = 8'h91; 8'd19: init_byte = 8'h3F;         // LUT: all banks 64-clock pulse
            8'd20: init_byte = 8'h3F; 8'd21: init_byte = 8'h3F; 8'd22: init_byte = 8'h3F;
            8'd23: init_byte = 8'h81; 8'd24: init_byte = 8'hBF;         // contrast
            8'd25: init_byte = 8'h82; 8'd26: init_byte = 8'hBF;         // area brightness
            8'd27: init_byte = 8'hD9; 8'd28: init_byte = 8'hD2;         // pre-charge 13 / discharge 2
            8'd29: init_byte = 8'hDB; 8'd30: init_byte = 8'h08;         // VCOMH deselect
            8'd31: init_byte = 8'hA4;                                   // entire display off (follow RAM)
            8'd32: init_byte = 8'hA6;                                   // normal (non-inverse)
            default: init_byte = 8'hE3;                                 // NOP
        endcase
    endfunction

    // page-setup commands, per page (page addressing mode): set page, then column start lo/hi
    function [7:0] page_cmd(input [1:0] which, input [1:0] pg);
        case (which)
            2'd0:    page_cmd = 8'hB0 | {6'd0, pg};               // set page start B0..B3
            2'd1:    page_cmd = 8'h00 | {4'd0, COL_START[3:0]};   // lower column nibble
            default: page_cmd = 8'h10 | {4'd0, COL_START[7:4]};   // higher column nibble
        endcase
    endfunction

    // ---- 8080 write engine (oled_wr8080.v) ----
    reg        w_start, w_dc;
    reg  [7:0] w_data;
    wire       w_busy, w_done;
    oled_wr8080 #(.WR_LOW(WR_LOW), .WR_HIGH(WR_HIGH), .CS_SU(CS_SU)) u_wr (
        .clk(clk), .rst_n(rst_n), .start(w_start), .dc(w_dc), .data(w_data),
        .busy(w_busy), .done(w_done),
        .oled_db(oled_db), .oled_wr_n(oled_wr_n), .oled_cs_n(oled_cs_n), .oled_dc(oled_dc));

    // ---- sequencer ----
    localparam [3:0] S_RES_LOW=4'd0, S_RES_WAIT=4'd1, S_INIT=4'd2, S_PAGE_CMD=4'd3,
                     S_DATA_ADDR=4'd4, S_DATA_WAIT=4'd5, S_DATA_WR=4'd6,
                     S_FRAME_END=4'd7, S_DISPON=4'd8;
    reg [3:0]  st;
    reg [15:0] cnt;
    reg [7:0]  iptr;      // init index
    reg [1:0]  page;      // 0..3
    reg [7:0]  col;       // 0..127
    reg [1:0]  pcmd;      // page-setup command 0..2
    reg        first;     // first frame -> issue display-on afterwards
    reg        pend;      // a write has been started, waiting for w_done

    always @(posedge clk) begin      // synchronous reset (Xilinx-recommended for Spartan-6)
        if (!rst_n) begin
            st <= S_RES_LOW; cnt <= RES_LOW[15:0]; oled_res_n <= 1'b0;
            w_start <= 1'b0; w_dc <= 1'b0; w_data <= 8'h00;
            iptr <= 8'd0; page <= 2'd0; col <= 8'd0; pcmd <= 2'd0;
            first <= 1'b1; pend <= 1'b0; fb_addr <= 9'd0; frame_tick <= 1'b0;
        end else begin
            w_start <= 1'b0; frame_tick <= 1'b0;
            case (st)
                S_RES_LOW:  begin oled_res_n <= 1'b0;
                    if (cnt > 16'd1) cnt <= cnt - 16'd1;
                    else begin oled_res_n <= 1'b1; cnt <= RES_WAIT[15:0]; st <= S_RES_WAIT; end
                end
                S_RES_WAIT: if (cnt > 16'd1) cnt <= cnt - 16'd1;
                            else begin st <= S_INIT; iptr <= 8'd0; pend <= 1'b0; end
                S_INIT: begin
                    if (!pend && !w_busy) begin
                        w_dc <= 1'b0; w_data <= init_byte(iptr); w_start <= 1'b1; pend <= 1'b1;
                    end else if (pend && w_done) begin
                        pend <= 1'b0;
                        if (iptr == INIT_LAST) begin st <= S_PAGE_CMD; page <= 2'd0; pcmd <= 2'd0; end
                        else iptr <= iptr + 8'd1;
                    end
                end
                S_PAGE_CMD: begin
                    if (!pend && !w_busy) begin
                        w_dc <= 1'b0; w_data <= page_cmd(pcmd, page); w_start <= 1'b1; pend <= 1'b1;
                    end else if (pend && w_done) begin
                        pend <= 1'b0;
                        if (pcmd == 2'd2) begin st <= S_DATA_ADDR; col <= 8'd0; end
                        else pcmd <= pcmd + 2'd1;
                    end
                end
                S_DATA_ADDR: begin fb_addr <= {page, col[6:0]}; st <= S_DATA_WAIT; end
                S_DATA_WAIT: st <= S_DATA_WR;   // one cycle for the synchronous framebuffer read
                S_DATA_WR: begin
                    if (!pend && !w_busy) begin
                        w_dc <= 1'b1; w_data <= fb_data; w_start <= 1'b1; pend <= 1'b1;
                    end else if (pend && w_done) begin
                        pend <= 1'b0;
                        if (col == 8'd127) begin
                            if (page == 2'd3) st <= S_FRAME_END;
                            else begin page <= page + 2'd1; pcmd <= 2'd0; st <= S_PAGE_CMD; end
                        end else begin
                            col <= col + 8'd1; st <= S_DATA_ADDR;
                        end
                    end
                end
                S_FRAME_END: begin
                    if (first) st <= S_DISPON;
                    else begin frame_tick <= 1'b1; page <= 2'd0; pcmd <= 2'd0; st <= S_PAGE_CMD; end
                end
                S_DISPON: begin
                    if (!pend && !w_busy) begin
                        w_dc <= 1'b0; w_data <= 8'hAF; w_start <= 1'b1; pend <= 1'b1;  // display on
                    end else if (pend && w_done) begin
                        pend <= 1'b0; first <= 1'b0; frame_tick <= 1'b1;
                        page <= 2'd0; pcmd <= 2'd0; st <= S_PAGE_CMD;
                    end
                end
                default: st <= S_RES_LOW;
            endcase
        end
    end
endmodule
`default_nettype wire
