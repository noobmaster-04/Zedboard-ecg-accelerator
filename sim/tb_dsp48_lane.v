`timescale 1ns / 1ps
module tb_dsp48_lane;
    reg clk = 0, rst = 1, en = 0;
    reg signed [17:0] a = 0, d = 0, b = 0;
    wire signed [47:0] p;
    always #5 clk = ~clk;
    dsp48_lane dut (
        .clk(clk),
        .rst(rst),
        .commit(en),
        .x(a),
        .y(d),
        .b(b),
        .p(p)
    );
    initial begin
        // Leave the configuration reset interval before applying stimuli.
        repeat (15) @(negedge clk);
        rst = 0;
        a   = -12;
        d   = 5;
        b   = -3;
        @(negedge clk);
        a = 9;
        d = 4;
        b = -2;
        repeat (2) @(negedge clk);
        en = 1;
        @(negedge clk);
        if (p !== 48'sd21) $fatal(1, "product");
        @(negedge clk);
        if (p !== -48'sd5) $fatal(1, "feedback");
        en = 0;
        @(negedge clk);
        if (p !== -48'sd5) $fatal(1, "hold");
        rst = 1;
        @(negedge clk);
        if (p !== 0) $fatal(1, "reset");
        $display("PASS DSP48E1 MAC pipeline feedback hold reset");
        $finish;
    end
endmodule
