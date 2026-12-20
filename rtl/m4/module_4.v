`default_nettype none
`timescale 1ns / 1ps
// Adaptive detector. A saved candidate can commit before the current candidate.
// M4 | Candidate selection and adaptive signal and noise levels.
module module_4 (
    input wire clk,
    input wire rst,
    input wire in_valid,
    input wire out_ready,
    input wire [41:0] energy,
    input wire [35:0] sum,
    input wire [31:0] used,
    input wire [31:0] refined,
    input wire [15:0] span,
    input wire done,
    output wire in_ready,
    output wire start,
    output wire commit,
    output reg out_valid,
    output reg [31:0] n,
    output reg [31:0] idx,
    output reg [31:0] candidate,
    output reg [31:0] rpeak,
    output reg [15:0] width
);
    localparam TAKE = 0, TEST = 1, LOAD = 2, FINISH = 3, COMMIT = 4, HOLD = 5,
               CAPTURE_GAPS = 6, SCALE_RR = 7, DECIDE = 8,
               RR_SCALE = 9, RR_COMPARE = 10, RR_PUBLISH = 11;
    reg [3:0] state;
    reg [31:0] gap_q, saved_gap_q;
    reg [43:0] scaled_gap_q, scaled_sum_q;
    reg refractory_ok, saved_ok;
    reg [31:0] last_index, saved_index, saved_rpeak;
    reg [15:0] saved_width;
    reg signed [47:0]
        signal_level,
        noise,
        previous_energy,
        prior_energy,
        peak_energy,
        saved_energy,
        accepted_energy;
    reg replay, store_only;
    assign in_ready = state == TAKE;
    assign start = state == LOAD;
    assign commit = state == COMMIT;
    // Threshold = noise + (signal - noise)/4. Adaptive updates use 1/8.
    wire signed [47:0] separation;
    subtractor #(
        .WIDTH(48)
    ) u_separation (
        .lhs(signal_level),
        .rhs(noise),
        .result(separation)
    );
    wire signed [47:0] threshold;
    adder #(
        .WIDTH(48)
    ) u_thr (
        .lhs(noise),
        .rhs(separation >>> 2),
        .result(threshold)
    );
    wire signed [47:0] noise_delta;
    subtractor #(
        .WIDTH(48)
    ) u_noise_delta (
        .lhs(peak_energy),
        .rhs(noise),
        .result(noise_delta)
    );
    wire signed [47:0] next_noise;
    adder #(
        .WIDTH(48)
    ) u_next_noise (
        .lhs(noise),
        .rhs(noise_delta >>> 3),
        .result(next_noise)
    );
    wire signed [47:0] signal_delta;
    subtractor #(
        .WIDTH(48)
    ) u_signal_delta (
        .lhs(accepted_energy),
        .rhs(signal_level),
        .result(signal_delta)
    );
    wire signed [47:0] next_signal;
    adder #(
        .WIDTH(48)
    ) u_next_signal (
        .lhs(signal_level),
        .rhs(signal_delta >>> 3),
        .result(next_signal)
    );
    wire signed [31:0] peak_index;
    subtractor #(
        .WIDTH(32)
    ) u_peak_index (
        .lhs(n),
        .rhs(32'd1),
        .result(peak_index)
    );
    wire signed [31:0] gap_bits;
    subtractor #(
        .WIDTH(32)
    ) u_gap_bits (
        .lhs(idx),
        .rhs(last_index),
        .result(gap_bits)
    );
    wire signed [31:0] saved_gap_bits;
    subtractor #(
        .WIDTH(32)
    ) u_saved_gap_bits (
        .lhs(idx),
        .rhs(saved_index),
        .result(saved_gap_bits)
    );

    wire [31:0] gap = gap_bits;
    wire [31:0] saved_gap = saved_gap_bits;
    always @(posedge clk) begin
        if (rst) begin
            state <= TAKE;
            out_valid <= 0;
            n <= 0;
            last_index <= 0;
            saved_index <= 0;
            signal_level <= 0;
            noise <= 0;
            previous_energy <= 0;
            prior_energy <= 0;
        end else
            case (state)
                TAKE:
                if (in_valid) begin
                    prior_energy <= previous_energy;
                    previous_energy <= {6'd0, energy};
                    n <= n + 1;
                    if (n < 720 && energy > signal_level) signal_level <= {6'd0, energy};
                    // The first 720 samples establish the initial signal level.
                    // Freeze the local maximum while in_ready is low.
                    if (n >= 721 && previous_energy > prior_energy &&
                        previous_energy >= energy) begin
                        idx <= peak_index;
                        peak_energy <= previous_energy;
                        replay <= 0;
                        state <= CAPTURE_GAPS;
                    end
                end
                CAPTURE_GAPS: begin
                    gap_q <= gap;
                    saved_gap_q <= saved_gap;
                    state <= SCALE_RR;
                end
                SCALE_RR: begin
                    // Preserve the original 44-bit unsigned comparison.
                    scaled_gap_q <= 44'd800 * {12'd0, gap_q};
                    scaled_sum_q <= 44'd166 * {8'd0, sum};
                    refractory_ok <= gap_q >= 32'd72;
                    saved_ok <= saved_index != 0 && used == 8 && saved_gap_q >= 32'd72;
                    state <= DECIDE;
                end
                DECIDE: begin
                    if (!refractory_ok) state <= TAKE;
                    else if (saved_ok && scaled_gap_q > scaled_sum_q) begin
                        // Commit the recovered beat before replaying the current peak.
                        candidate <= saved_index;
                        rpeak <= saved_rpeak;
                        width <= saved_width;
                        accepted_energy <= saved_energy;
                        replay <= 1;
                        state <= COMMIT;
                    end else state <= TEST;
                end
                TEST: begin
                    if (peak_energy <= threshold) noise <= next_noise;
                    if (peak_energy > threshold ||
                        (2 * peak_energy > threshold &&
                        (saved_index == 0 || peak_energy > saved_energy))) begin
                        store_only <= (peak_energy <= threshold);
                        state <= LOAD;
                    end else state <= TAKE;
                end
                LOAD: if (done) state <= FINISH;
                FINISH: begin
                    if (store_only) begin
                        saved_rpeak <= refined;
                        saved_width <= span;
                        saved_index <= idx;
                        saved_energy <= peak_energy;
                        state <= TAKE;
                    end else begin
                        rpeak <= refined;
                        width <= span;
                        candidate <= idx;
                        accepted_energy <= peak_energy;
                        state <= COMMIT;
                    end
                end
                COMMIT: begin
                    signal_level <= next_signal;
                    last_index <= candidate;
                    saved_index <= 0;
                    // Match the three registered stages after M5 commit.
                    state <= RR_SCALE;
                end
                RR_SCALE: state <= RR_COMPARE;
                RR_COMPARE: state <= RR_PUBLISH;
                RR_PUBLISH: begin
                    out_valid <= 1;
                    state <= HOLD;
                end
                HOLD:
                if (out_ready) begin
                    out_valid <= 0;
                    state <= replay ? TEST : TAKE;
                    replay <= 0;
                end
                default: state <= TAKE;
            endcase
    end
endmodule

`default_nettype wire
