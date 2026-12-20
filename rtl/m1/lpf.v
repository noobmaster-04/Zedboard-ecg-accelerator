`default_nettype none
`timescale 1ns / 1ps
module lpf (
    input wire clk,
    input wire rst,
    input wire in_valid,
    input wire out_ready,
    input wire signed [15:0] din,
    output wire in_ready,
    output wire out_valid,
    output wire signed [16:0] dout
);
    fir #(
        .N(71),
        .W(16),
        .LANES(2),
        .FILE("lp.mem")
    ) core (
        .clk(clk),
        .rst(rst),
        .in_valid(in_valid),
        .out_ready(out_ready),
        .din(din),
        .in_ready(in_ready),
        .out_valid(out_valid),
        .dout(dout)
    );
endmodule

`default_nettype wire
