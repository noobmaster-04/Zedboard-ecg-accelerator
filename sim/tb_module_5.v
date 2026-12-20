`default_nettype none
`timescale 1ns / 1ps
module tb_module_5;
    reg clk = 0, rst = 1;
    integer i;
    always #5 clk = ~clk;
    initial #7000000 $fatal(1, "timeout");
    reg commit = 0;
    reg [31:0] r = 0;
    reg [15:0] w;
    wire [31:0] rr, used;
    wire [ 2:0] label;
    wire [35:0] sum;
    task beat;
        input integer gap, span, expected;
        begin
            r = r + gap;
            w = span;
            commit = 1;
            @(negedge clk);
            commit = 0;
            repeat (3) @(negedge clk);
            if (label !== expected[2:0] || rr !== (r == gap ? 0 : gap))
                $fatal(1, "beat %d class %d", r, label);
            @(negedge clk);
        end
    endtask
    module_5 dut (
        .clk(clk),
        .start(1'b0),
        .write_sample(1'b0),
        .raw(16'd0),
        .n(32'd0),
        .idx(32'd0),
        .done(),
        .refined(),
        .span(),
        .rst(rst),
        .commit(commit),
        .rpeak(r),
        .width(w),
        .rr(rr),
        .label(label),
        .sum(sum),
        .used(used)
    );
    initial begin
        repeat (15) @(negedge clk);
        rst = 0;
        repeat (10) beat(300, 30, 7);
        beat(300, 30, 0);
        beat(180, 50, 3);
        beat(420, 30, 0);
        beat(300, 0, 7);
        repeat (5) beat(450, 30, 0);
        repeat (5) beat(450, 30, 1);
        repeat (4) beat(180, 30, 1);
        repeat (4) beat(180, 30, 0);
        repeat (2) beat(180, 30, 2);
        // Equality at 75 percent stays outside the second PVC rule.
        rst = 1;
        repeat (2) @(negedge clk);
        rst = 0;
        r = 0;
        repeat (10) beat(300, 30, 7);
        beat(300, 30, 0);
        beat(225, 36, 0);
        beat(210, 36, 3);
        $display("PASS module_5");
        $finish;
    end
endmodule
`default_nettype wire
