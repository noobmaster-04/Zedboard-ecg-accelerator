`default_nettype none
`timescale 1ns / 1ps
module tb_module_2;
    reg clk = 0, rst = 1;
    integer i;
    always #5 clk = ~clk;
    initial #7000000 $fatal(1, "timeout");
    reg signed [17:0] hp;
    reg en = 0;
    wire sq_valid;
    reg expected_valid = 0;
    reg [35:0] expected_sq;
    wire signed [17:0] d;
    integer x1, x2, x3, x4, refd;
    reg signed [63:0] wide;
    wire [35:0] sq;
    module_2 dut (
        .clk(clk),
        .rst(rst),
        .en (en),
        .hp (hp),
        .d  (d),
        .sq (sq),
        .sq_valid(sq_valid)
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
            if (sq_valid !== expected_valid) $fatal(1, "valid %d", i);
            if (expected_valid && sq !== expected_sq) $fatal(1, "square %d", i);
            expected_valid = en;
            expected_sq = wide[35:0];
        end
        en = 0;
        @(negedge clk);
        if (sq_valid !== expected_valid || (expected_valid && sq !== expected_sq))
            $fatal(1, "pipeline drain");
        en = 1;
        @(negedge clk);
        rst = 1;
        en = 0;
        @(negedge clk);
        rst = 0;
        if (sq_valid !== 0) $fatal(1, "reset flush");
        @(negedge clk);
        if (sq_valid !== 0) $fatal(1, "stale square");
        $display("PASS module_2");
        $finish;
    end
endmodule
`default_nettype wire
