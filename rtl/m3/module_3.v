`default_nettype none
`timescale 1ns / 1ps
// M3 | Rolling sum of the most recent 54 squared derivatives at 360 Hz.
module module_3 (
    input wire clk,
    input wire rst,
    input wire en,
    input wire [35:0] sq,
    output reg [41:0] energy
);
    reg [35:0] delay[0:53];
    integer i;
    // The outgoing square is already included in energy. Subtract it first.
    wire signed [41:0] retained;
    subtractor #(
        .WIDTH(42)
    ) u_retained (
        .lhs(energy),
        .rhs({6'b0, delay[53]}),
        .result(retained)
    );
    wire signed [41:0] next_energy;
    adder #(
        .WIDTH(42)
    ) u_next_energy (
        .lhs(retained),
        .rhs({6'b0, sq}),
        .result(next_energy)
    );

    always @(posedge clk)
        if (rst) begin
            energy <= 0;
            for (i = 0; i < 54; i = i + 1) delay[i] <= 0;
        end else if (en) begin
            energy   <= next_energy;
            delay[0] <= sq;
            for (i = 1; i < 54; i = i + 1) delay[i] <= delay[i-1];
        end
endmodule

`default_nettype wire
