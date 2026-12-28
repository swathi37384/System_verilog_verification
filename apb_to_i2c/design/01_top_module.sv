`include "apb_master.sv"
`include "apb_slave.sv"
`include "byte_controller.sv"
`include "i2c_bit_ctrl.sv"

module apb_i2c_top (
    input hclk,
    input hrst,

    input transfer,
    input write,
    input [11:0] addr,
    input [31:0] wdata,
    output [31:0] rdata,

    inout scl,
    inout sda
);

    // APB master signals
    wire [11:0] paddr;
    wire [31:0] pwdata;
    wire [31:0] prdata;
    wire psel;
    wire pwrite;
    wire penable;
    wire pready;
    wire pslverr;

    // I2C registers
    wire [15:0] prescalar;
    wire [7:0] control;
    wire [7:0] transmit;
    wire [7:0] command;
    wire [7:0] receive;
    wire [7:0] status;

    // Byte controller signals
    wire [7:0] byte_dout;
    wire byte_busy;
    wire cmd_ack;
    wire ack_out;
    wire al;

    // I2C bus signals
    wire scl_o;
    wire scl_oen;
    wire sda_o;
    wire sda_oen;

    // APB master
    apb_master u_apb_master (
        .hclk(hclk),
        .hrst(hrst),
        .transfer(transfer),
        .write(write),
        .addr(addr),
        .wdata(wdata),
        .rdata(rdata),
        .psel(psel),
        .pwrite(pwrite),
        .penable(penable),
        .paddr(paddr),
        .pwdata(pwdata),
        .pready(pready),
        .pslverr(pslverr),
        .prdata(prdata)
    );

    // APB slave
    apb_slave u_apb_slave (
        .hclk(hclk),
        .hrst(hrst),
        .psel(psel),
        .penable(penable),
        .pwrite(pwrite),
        .paddr(paddr),
        .pwdata(pwdata),
        .pready(pready),
        .pslverr(pslverr),
        .prdata(prdata),
        .prescalar(prescalar),
        .control(control),
        .transmit(transmit),
        .command(command),
        .receive(receive),
        .status(status),
        .cmd_ack(cmd_ack)
    );

    // Byte controller (contains the bit controller)
    byte_ctrl u_byte_ctrl (
        .clk(hclk),
        .rst(hrst),
        .ena(control[7]),
        .clk_cnt(prescalar),
        .din(transmit),
        .ack_in(command[3]),
        .start(command[7]),
        .stop(command[6]),
        .read(command[5]),
        .write(command[4]),
        .dout(byte_dout),
        .busy(byte_busy),
        .cmd_ack(cmd_ack),
        .ack_out(ack_out),
        .al(al),
        .scl_i(scl),
        .sda_i(sda),
        .scl_o(scl_o),
        .sda_o(sda_o),
        .scl_oen(scl_oen),
        .sda_oen(sda_oen)
    );

    // Register feedback
    assign receive = byte_dout;
    assign status = {ack_out, byte_busy, al, 5'b00000};

    // Open-drain I2C bus
    assign scl = scl_oen ? 1'bz : scl_o;
    assign sda = sda_oen ? 1'bz : sda_o;

endmodule
