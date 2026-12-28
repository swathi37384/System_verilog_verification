
module apb_master (
    input hclk,
    input hrst,
    input transfer,
    input write,
    input [11:0] addr,
    input [31:0] wdata,
    output reg [31:0] rdata,

    output reg psel,
    output reg pwrite,
    output reg penable,
    output reg [11:0] paddr,
    output reg [31:0] pwdata,

    input pready,
    input pslverr,
    input [31:0] prdata
);

    parameter IDLE   = 2'b00;
    parameter SETUP  = 2'b01;
    parameter ACCESS = 2'b10;

    reg [1:0] state, next_state;

    always @(posedge hclk or negedge hrst) begin
        if (!hrst) begin
            state <= IDLE;
            rdata <= 32'b0;
        end
        else begin
            state <= next_state;

            if (psel && penable && pready && !pwrite)
                rdata <= prdata;
        end
    end

    always @(*) begin
        next_state = state;

        case (state)
            IDLE: begin
                if (transfer)
                    next_state = SETUP;
            end

            SETUP: begin
                next_state = ACCESS;
            end

            ACCESS: begin
                if (pready) begin
                    if (transfer)
                        next_state = SETUP;
                    else
                        next_state = IDLE;
                end
            end

            default: next_state = IDLE;
        endcase
    end

always @(posedge hclk or negedge hrst) begin

    if (!hrst) begin
        paddr   <= 0;
        pwdata  <= 0;
        pwrite  <= 0;
        psel    <= 0;
        penable <= 0;
    end

    else begin

        case (next_state)

            IDLE: begin
                psel    <= 0;
                penable <= 0;
            end

            SETUP: begin
                paddr   <= addr;
                pwrite  <= write;
                pwdata  <= write ? wdata : 0;
                psel    <= 1;
                penable <= 0;
            end

            ACCESS: begin
                psel    <= 1;
                penable <= 1;
            end

            default: begin
                psel    <= 0;
                penable <= 0;
            end

        endcase

    end

end

endmodule
