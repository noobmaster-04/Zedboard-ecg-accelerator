`default_nettype none
`timescale 1ns / 1ps
// M5. Capture the 161-sample window once. Precompute four-difference
// slopes sequentially so no multiport window lookup feeds the quiet counter.
module morphology (
    input wire clk, rst, start, write_sample,
    input wire [31:0] n, idx,
    input wire signed [15:0] raw,
    output wire done,
    output wire [31:0] refined,
    output wire [15:0] span
);
    localparam [3:0] IDLE=0, BASE=1, LOAD=2, PAD=3, READ_PEAK=4,
                     OFFSET=5, REFINE=6, ADDRESS=7, FETCH=8,
                     SCALE=9, DECIDE=10, FINISH=11;
    reg [3:0] state;
    reg signed [15:0] raw_history [0:511];
    reg signed [15:0] window_samples [0:160];
    reg [17:0] slopes [0:158];
    reg [7:0] cursor, peak_position, slope_address, left_edge, right_edge;
    reg [5:0] distance, slope_peak;
    reg [2:0] quiet_count;
    reg clipped, scan_right, bounding;
    reg [31:0] window_start;
    reg [8:0] addr;
    wire [31:0] first_index;
    subtractor u_window(.lhs(idx), .rhs(32'd231), .result(first_index));
    adder u_refine(.lhs(window_start), .rhs({24'b0,peak_position}), .result(refined));
    wire [7:0] measured_width;
    subtractor #(.WIDTH(8)) u_width(.lhs(right_edge),.rhs(left_edge),.result(measured_width));
    assign done = state == FINISH;
    assign span = (clipped || left_edge==0 || right_edge==0) ? 16'd0 : {8'd0,measured_width};

    // Registered history read. During LOAD, cursor is the requested offset.
    reg signed [15:0] sample_q, previous, first_sample;
    reg [7:0] sample_index;
    reg valid_q;
    wire signed [16:0] difference, inverse, baseline_sum;
    wire signed [16:0] current_ext = {sample_q[15],sample_q};
    subtractor #(.WIDTH(17)) u_difference(
        .lhs(current_ext),.rhs({previous[15],previous}),.result(difference));
    subtractor #(.WIDTH(17)) u_inverse(.lhs(17'd0),.rhs(difference),.result(inverse));
    adder #(.WIDTH(17)) u_baseline(
        .lhs(current_ext),.rhs({first_sample[15],first_sample}),.result(baseline_sum));
    wire [15:0] magnitude = difference[16] ? inverse[15:0] : difference[15:0];
    reg [15:0] old1, old2, old3, newest;
    reg [7:0] end_index;
    reg slope_valid;
    wire [16:0] pair_a, pair_b;
    wire [17:0] sum_four;
    adder #(.WIDTH(17)) u_pair_a(.lhs({1'b0,newest}),.rhs({1'b0,old1}),.result(pair_a));
    adder #(.WIDTH(17)) u_pair_b(.lhs({1'b0,old2}),.rhs({1'b0,old3}),.result(pair_b));
    adder #(.WIDTH(18)) u_sum(.lhs({1'b0,pair_a}),.rhs({1'b0,pair_b}),.result(sum_four));

    // Peak search uses registered read and offset. Preserve earliest maximum on ties.
    reg signed [15:0] baseline, peak_sample;
    reg signed [16:0] offset_q;
    wire signed [16:0] offset, negative;
    reg [15:0] best;
    subtractor #(.WIDTH(17)) u_offset(.lhs({peak_sample[15],peak_sample}),
        .rhs({baseline[15],baseline}),.result(offset));
    subtractor #(.WIDTH(17)) u_abs(.lhs(17'd0),.rhs(offset_q),.result(negative));
    wire [15:0] amplitude = offset_q[16] ? negative[15:0] : offset_q[15:0];

    // Register the two sides of 20*slope < 3*maximum before comparison.
    reg [17:0] current_slope, maximum;
    reg [22:0] scaled_slope, scaled_peak;
    wire [7:0] ahead, behind;
    adder #(.WIDTH(8)) u_right(.lhs(peak_position),.rhs({2'b0,distance}),.result(ahead));
    subtractor #(.WIDTH(8)) u_left(.lhs(peak_position),.rhs({2'b0,distance}),.result(behind));

    always @(posedge clk) begin
        if (write_sample) raw_history[n[8:0]] <= raw;
        if (state==LOAD) begin
            sample_q <= raw_history[addr];
            sample_index <= cursor;
        end
        if (valid_q) window_samples[sample_index] <= sample_q;
        // At end index j, four adjacent differences belong to center j-3.
        if (slope_valid && end_index>=4) slopes[end_index-3] <= sum_four;
        if (state==READ_PEAK) peak_sample <= window_samples[cursor];
        if (state==FETCH) current_slope <= slopes[slope_address];
    end

    always @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            valid_q <= 0;
            slope_valid <= 0;
        end else begin
            valid_q <= state==LOAD;
            slope_valid <= valid_q || state==BASE;
            if (valid_q) begin
                previous <= sample_q;
                if (sample_index==0) first_sample <= sample_q;
                if (sample_index==160) baseline <= baseline_sum[16:1];
                if (sample_q>=32767 || sample_q<=-32767) clipped <= 1;
                old3 <= old2;
                old2 <= old1;
                old1 <= newest;
                newest <= sample_index==0 ? 16'd0 : magnitude;
                end_index <= sample_index;
            end
            case (state)
                IDLE: if (start) begin
                    window_start <= first_index;
                    addr <= first_index[8:0];
                    cursor <= 0;
                    clipped <= 0;
                    state <= LOAD;
                end
                LOAD: begin
                    addr <= addr+1'b1;
                    if (cursor==160) state <= PAD;
                    else cursor <= cursor+1'b1;
                end
                PAD: state <= BASE;
                BASE: begin
                    // A zero difference beyond index 160 completes slope[158].
                    old3 <= old2;
                    old2 <= old1;
                    old1 <= newest;
                    newest <= 0;
                    end_index <= 161;
                    cursor <= 58;
                    state <= READ_PEAK;
                end
                READ_PEAK: state <= OFFSET;
                OFFSET: begin
                    offset_q <= offset;
                    state <= REFINE;
                end
                REFINE: begin
                    if (cursor==58 || amplitude>best) begin
                        peak_position <= cursor;
                        best <= amplitude;
                    end
                    if (cursor==102) begin
                        scan_right <= 0;
                        bounding <= 0;
                        distance <= 0;
                        state <= ADDRESS;
                    end else begin
                        cursor <= cursor+1'b1;
                        state <= READ_PEAK;
                    end
                end
                ADDRESS: begin
                    slope_address <= scan_right ? ahead : behind;
                    state <= FETCH;
                end
                FETCH: state <= SCALE;
                SCALE: begin
                    scaled_slope <= {1'b0,current_slope,4'b0}+{3'b0,current_slope,2'b0};
                    scaled_peak <= {4'b0,maximum,1'b0}+{5'b0,maximum};
                    state <= DECIDE;
                end
                DECIDE: begin
                    state <= ADDRESS;
                    if (!bounding) begin
                        if (distance==0 || current_slope>maximum) begin
                            maximum <= current_slope;
                            slope_peak <= distance;
                        end
                        if (distance==19) begin
                            bounding <= 1;
                            quiet_count <= 0;
                            distance <= current_slope>maximum ? distance : slope_peak;
                        end else distance <= distance+1'b1;
                    end else if ((scaled_slope<scaled_peak && quiet_count==4) || distance==56) begin
                        if (!scan_right) begin
                            left_edge <= (scaled_slope<scaled_peak && quiet_count==4)
                                         ? slope_address+8'd4 : 0;
                            scan_right <= 1;
                            distance <= 0;
                            bounding <= 0;
                        end else begin
                            right_edge <= (scaled_slope<scaled_peak && quiet_count==4)
                                          ? slope_address-8'd4 : 0;
                            state <= FINISH;
                        end
                    end else begin
                        quiet_count <= scaled_slope<scaled_peak ? quiet_count+1'b1 : 0;
                        distance <= distance+1'b1;
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
`default_nettype wire
