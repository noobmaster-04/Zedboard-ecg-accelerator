`default_nettype none
`timescale 1ns / 1ps
module tb_module_3;
    reg clk = 0, rst = 1;
    integer i;
    always #5 clk = ~clk;
    initial #7000000 $fatal(1, "timeout");
    reg en;
    reg [35:0] sq, taps[0:53];
    integer k;
    reg [41:0] total;
    wire [41:0] energy;
    module_3 dut (
        .clk(clk),
        .rst(rst),
        .en(en),
        .sq(sq),
        .energy(energy)
    );
    initial begin
        // Leave the configuration reset interval before applying stimuli.
        repeat (15) @(negedge clk);
        rst = 0;
        for (k = 0; k < 54; k = k + 1) taps[k] = 0;
        for (i = 0; i < 512; i = i + 1) begin
            en = (i % 9) != 0;
            sq = {$random, $random};
            if (i < 80) sq = 36'hfffffffff;
            if (en) begin
                for (k = 53; k > 0; k = k - 1) taps[k] = taps[k-1];
                taps[0] = sq;
            end
            @(negedge clk);
            total = 0;
            for (k = 0; k < 54; k = k + 1) total = total + taps[k];
            if (total !== energy) $fatal(1, "window %d", i);
        end
        $display("PASS module_3");
        $finish;
    end
endmodule
`default_nettype wire
