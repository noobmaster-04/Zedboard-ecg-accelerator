`default_nettype none
`timescale 1ns / 1ps
module tb_derivative;
    reg clk = 0, rst = 1;
    integer i;
    always #5 clk = ~clk;
    initial #7000000 $fatal(1, "timeout");
    reg signed [17:0] hp;
    reg en;
    wire signed [17:0] d;
    integer x1, x2, x3, x4, refd;
    reg signed [63:0] wide;
    derivative dut (
        .clk(clk),
        .rst(rst),
        .en (en),
        .hp (hp),
        .d  (d)
    );
    initial begin
        // Leave the configuration reset interval before applying stimuli.
        repeat (15) @(negedge clk);
        rst = 0;
        x1  = 0;
        x2  = 0;
        x3  = 0;
        x4  = 0;
        for (i = 0; i < 1024; i = i + 1) begin
            en = (i % 7) != 3;
            hp = $random;
            if (i == 0) hp = -131072;
            if (i == 1) hp = 131071;
            #1;
            refd = ($signed(hp) + 2 * x1 - 2 * x3 - x4) >>> 3;
            wide = refd;
            wide = wide * wide;
            if (d !== refd[17:0]) $fatal(1, "derivative %d", i);

            if (en) begin
                x4 = x3;
                x3 = x2;
                x2 = x1;
                x1 = hp;
            end
            @(negedge clk);
        end
        $display("PASS derivative");
        $finish;
    end
endmodule
`default_nettype wire
