`default_nettype none
`timescale 1ns / 1ps
// M1 | Cascaded symmetric bandpass filters. Transfer only on valid and ready.
module module_1 (
    input wire clk,
    input wire rst,
    input wire in_valid,
    input wire out_ready,
    input wire signed [15:0] din,
    output wire in_ready,
    output wire out_valid,
    output wire signed [17:0] dout
);
    wire signed [16:0] lp_data;
    wire lp_valid, lp_ready;
    lpf low (
        .clk(clk),
        .rst(rst),
        .in_valid(in_valid),
        .out_ready(lp_ready),
        .din(din),
        .in_ready(in_ready),
        .out_valid(lp_valid),
        .dout(lp_data)
    );
    hpf high (
        .clk(clk),
        .rst(rst),
        .in_valid(lp_valid),
        .out_ready(out_ready),
        .din(lp_data),
        .in_ready(lp_ready),
        .out_valid(out_valid),
        .dout(dout)
    );
endmodule

`default_nettype wire
