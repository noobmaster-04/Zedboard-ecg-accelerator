`default_nettype none
`timescale 1ns / 1ps
module tb_history_audit;
    reg clk = 0, rst = 1;
    integer i;
    always #5 clk = ~clk;
    initial #7000000 $fatal(1, "timeout");
    reg [15:0] raw[0:4095];
    reg [115:0] beats[0:12];
    reg [113:0] refdata[0:4095];
    reg in_valid = 0, out_ready = 0;
    reg [15:0] x;
    reg [41:0] e;
    wire [31:0] c, r, rr;
    wire [15:0] w;
    wire [ 2:0] l;
    wire ir, out_valid;
    integer n = 0, t = 0, b = 0;
    reg take;

    wire [31:0] sample_index, peak_index, refined_index, history_count;
    wire [35:0] rr_sum;
    wire [15:0] refined_width;
    wire refine_start, refine_done, beat_commit;
    module_4 u_detector (
        .clk(clk),
        .rst(rst),
        .in_valid(in_valid),
        .out_ready(out_ready),
        .energy(e),
        .sum(rr_sum),
        .used(history_count),
        .refined(refined_index),
        .span(refined_width),
        .done(refine_done),
        .in_ready(ir),
        .start(refine_start),
        .commit(beat_commit),
        .out_valid(out_valid),
        .n(sample_index),
        .idx(peak_index),
        .candidate(c),
        .rpeak(r),
        .width(w)
    );
    module_5 u_features (
        .clk(clk),
        .rst(rst),
        .start(refine_start),
        .commit(beat_commit),
        .write_sample(in_valid && ir),
        .raw(x),
        .n(sample_index),
        .idx(peak_index),
        .rpeak(r),
        .width(w),
        .done(refine_done),
        .refined(refined_index),
        .rr(rr),
        .used(history_count),
        .span(refined_width),
        .label(l),
        .sum(rr_sum)
    );
    integer cycle=0, first=0, queries=0, reads=0, stalls=0, longest=0, run=0;
    integer accepted=0, original_index=0, k;
    reg active=0, held=0;
    reg [114:0] prior;
    reg [15:0] shadow[0:4095];
    always @(posedge clk) begin
        cycle=cycle+1;
        if (rst) begin
            accepted=0;
            active=0;
            held=0;
        end else begin
            if (sample_index !== accepted) $fatal(1,"Unexpected history pointer");
            if (held && (!out_valid || {c,r,rr,w,l} !== prior)) $fatal(1,"Event changed");
            held=out_valid && !out_ready;
            prior={c,r,rr,w,l};
            if (held) begin
                stalls=stalls+1;
                run=run+1;
                if(run>longest) longest=run;
            end else run=0;
            if (in_valid && ir) begin
                shadow[accepted]=x;
                accepted=accepted+1;
            end
            if (refine_start && !active) begin
                active=1;
                first=cycle;
                original_index=peak_index;
                if (accepted!=peak_index+2) $fatal(1,"Lookahead mismatch");
            end
            if (active) begin
                if (ir || peak_index!==original_index) $fatal(1,"Changed during refinement");
                if (u_features.locate.state==2) begin
                    k=original_index-231+u_features.locate.cursor;
                    if (accepted-k>512 || k>=accepted) $fatal(1,"History range");
                    if (u_features.locate.addr!==k[8:0] ||
                        u_features.locate.raw_history[k[8:0]]!==shadow[k]) $fatal(1,"History mismatch");
                    reads=reads+1;
                end
                if (refine_done) begin
                    if (cycle-first>915) $fatal(1,"Excess latency");
                    $display("REFINE candidate=%0d cycles=%0d",original_index,cycle-first);
                    queries=queries+1;
                    active=0;
                end
            end
        end
    end
    initial begin
        // Leave the configuration reset interval before applying stimuli.
        repeat (15) @(negedge clk);
        rst = 0;
        $readmemh("raw.mem", raw);
        $readmemh("beats.mem", beats);
        $readmemh("stages.mem", refdata);
        for (i = 0; i < 25000; i = i + 1) begin
            out_ready = i % 4 == 1 && !(i>=1200 && i<3200);
            if (!in_valid && n < 4096 && i % 7 != 2) begin
                in_valid = 1;
                x = raw[n];
                e = refdata[n][41:0];
            end
            @(posedge clk);
            take = in_valid && ir;

            if (out_valid && out_ready) begin
                if (b >= 13 || {c, r, rr, w, 1'b0, l} !== beats[b]) $fatal(1, "event %d", b);
                b = b + 1;
            end
            @(negedge clk);
            if (take) begin
                in_valid = 0;
                n = n + 1;
            end
        end
        if (n != 4096 || t != 0 || b != 13) $fatal(1, "counts %d %d %d", n, t, b);
        // Establish eight RR intervals, then save a subthreshold beat at 1700.
        // The strong peak at 1800 must release 1700 first and then replay 1800.
        rst = 1;
        in_valid = 0;
        repeat (3) @(negedge clk);
        rst = 0;
        n = 0;
        b = 0;
        for (i = 0; i < 18000; i = i + 1) begin
            out_ready = (i % 5 == 1);
            in_valid = n < 1850;
            x = 0;
            e = 0;
            if (n == 50 || (n >= 800 && n <= 1800 && n % 100 == 0))
                e = (n == 1700) ? 180 : 1000;
            @(posedge clk);
            take = in_valid && ir;
            if (out_valid && out_ready) begin
                if (c !== 800 + 100*b) $fatal(1, "Search-back order at event %0d", b);
                if (c == 1700 && n != 1802) $fatal(1, "Unexpected search-back timestamp");
                b = b + 1;
            end
            @(negedge clk);
            if (take) n = n + 1;
        end
        if (n != 1850 || b != 11) $fatal(1, "Search-back count mismatch");
        if (longest < 512 || active || reads != 161*queries) $fatal(1,"Coverage");
        $display("PASS refinements=%0d reads=%0d stalled=%0d longest=%0d",queries,reads,stalls,longest);

        $finish;
    end
endmodule
`default_nettype wire
