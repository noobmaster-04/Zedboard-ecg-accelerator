`default_nettype none
`timescale 1ns / 1ps
// Conservative wrapper: one outstanding sample; preserve history across TLAST.
module ecg_accelerator_top (
    (* X_INTERFACE_INFO="xilinx.com:signal:clock:1.0 aclk CLK",X_INTERFACE_PARAMETER="ASSOCIATED_BUSIF S_AXIS:M_AXIS, ASSOCIATED_RESET aresetn, FREQ_HZ 100000000" *)
    input wire aclk,
    (* X_INTERFACE_INFO="xilinx.com:signal:reset:1.0 aresetn RST",X_INTERFACE_PARAMETER="POLARITY ACTIVE_LOW" *)
    input wire aresetn,
    (* X_INTERFACE_INFO="xilinx.com:interface:axis:1.0 S_AXIS TDATA" *)
    input wire [31:0] s_axis_tdata,
    (* X_INTERFACE_INFO="xilinx.com:interface:axis:1.0 S_AXIS TVALID" *)
    input wire s_axis_tvalid,
    (* X_INTERFACE_INFO="xilinx.com:interface:axis:1.0 S_AXIS TLAST" *)
    input wire s_axis_tlast,
    (* X_INTERFACE_INFO="xilinx.com:interface:axis:1.0 S_AXIS TREADY" *)
    output wire s_axis_tready,
    (* X_INTERFACE_INFO="xilinx.com:interface:axis:1.0 M_AXIS TDATA" *)
    output wire [31:0] m_axis_tdata,
    (* X_INTERFACE_INFO="xilinx.com:interface:axis:1.0 M_AXIS TVALID" *)
    output wire m_axis_tvalid,
    (* X_INTERFACE_INFO="xilinx.com:interface:axis:1.0 M_AXIS TLAST" *)
    output wire m_axis_tlast,
    (* X_INTERFACE_INFO="xilinx.com:interface:axis:1.0 M_AXIS TREADY" *)
    input wire m_axis_tready,
    (* X_INTERFACE_INFO="xilinx.com:interface:axis:1.0 M_AXIS TKEEP" *)
    output wire [3:0] m_axis_tkeep,
    output reg busy,
    output reg done
);
    // Keep the payload and trailer states contiguous for the valid decoder.
    localparam [3:0] READ = 0, WAIT_SAMPLE = 1, TRACE = 2, CHECK = 3,
                     EVENT = 4, INDEX = 5, INTERVAL = 6, ENDTAG = 7, LOW = 8, HIGH = 9;
    reg [3:0] state;
    reg end_of_block;
    reg [63:0] cycles;
    reg [17:0] sample;
    wire filter_ready, event_valid, detector_ready, trace_valid;
    wire [31:0] candidate_index, r_position, rr;
    wire [15:0] width;
    wire [2:0] label;
    wire signed [17:0] filtered;
    assign s_axis_tready = aresetn && state == READ && filter_ready;
    assign m_axis_tvalid = aresetn && (state == TRACE || state >= EVENT);
    assign m_axis_tlast  = aresetn && state == HIGH;
    assign m_axis_tkeep  = 4'hf;
    wire output_transfer = m_axis_tvalid && m_axis_tready;

    // One sample in flight. Preserve its raw value until integrated energy is valid.
    wire reset = !aresetn;
    wire accept = s_axis_tvalid && s_axis_tready;
    reg signed [15:0] raw_sample;
    wire filter_valid, square_valid;
    wire signed [17:0] bandpass, derivative_data;
    wire [35:0] squared;
    wire [41:0] energy;
    reg energy_valid;
    reg signed [17:0] aligned_trace;
    assign filtered = aligned_trace;
    assign trace_valid = energy_valid && detector_ready;
    always @(posedge aclk) begin
        if (reset) begin
            energy_valid <= 0;
            raw_sample <= 0;
            aligned_trace <= 0;
        end else begin
            if (accept) raw_sample <= s_axis_tdata[15:0];
            if (trace_valid) energy_valid <= 0;
            // Only one sample is in flight, so the trace stays stable through M2.
            if (filter_valid) aligned_trace <= bandpass;
            if (square_valid) energy_valid <= 1;
        end
    end
    module_1 u_conditioning (
        .clk(aclk),
        .rst(reset),
        .in_valid(accept),
        .out_ready(1'b1),
        .din(s_axis_tdata[15:0]),
        .in_ready(filter_ready),
        .out_valid(filter_valid),
        .dout(bandpass)
    );
    module_2 u_enhancement (
        .clk(aclk),
        .rst(reset),
        .en (filter_valid),
        .hp (bandpass),
        .d  (derivative_data),
        .sq (squared),
        .sq_valid(square_valid)
    );
    module_3 u_integration (
        .clk(aclk),
        .rst(reset),
        .en(square_valid),
        .sq(squared),
        .energy(energy)
    );

    wire [31:0] sample_index, peak_index, refined_index, history_count;
    wire [35:0] rr_sum;
    wire [15:0] refined_width;
    wire refine_start, refine_done, beat_commit;
    module_4 u_detector (
        .clk(aclk),
        .rst(reset),
        .in_valid(energy_valid),
        .out_ready(state == INTERVAL && output_transfer),
        .energy(energy),
        .sum(rr_sum),
        .used(history_count),
        .refined(refined_index),
        .span(refined_width),
        .done(refine_done),
        .in_ready(detector_ready),
        .start(refine_start),
        .commit(beat_commit),
        .out_valid(event_valid),
        .n(sample_index),
        .idx(peak_index),
        .candidate(candidate_index),
        .rpeak(r_position),
        .width(width)
    );
    module_5 u_features (
        .clk(aclk),
        .rst(reset),
        .start(refine_start),
        .commit(beat_commit),
        .write_sample(energy_valid && detector_ready),
        .raw(raw_sample),
        .n(sample_index),
        .idx(peak_index),
        .rpeak(r_position),
        .width(width),
        .done(refine_done),
        .refined(refined_index),
        .rr(rr),
        .used(history_count),
        .span(refined_width),
        .label(label),
        .sum(rr_sum)
    );

    // Packet format is local to the transport controller.
    reg [31:0] output_word;
    assign m_axis_tdata = output_word;
    always @* begin
        case (state)
            TRACE: output_word = {14'd0, sample};
            EVENT: output_word = {8'h80, 5'd0, label, width};
            INDEX: output_word = r_position;
            INTERVAL: output_word = rr;
            ENDTAG: output_word = 32'hff000000;
            LOW: output_word = cycles[31:0];
            HIGH: output_word = cycles[63:32];
            default: output_word = 0;
        endcase
    end
    always @(posedge aclk) begin
        if (!aresetn) begin
            state <= READ;
            end_of_block <= 0;
            cycles <= 0;
            busy <= 0;
            done <= 0;
            sample <= 0;
        end else begin
            done <= 0;
            if (busy && state < ENDTAG) cycles <= cycles + 1;
            case (state)
                READ:
                if (s_axis_tvalid && s_axis_tready) begin
                    end_of_block <= s_axis_tlast;
                    state <= WAIT_SAMPLE;
                    if (!busy) cycles <= 1;
                    busy <= 1;
                end
                WAIT_SAMPLE:
                if (trace_valid) begin
                    sample <= filtered;
                    state  <= TRACE;
                end
                TRACE: if (output_transfer) state <= CHECK;
                CHECK:
                if (event_valid) state <= EVENT;
                else if (detector_ready) state <= end_of_block ? ENDTAG : READ;
                EVENT: if (output_transfer) state <= INDEX;
                INDEX: if (output_transfer) state <= INTERVAL;
                INTERVAL: if (output_transfer) state <= CHECK;
                ENDTAG: if (output_transfer) state <= LOW;
                LOW: if (output_transfer) state <= HIGH;
                HIGH:
                if (output_transfer) begin
                    state <= READ;
                    busy  <= 0;
                    done  <= 1;
                end
                default: state <= READ;
            endcase
        end
    end
endmodule

`default_nettype wire
