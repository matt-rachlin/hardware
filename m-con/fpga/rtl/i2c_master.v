// i2c_master.v -- a small I2C master (single-master, 7-bit, no clock stretching), for m-con's Mojo
// nexus node. It executes one primitive per `go` pulse: a START, a STOP, a byte WRITE (8 bits then
// read the slave ACK), or a byte READ (8 bits then drive ACK/NACK). A higher-level FSM (ds3231.v)
// sequences these into register reads and writes. SDA/SCL are open-drain: the module drives the
// `*_oe` outputs (1 = pull the line low), the top ties them to IOBUFs, and `sda_i` reads the line.
//
// generated_by: claude-fable-5-1 (D-61)
`default_nettype none

module i2c_master #(
    parameter integer QUARTER = 125   // clk cycles per quarter of an I2C bit (50 MHz / 100 kHz / 4)
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire [1:0] op,             // OP_START / OP_STOP / OP_WRITE / OP_READ
    input  wire       go,             // pulse to run `op` (ignored while busy)
    input  wire [7:0] wr_byte,        // WRITE: byte to send
    input  wire       rd_nack,        // READ: 1 -> send NACK (last byte), 0 -> ACK
    output reg        busy,
    output reg        done,           // one-cycle pulse when the primitive completes
    output reg  [7:0] rd_byte,        // READ: byte received
    output reg        ack_n,          // WRITE: slave ACK (0 = acked)
    output reg        scl_oe,         // 1 -> pull SCL low (else released high)
    output reg        sda_oe,         // 1 -> pull SDA low (else released high)
    input  wire       sda_i           // sampled SDA line
);
    localparam [1:0] OP_START=2'd0, OP_STOP=2'd1, OP_WRITE=2'd2, OP_READ=2'd3;

    // quarter-bit timebase
    reg [15:0] qcnt;
    wire qtick = (qcnt == QUARTER[15:0]-16'd1);
    always @(posedge clk)
        if (!rst_n || !busy) qcnt <= 16'd0;
        else                 qcnt <= qtick ? 16'd0 : qcnt + 16'd1;

    localparam [2:0] S_IDLE=3'd0, S_RUN=3'd1, S_DONE=3'd2;
    reg [2:0] st;
    reg [2:0] ph;        // phase within the primitive (0..)
    reg [3:0] bitc;      // bit counter (8 data + 1 ack)
    reg [7:0] shft;

    always @(posedge clk) begin
        if (!rst_n) begin
            st <= S_IDLE; busy <= 1'b0; done <= 1'b0;
            scl_oe <= 1'b0; sda_oe <= 1'b0;      // bus released
            rd_byte <= 8'h00; ack_n <= 1'b1; ph <= 3'd0; bitc <= 4'd0; shft <= 8'h00;
        end else begin
            done <= 1'b0;
            case (st)
                S_IDLE: begin
                    if (go) begin busy <= 1'b1; ph <= 3'd0; bitc <= 4'd0; shft <= wr_byte; st <= S_RUN; end
                end
                S_RUN: if (qtick) begin
                    case (op)
                    // ---- START: SDA 1->0 while SCL high, then SCL low ----
                    OP_START: case (ph)
                        3'd0: begin sda_oe <= 1'b0; scl_oe <= 1'b0; ph <= 3'd1; end   // release both (high)
                        3'd1: begin sda_oe <= 1'b1;                 ph <= 3'd2; end   // SDA low (start)
                        3'd2: begin scl_oe <= 1'b1;                 ph <= 3'd3; end   // SCL low
                        default: st <= S_DONE;
                    endcase
                    // ---- STOP: SDA low, SCL high, then SDA high ----
                    OP_STOP: case (ph)
                        3'd0: begin sda_oe <= 1'b1; scl_oe <= 1'b1; ph <= 3'd1; end   // SDA low, SCL low
                        3'd1: begin scl_oe <= 1'b0;                 ph <= 3'd2; end   // SCL high
                        3'd2: begin sda_oe <= 1'b0;                 ph <= 3'd3; end   // SDA high (stop)
                        default: st <= S_DONE;
                    endcase
                    // ---- WRITE: 8 bits MSB-first, then read ACK ----
                    OP_WRITE: case (ph)
                        3'd0: begin scl_oe <= 1'b1; sda_oe <= (bitc < 4'd8) ? ~shft[7] : 1'b0; ph <= 3'd1; end // SCL low, set SDA (release for ACK)
                        3'd1: begin scl_oe <= 1'b0; ph <= 3'd2; end                                            // SCL high
                        3'd2: begin if (bitc == 4'd8) ack_n <= sda_i; ph <= 3'd3; end                          // sample ACK on the 9th bit
                        default: begin
                            scl_oe <= 1'b1;                                                                    // SCL low
                            if (bitc == 4'd8) st <= S_DONE;
                            else begin shft <= {shft[6:0], 1'b0}; bitc <= bitc + 4'd1; ph <= 3'd0; end
                        end
                    endcase
                    // ---- READ: 8 bits MSB-first, then drive ACK/NACK ----
                    OP_READ: case (ph)
                        3'd0: begin scl_oe <= 1'b1; sda_oe <= (bitc < 4'd8) ? 1'b0 : !rd_nack; ph <= 3'd1; end // SCL low, release SDA for data, drive ACK (low) / release for NACK
                        3'd1: begin scl_oe <= 1'b0; ph <= 3'd2; end                                            // SCL high
                        3'd2: begin if (bitc < 4'd8) rd_byte <= {rd_byte[6:0], sda_i}; ph <= 3'd3; end          // sample data bit
                        default: begin
                            scl_oe <= 1'b1;                                                                    // SCL low
                            if (bitc == 4'd8) begin sda_oe <= 1'b0; st <= S_DONE; end                          // release after ACK
                            else begin bitc <= bitc + 4'd1; ph <= 3'd0; end
                        end
                    endcase
                    endcase
                end
                S_DONE: begin busy <= 1'b0; done <= 1'b1; st <= S_IDLE; end
                default: st <= S_IDLE;
            endcase
        end
    end
endmodule
`default_nettype wire
