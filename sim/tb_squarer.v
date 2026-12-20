`default_nettype none
`timescale 1ns / 1ps
module tb_squarer;
    reg clk = 0, rst = 1;
    integer i;
    always #5 clk = ~clk;
    initial #7000000 $fatal(1, "timeout");
    reg signed [17:0] d;
    wire [35:0] sq;
    reg signed [63:0] v;
    squarer dut (
        .d (d),
        .sq(sq)
    );
    initial begin
        // Leave the configuration reset interval before applying stimuli.
        repeat (15) @(negedge clk);
        rst = 0;
        for (i = -131072; i < 131072; i = i + 1) begin
            d = i;
            v = i;
            v = v * v;
            #1;
            if (sq !== v[35:0]) $fatal(1, "square %d", i);
        end
        $display("PASS squarer");
        $finish;
    end
endmodule
`default_nettype wire
