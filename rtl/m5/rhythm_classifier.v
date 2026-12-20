`default_nettype none
`timescale 1ns / 1ps
module rhythm_classifier (
    input wire clk,
    input wire rst,
    input wire commit,
    input wire [31:0] rpeak,
    input wire [15:0] width,
    output reg [31:0] rr,
    output reg [2:0] label,
    output reg [35:0] sum,
    output reg [31:0] used
);
    reg [31:0] previous_peak;
    integer k;
    reg [2:0] rate, pending_rate;
    reg [31:0] persistence;
    // M4 serializes commits. Capture at C, scale at C+1, compare at C+2,
    // then publish all history and classification outputs together at C+3.
    reg [2:0] valid_pipe;
    reg [31:0] interval_q;
    reg [15:0] width_q;
    reg [39:0] ten_rr_q, triple_sum_q;
    reg [35:0] extended_q, next_sum;
    reg pvc;
    reg post_pvc;
    reg [31:0] intervals[0:7];

    wire signed [31:0] elapsed;
    subtractor #(
        .WIDTH(32)
    ) u_elapsed (
        .lhs(rpeak),
        .rhs(previous_peak),
        .result(elapsed)
    );
    wire [31:0] interval = previous_peak == 0 ? 0 : elapsed;
    // A premature wide beat and the following pause are excluded from rate history.
    // Compare against the previous eight-beat mean without rounding.
    // 44 samples at <80% RR or 36 samples at <75% RR (360 Hz).
    wire [39:0] rr_ext = {8'b0, interval_q};
    wire [39:0] sum_ext = {4'b0, sum};
    wire wide_early = width_q >= 44 && ten_rr_q < sum_ext;
    wire very_early = width_q >= 36 && (rr_ext << 5) < triple_sum_q;

    wire signed [35:0] extended_sum;
    adder #(
        .WIDTH(36)
    ) u_extended_sum (
        .lhs(sum),
        .rhs({4'b0, interval_q}),
        .result(extended_sum)
    );
    wire signed [35:0] updated_sum;
    subtractor #(
        .WIDTH(36)
    ) u_updated_sum (
        .lhs(extended_q),
        .rhs(used == 8 ? {4'b0, intervals[0]} : 36'd0),
        .result(updated_sum)
    );
    // No history writes until the last stage. Invalid payloads are ignored.
    always @(posedge clk) begin
        if (rst) begin
            valid_pipe <= 0;
            previous_peak <= 0;
        end else begin
            valid_pipe <= {valid_pipe[1:0], commit};
            if (commit) begin
                previous_peak <= rpeak;
                interval_q <= interval;
                width_q <= width;
            end
            if (valid_pipe[0]) begin
                ten_rr_q <= (rr_ext << 3) + (rr_ext << 1);
                triple_sum_q <= (sum_ext << 1) + sum_ext;
                extended_q <= extended_sum;
            end
            if (valid_pipe[1]) begin
                pvc <= used == 8 && (wide_early || very_early);
                next_sum <= updated_sum;
            end
        end
    end

    wire [ 2:0] next_rate = next_sum > 2880 ? 1 : next_sum < 1728 ? 2 : 0;
    always @(posedge clk) begin
        if (rst) begin
            rr <= 0;
            label <= 7;
            sum <= 0;
            used <= 0;
            persistence <= 0;
            post_pvc <= 0;
            rate <= 7;
            pending_rate <= 7;
            for (k = 0; k < 8; k = k + 1) intervals[k] <= 0;
        end else if (valid_pipe[2]) begin
            rr <= interval_q;
            post_pvc <= pvc;
            label <= width_q == 0 ? 7 : pvc ? 3 : rate;
            if (interval_q != 0 && !pvc && !post_pvc) begin
                for (k = 0; k < 7; k = k + 1) intervals[k] <= intervals[k+1];
                intervals[7] <= interval_q;
                sum <= next_sum;
                if (used < 8) used <= used + 1;
                if (used >= 7) begin
                    pending_rate <= next_rate;
                    persistence  <= pending_rate == next_rate ? persistence + 1 : 1;
                    if (pending_rate == next_rate && persistence >= 2) begin
                        rate <= next_rate;
                        if (width_q != 0) label <= next_rate;
                    end
                end
            end
        end
    end
endmodule

`default_nettype wire
