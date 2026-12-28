
module byte_ctrl (
    input clk,
    input rst,
    input ena, //enables i2c
  input [15:0] clk_cnt, 
    input [7:0] din,
    input ack_in,
    input start,
    input stop,
    input read,
    input write,

    output reg [7:0] dout,
    output reg busy, //byte controller is performming an operation
    output reg cmd_ack,// indicates command completion
    output reg ack_out,// indicates received ack/nack
    output al,// arbitration lost

    input scl_i,
    input sda_i,
    output scl_o,
    output sda_o,
    output scl_oen,
    output sda_oen
);

    localparam IDLE  = 3'd0;
    localparam START = 3'd1;
    localparam WRITE = 3'd2;
    localparam READ  = 3'd3;
    localparam ACK   = 3'd4;
    localparam STOP  = 3'd5;

    parameter CMD_START = 4'b0001;
    parameter CMD_STOP  = 4'b0010;
    parameter CMD_READ  = 4'b0100;
    parameter CMD_WRITE = 4'b0101;

    reg [2:0] state;
  reg [7:0] shift_reg; //holds transmitting or receiving data
  reg [3:0] bit_cnt;   //counts eight data bits

  reg [3:0] bit_cmd;  //command sent to bit controller
    reg cmd_active;   //indicates bit command has been issued
    reg cmd_seen;     //prevent accepting same apb command repeatedly

  // cmd_active: Controls the handshake between byte controller and bit controller.
// cmd_seen: Prevents the byte controller from accepting the same APB command more than once.
  
    reg pending_write;//remember requested write
    reg pending_read; // remember requested read
    reg pending_stop; // remember requested stop
    reg ack_for_write; 

    wire bit_cmd_ack;
    wire bit_busy;
    wire bit_al;
    wire bit_dout;
    wire bit_din;

    assign al = bit_al;

    assign bit_din =
        (state == ACK && !ack_for_write) ? ack_in : shift_reg[7];

    always @(*) begin
        busy = (state != IDLE);
    end

    // Byte controller FSM
    always @(posedge clk or posedge rst) begin
      if (!rst) begin
            state         <= IDLE;
            shift_reg     <= 8'h00;
            bit_cnt       <= 4'd0;
            bit_cmd       <= 4'b0000;
            cmd_active    <= 1'b0;
            cmd_seen      <= 1'b0;

            pending_write <= 1'b0;
            pending_read  <= 1'b0;
            pending_stop  <= 1'b0;

            ack_for_write <= 1'b0;

            dout          <= 8'h00;
            cmd_ack       <= 1'b0;
            ack_out       <= 1'b1;
        end
        else begin
            cmd_ack <= 1'b0;

            case (state)

                IDLE: begin
                    bit_cmd    <= 4'b0000;
                    cmd_active <= 1'b0;
                    bit_cnt    <= 4'd0;

                    // Wait until the APB command is cleared
                    if (!(start || write || read || stop)) begin
                        cmd_seen <= 1'b0;
                    end
                    else if (ena && !cmd_seen) begin
                        cmd_seen <= 1'b1;

                        pending_write <= write;
                        pending_read  <= read;
                        pending_stop  <= stop;

                        shift_reg <= din;

                        if (start)
                            state <= START;
                        else if (write)
                            state <= WRITE;
                        else if (read)
                            state <= READ;
                        else if (stop)
                            state <= STOP;
                    end
                end

                START: begin
                    if (!cmd_active) begin
                        bit_cmd    <= CMD_START;
                        cmd_active <= 1'b1;
                    end
                    else if (bit_cmd_ack) begin
                        bit_cmd    <= 4'b0000;
                        cmd_active <= 1'b0;

                        if (pending_write) begin
                            state   <= WRITE;
                            bit_cnt <= 0;
                        end
                        else if (pending_read) begin
                            state   <= READ;
                            bit_cnt <= 0;
                        end
                        else if (pending_stop) begin
                            state <= STOP;
                        end
                        else begin
                            state   <= IDLE;
                            cmd_ack <= 1'b1;
                        end
                    end
                end

                WRITE: begin
                    if (!cmd_active) begin
                        bit_cmd    <= CMD_WRITE;
                        cmd_active <= 1'b1;
                    end
                    else if (bit_cmd_ack) begin
                        bit_cmd    <= 4'b0000;
                        cmd_active <= 1'b0;

                        shift_reg <= {shift_reg[6:0], 1'b0};

                        if (bit_cnt == 7) begin
                            bit_cnt       <= 0;
                            ack_for_write <= 1'b1;
                            state         <= ACK;
                        end
                        else begin
                            bit_cnt <= bit_cnt + 1'b1;
                        end
                    end
                end

                READ: begin
                    if (!cmd_active) begin
                        bit_cmd    <= CMD_READ;
                        cmd_active <= 1'b1;
                    end
                    else if (bit_cmd_ack) begin
                        bit_cmd    <= 4'b0000;
                        cmd_active <= 1'b0;

                        shift_reg <= {shift_reg[6:0], bit_dout};

                        if (bit_cnt == 7) begin
                            dout          <= {shift_reg[6:0], bit_dout};
                            bit_cnt       <= 0;
                            ack_for_write <= 1'b0;
                            state         <= ACK;
                        end
                        else begin
                            bit_cnt <= bit_cnt + 1'b1;
                        end
                    end
                end

                ACK: begin
                    if (!cmd_active) begin
                        if (ack_for_write)
                            bit_cmd <= CMD_READ;
                        else
                            bit_cmd <= CMD_WRITE;

                        cmd_active <= 1'b1;
                    end
                    else if (bit_cmd_ack) begin
                        bit_cmd    <= 4'b0000;
                        cmd_active <= 1'b0;

                        if (ack_for_write)
                            ack_out <= ~bit_dout;

                        if (pending_stop) begin
                            state <= STOP;
                        end
                        else begin
                            state   <= IDLE;
                            cmd_ack <= 1'b1;

                            pending_write <= 1'b0;
                            pending_read  <= 1'b0;
                            pending_stop  <= 1'b0;
                        end
                    end
                end

                STOP: begin
                    if (!cmd_active) begin
                        bit_cmd    <= CMD_STOP;
                        cmd_active <= 1'b1;
                    end
                    else if (bit_cmd_ack) begin
                        bit_cmd    <= 4'b0000;
                        cmd_active <= 1'b0;

                        state   <= IDLE;
                        cmd_ack <= 1'b1;

                        pending_write <= 1'b0;
                        pending_read  <= 1'b0;
                        pending_stop  <= 1'b0;
                    end
                end

                default: begin
                    state      <= IDLE;
                    bit_cmd    <= 4'b0000;
                    cmd_active <= 1'b0;
                end

            endcase
        end
    end

    // Single bit-controller instance
    i2c_master_bit_ctrl u_bit_ctrl (
        .clk(clk),
        .nReset(~rst),
        .ena(ena),
        .clk_cnt(clk_cnt),
        .cmd(bit_cmd),
        .cmd_ack(bit_cmd_ack),
        .busy(bit_busy),
        .al(bit_al),
        .din(bit_din),
        .dout(bit_dout),
        .scl_i(scl_i),
        .scl_o(scl_o),
        .scl_oen(scl_oen),
        .sda_i(sda_i),
        .sda_o(sda_o),
        .sda_oen(sda_oen)
    );

endmodule




