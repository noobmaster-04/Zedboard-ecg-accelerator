`default_nettype none
`timescale 1ns / 1ps
module squarer (
    input wire signed [17:0] d,
    output wire [35:0] sq
);
    wire signed [47:0] product;
    dsp48_lane #(
        .MAC(0)
    ) u_square (
        .clk(1'b0),
        .rst(1'b0),
        .commit(1'b1),
        .x(d),
        .y(18'sd0),
        .b(d),
        .p(product)
    );
    assign sq = product[35:0];
endmodule

`default_nettype wire
