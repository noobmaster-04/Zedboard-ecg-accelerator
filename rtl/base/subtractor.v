`timescale 1ns / 1ps
`default_nettype none
// Width-preserving arithmetic. Extend operands before instantiation to retain carry.
module subtractor #(
    parameter WIDTH = 32
) (
    input  wire [WIDTH-1:0] lhs,
    input  wire [WIDTH-1:0] rhs,
    output wire [WIDTH-1:0] result
);
    assign result = lhs - rhs;
endmodule
`default_nettype wire
