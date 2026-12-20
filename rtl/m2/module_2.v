`default_nettype none
`timescale 1ns / 1ps
// M2 | Five-point derivative and signed DSP48E1 square. Enable advances sample history.
module module_2 (
    input wire clk,
    input wire rst,
    input wire en,
    input wire signed [17:0] hp,
    output wire signed [17:0] d,
    output reg [35:0] sq,
    output reg sq_valid
);
    derivative u_derivative (
        .clk(clk),
        .rst(rst),
        .en (en),
        .hp (hp),
        .d  (d)
    );
    // d is the current combinational derivative. sq is qualified by sq_valid.
    reg signed [17:0] derivative_q;
    reg derivative_valid;
    wire [35:0] product;
    squarer u_squarer (
        .d (derivative_q),
        .sq(product)
    );

    always @(posedge clk) begin
        if (rst) begin
            derivative_valid <= 0;
            sq_valid <= 0;
            derivative_q <= 0;
            sq <= 0;
        end else begin
            derivative_valid <= en;
            sq_valid <= derivative_valid;
            if (en) derivative_q <= d;
            if (derivative_valid) sq <= product;
        end
    end
endmodule

`default_nettype wire
