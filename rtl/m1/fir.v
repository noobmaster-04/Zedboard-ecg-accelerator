`default_nettype none
`timescale 1ns / 1ps
// Symmetric folded FIR. Delay line is stationary throughout a dot product.
module fir #(
    parameter N = 71,
    parameter W = 16,
    parameter LANES = 2,
    parameter FILE = "lp.mem"
) (
    input wire clk,
    input wire rst,
    input wire in_valid,
    input wire out_ready,
    input wire signed [W-1:0] din,
    output wire in_ready,
    output reg out_valid,
    output reg signed [W:0] dout
);
    localparam MID = N / 2;
    reg signed [W-1:0] hist [0:N-1];
    reg signed [ 15:0] coeff[0:N-1];
    initial $readmemh(FILE, coeff);
    reg busy;
    reg [31:0] pos;
    reg [2:0] pipe;
    wire issue = busy && pos <= MID;
    wire load = in_valid && in_ready;
    assign in_ready = !busy && (!out_valid || out_ready);
    wire signed [47:0] partial[0:LANES-1];
    genvar g;
    generate
        for (g = 0; g < LANES; g = g + 1) begin : lanes
            wire [31:0] idx = pos + g;
            wire signed [W-1:0] left = idx <= MID ? hist[idx] : 0;
            wire signed [W-1:0] right = idx < MID ? hist[N-1-idx] : 0;
            wire signed [15:0] c = idx <= MID ? coeff[idx] : 0;
            wire signed [17:0] a = left, d = right, b = c;
            dsp48_lane u_mac (
                .clk(clk),
                .rst(rst || load),
                .commit(pipe[2]),
                .x(a),
                .y(d),
                .b(b),
                .p(partial[g])
            );
        end
    endgenerate

    integer j;
    // Fold the parallel MAC results and apply Q1.15 rounding before truncation.
    wire [47:0] reduction[0:LANES];
    assign reduction[0] = 48'd16384;
    generate
        for (g = 0; g < LANES; g = g + 1) begin : reduction_chain
            adder #(
                .WIDTH(48)
            ) u_reduce (
                .lhs(reduction[g]),
                .rhs(partial[g]),
                .result(reduction[g+1])
            );
        end
    endgenerate
    wire signed [47:0] total = reduction[LANES];
    always @(posedge clk) begin
        if (rst) begin
            for (j = 0; j < N; j = j + 1) hist[j] <= 0;
            pos <= 0;
            busy <= 0;
            out_valid <= 0;
            dout <= 0;
            pipe <= 0;
        end else begin
            pipe <= {pipe[1:0], issue};
            if (out_valid && out_ready) out_valid <= 0;
            if (load) begin
                for (j = 1; j < N; j = j + 1) hist[j] <= hist[j-1];
                hist[0] <= din;
                busy <= 1;
                pos <= 0;
            end else if (issue) pos <= pos + LANES;
            else if (busy && pipe == 0) begin
                dout <= total >>> 15;
                busy <= 0;
                out_valid <= 1;
            end
        end
    end
endmodule
`default_nettype wire
