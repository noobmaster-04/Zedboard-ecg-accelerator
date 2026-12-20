`default_nettype none
`timescale 1ns / 1ps
module derivative (
    input wire clk,
    input wire rst,
    input wire en,
    input wire signed [17:0] hp,
    output wire signed [17:0] d
);
    reg signed [17:0] d1, d2, d3, d4;
    // Pair the outer and inner differences before applying the factor of two.
    wire signed [20:0] x0 = hp, x1 = d1, x3 = d3, x4 = d4;
    wire signed [20:0] outer_diff;
    subtractor #(
        .WIDTH(21)
    ) u_outer_diff (
        .lhs(x0),
        .rhs(x4),
        .result(outer_diff)
    );
    wire signed [20:0] inner_diff;
    subtractor #(
        .WIDTH(21)
    ) u_inner_diff (
        .lhs(x1),
        .rhs(x3),
        .result(inner_diff)
    );
    wire signed [20:0] diff;
    adder #(
        .WIDTH(21)
    ) u_diff (
        .lhs(outer_diff),
        .rhs({inner_diff[19:0], 1'b0}),
        .result(diff)
    );

    assign d = diff >>> 3;
    always @(posedge clk)
        if (rst) begin
            d1 <= 0;
            d2 <= 0;
            d3 <= 0;
            d4 <= 0;
        end else if (en) begin
            d1 <= hp;
            d2 <= d1;
            d3 <= d2;
            d4 <= d3;
        end
endmodule

`default_nettype wire
