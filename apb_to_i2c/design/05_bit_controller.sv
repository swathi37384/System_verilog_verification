
module i2c_master_bit_ctrl (
    input clk,
    input nReset,
    input ena,
    input [15:0] clk_cnt,

    input [3:0] cmd,

    output reg cmd_ack,
    output reg busy,
    output reg al,

    input din,
    output reg dout, 

    input scl_i,  //actual scl bus value
    output scl_o, 
    output reg scl_oen,  // control scl drive/release

    input sda_i,
    output sda_o,
    output reg sda_oen
);

    parameter I2C_CMD_START = 4'b0001;
    parameter I2C_CMD_STOP  = 4'b0010;
    parameter I2C_CMD_READ  = 4'b0100;
    parameter I2C_CMD_WRITE = 4'b0101;

    parameter IDLE    = 5'd0,

              START_A = 5'd1,
              START_B = 5'd2,
              START_C = 5'd3,
              START_D = 5'd4,
              START_E = 5'd5,

              STOP_A  = 5'd6,
              STOP_B  = 5'd7,
              STOP_C  = 5'd8,
              STOP_D  = 5'd9,

              READ_A  = 5'd10,
              READ_B  = 5'd11,
              READ_C  = 5'd12,
              READ_D  = 5'd13,

              WRITE_A = 5'd14,
              WRITE_B = 5'd15,
              WRITE_C = 5'd16,
              WRITE_D = 5'd17;

    reg [4:0] state;

    reg [15:0] count;
    reg clk_en;

    reg sda_chk;
    reg scl_sync1, scl_sync2;
    reg sda_sync1, sda_sync2;

    reg sda_d;
    reg scl_d;

    reg slave_wait;
    reg cmd_seen;

    wire scl_sync;
    wire sda_sync;

    assign scl_sync = scl_sync2;
    assign sda_sync = sda_sync2;

    // Open-drain outputs
    assign scl_o = 1'b0;
    assign sda_o = 1'b0;

    // Synchronize SCL and SDA
    always @(posedge clk or negedge nReset) begin
        if (!nReset) begin
            scl_sync1 <= 1'b1;
            scl_sync2 <= 1'b1;
            sda_sync1 <= 1'b1;
            sda_sync2 <= 1'b1;
        end
        else begin
            scl_sync1 <= scl_i;
            scl_sync2 <= scl_sync1;
            sda_sync1 <= sda_i;
            sda_sync2 <= sda_sync1;
        end
    end
  
  /*
 Why do we need two registers?

SCL and SDA are external signals. They are not necessarily synchronized with the internal system clock.

If we directly sample them, metastability may occur.

So we use two flip-flops.
*/

    // Clock divider
    always @(posedge clk or negedge nReset) begin
        if (!nReset) begin
            count  <= 16'd0;
            clk_en <= 1'b1;
        end
        else if (!ena) begin
            count  <= clk_cnt;
            clk_en <= 1'b1;
        end
        else if (count == 0) begin
            count  <= clk_cnt;
            clk_en <= 1'b1;
        end
        else begin
            count  <= count - 1'b1;
            clk_en <= 1'b0;
        end
    end

    // Clock stretching detection
    always @(posedge clk or negedge nReset) begin
        if (!nReset)
            slave_wait <= 1'b0;
        else
            slave_wait <= (scl_oen && !scl_sync);
    end

    // Command acceptance flag
    always @(posedge clk or negedge nReset) begin
        if (!nReset)
            cmd_seen <= 1'b0;
        else if (cmd == 4'b0000)
            cmd_seen <= 1'b0;
        else if ((state == IDLE) && clk_en &&
                 !slave_wait && ena && !cmd_seen)
            cmd_seen <= 1'b1;
    end

    // Bus busy detection
    always @(posedge clk or negedge nReset) begin
        if (!nReset) begin
            sda_d <= 1'b1;
            busy  <= 1'b0;
        end
        else begin
            sda_d <= sda_sync;

            if (scl_sync && sda_d && !sda_sync)
                busy <= 1'b1;
            else if (scl_sync && !sda_d && sda_sync)
                busy <= 1'b0;
        end
    end

    // Read data
    always @(posedge clk or negedge nReset) begin
        if (!nReset) begin
            scl_d <= 1'b1;
            dout  <= 1'b1;
        end
        else begin
            scl_d <= scl_sync;

            if (scl_sync && !scl_d)
                dout <= sda_sync;
        end
    end

    // Arbitration lost detection
    always @(posedge clk or negedge nReset) begin
        if (!nReset)
            al <= 1'b0;
        else if (sda_chk && sda_oen && !sda_sync)
            al <= 1'b1;
        else if (state == IDLE)
            al <= 1'b0;
    end

    // Main bit-controller FSM
    always @(posedge clk or negedge nReset) begin
        if (!nReset) begin
            state   <= IDLE;
            cmd_ack <= 1'b0;
            scl_oen <= 1'b1;
            sda_oen <= 1'b1;
            sda_chk <= 1'b0;
        end

        else if (al) begin
            state   <= IDLE;
            cmd_ack <= 1'b0;
            scl_oen <= 1'b1;
            sda_oen <= 1'b1;
            sda_chk <= 1'b0;
        end

        else begin
            cmd_ack <= 1'b0;

            if (clk_en && !slave_wait) begin

                case (state)

                    IDLE: begin
                        if (ena && !cmd_seen) begin
                            case (cmd)
                                I2C_CMD_START: state <= START_A;
                                I2C_CMD_STOP:  state <= STOP_A;
                                I2C_CMD_READ:  state <= READ_A;
                                I2C_CMD_WRITE: state <= WRITE_A;
                                default:       state <= IDLE;
                            endcase
                        end

                        sda_chk <= 1'b0;
                    end

                    // START
                    START_A: begin
                        state   <= START_B;
                        sda_oen <= 1'b1;
                    end

                    START_B: begin
                        state   <= START_C;
                        scl_oen <= 1'b1;
                    end

                    START_C: begin
                        state   <= START_D;
                        sda_oen <= 1'b0;
                    end

                    START_D: begin
                        state   <= START_E;
                        scl_oen <= 1'b0;
                    end

                    START_E: begin
                        state   <= IDLE;
                        cmd_ack <= 1'b1;
                    end

                    // STOP
                    STOP_A: begin
                        state   <= STOP_B;
                        scl_oen <= 1'b0;
                        sda_oen <= 1'b0;
                    end

                    STOP_B: begin
                        state   <= STOP_C;
                        scl_oen <= 1'b1;
                    end

                    STOP_C: begin
                        state <= STOP_D;
                    end

                    STOP_D: begin
                        state   <= IDLE;
                        sda_oen <= 1'b1;
                        cmd_ack <= 1'b1;
                    end

                    // READ
                    READ_A: begin
                        state   <= READ_B;
                        scl_oen <= 1'b0;
                        sda_oen <= 1'b1;
                    end

                    READ_B: begin
                        state   <= READ_C;
                        scl_oen <= 1'b1;
                    end

                    READ_C: begin
                        state <= READ_D;
                    end

                    READ_D: begin
                        state   <= IDLE;
                        scl_oen <= 1'b0;
                        cmd_ack <= 1'b1;
                    end

                    // WRITE
                    WRITE_A: begin
                        state   <= WRITE_B;
                        scl_oen <= 1'b0;
                        sda_oen <= din;
                    end

                    WRITE_B: begin
                        state <= WRITE_C;
                        scl_oen <= 1'b1;
                    end

                    WRITE_C: begin
                        state   <= WRITE_D;
                        sda_chk <= 1'b1;
                    end

                    WRITE_D: begin
                        state   <= IDLE;
                        scl_oen <= 1'b0;
                        sda_chk <= 1'b0;
                        cmd_ack <= 1'b1;
                    end

                    default: begin
                        state <= IDLE;
                    end

                endcase
            end
        end
    end

endmodule


