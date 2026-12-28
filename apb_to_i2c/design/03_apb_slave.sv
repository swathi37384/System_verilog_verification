
module apb_slave (
    input hclk,
    input hrst,

    input psel,
    input pwrite,
    input penable,
    input [11:0] paddr,
    input [31:0] pwdata,

    output pready,
    output pslverr,
    output reg [31:0] prdata,

    output reg [15:0] prescalar,
    output reg [7:0] control,
    output reg [7:0] transmit,
    output reg [7:0] command,

    input [7:0] receive,
    input [7:0] status,
    input cmd_ack
);

    `define PRESCALAR 4'h0
    `define CONTROL   4'h1
    `define TRANSMIT  4'h2
    `define COMMAND   4'h3
    `define RECEIVE   4'h4
    `define STATUS    4'h5

    parameter EN   = 7;
    parameter IEN  = 6;

    parameter STA  = 7;
    parameter STO  = 6;
    parameter RD   = 5;
    parameter WR   = 4;
    parameter ACK  = 3;
    parameter IACK = 0;

    wire [3:0] s_apb_addr;

    assign s_apb_addr = paddr[5:2];

    assign pready  = 1'b1;
    assign pslverr = 1'b0;

    always @(posedge hclk or negedge hrst) begin
        if (!hrst) begin
            prescalar <= 16'hFFFF;
            control   <= 8'h00;
            transmit  <= 8'h00;
            command   <= 8'h00;
        end
        else begin

            if (cmd_ack)
                command <= 8'h00;

            if (psel && penable && pwrite) begin
                case (s_apb_addr)

                    `PRESCALAR: begin
                        if (!control[EN])
                            prescalar <= pwdata[15:0];
                    end

                    `CONTROL:
                        control <= pwdata[7:0];

                    `TRANSMIT:
                        transmit <= pwdata[7:0];

                    `COMMAND: begin
                        if (!cmd_ack)
                            command <= {
                                pwdata[STA:WR],
                                pwdata[ACK],
                                2'b00,
                                pwdata[IACK]
                            };
                    end

                    default: begin
                    end
 
                endcase
            end
        end
    end

    always @(*) begin
        prdata = 32'h00000000;

        if (psel && penable && !pwrite) begin
            case (s_apb_addr)

                `PRESCALAR:
                    prdata = {16'h0000, prescalar};

                `CONTROL:
                    prdata = {24'h000000, control};

                `TRANSMIT:
                    prdata = {24'h000000, transmit};

                `RECEIVE:
                    prdata = {24'h000000, receive};

                `STATUS:
                    prdata = {24'h000000, status};

                `COMMAND:
                    prdata = {24'h000000, command};

                default:
                    prdata = 32'h00000000;

            endcase
        end
    end

endmodule
