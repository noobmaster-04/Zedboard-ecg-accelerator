`default_nettype none
`timescale 1ns / 1ps
module hpf (
    input wire clk,
    input wire rst,
    input wire in_valid,
    input wire out_ready,
    input wire signed [16:0] din,
    output wire in_ready,
    output wire out_valid,
    output wire signed [17:0] dout
);
    fir #(
        .N(175),
        .W(17),
        .LANES(4),
        .FILE("hp.mem")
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
