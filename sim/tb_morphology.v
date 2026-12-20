`default_nettype none
`timescale 1ns / 1ps
module tb_morphology;
    reg clk = 0, rst = 1;
    integer i;
    always #5 clk = ~clk;
    initial #7000000 $fatal(1, "timeout");
    reg [15:0] raw[0:4095];
    reg [115:0] beats[0:12];
    reg [113:0] refdata[0:4095];
    reg start = 0, wr = 0;
    reg [31:0] n = 0, idx;
    wire done;
    wire [31:0] refined;
    wire [15:0] width;
    morphology dut (
        .clk(clk),
        .rst(rst),
        .start(start),
        .write_sample(wr),
        .n(n),
        .idx(idx),
        .raw(raw[n]),
        .done(done),
        .refined(refined),
        .span(width)
    );
    initial begin
        // Leave the configuration reset interval before applying stimuli.
        repeat (15) @(negedge clk);
        rst = 0;
        $readmemh("raw.mem", raw);
        $readmemh("beats.mem", beats);
        $readmemh("stages.mem", refdata);
        for (i = 0; i < 13; i = i + 1) begin
            idx = beats[i][115:84];
            wr  = 1;
            while (n <= idx + 1) begin
                @(negedge clk);
                n = n + 1;
            end
            wr = 0;
            start = 1;
            @(negedge clk);
            start = 0;
            while (!done) @(negedge clk);
            if ({refined, width} !== {beats[i][83:52], beats[i][19:4]}) $fatal(1, "bounds %d", i);
            @(negedge clk);
        end
        $display("PASS morphology");
        $finish;
    end
endmodule
`default_nettype wire
