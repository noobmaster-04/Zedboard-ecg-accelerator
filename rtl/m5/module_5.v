`timescale 1ns / 1ps
`default_nettype none
// Refine a candidate on request. Update RR history only for committed beats.
// M5 | Raw-window refinement and rhythm classification.
module module_5 (
    input wire clk,
    input wire rst,
    input wire start,
    input wire commit,
    input wire write_sample,
    input wire signed [15:0] raw,
    input wire [31:0] n,
    input wire [31:0] idx,
    input wire [31:0] rpeak,
    input wire [15:0] width,
    output wire done,
    output wire [31:0] refined,
    output wire [31:0] rr,
    output wire [31:0] used,
    output wire [15:0] span,
    output wire [2:0] label,
    output wire [35:0] sum
);
    rhythm_classifier classify (
        .clk(clk),
        .rst(rst),
        .commit(commit),
        .rpeak(rpeak),
        .width(width),
        .rr(rr),
        .label(label),
        .sum(sum),
        .used(used)
    );
    morphology locate (
        .clk(clk),
        .rst(rst),
        .start(start),
        .write_sample(write_sample),
        .n(n),
        .idx(idx),
        .raw(raw),
        .done(done),
        .refined(refined),
        .span(span)
    );
endmodule
`default_nettype wire
