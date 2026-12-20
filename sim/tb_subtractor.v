`timescale 1ns / 1ps
`default_nettype none
module tb_subtractor;
    reg [7:0] a, b;
    wire [7:0] actual;
    integer i, j;
    reg [7:0] expected;
    subtractor #(
        .WIDTH(8)
    ) dut (
        .lhs(a),
        .rhs(b),
        .result(actual)
    );
    initial begin
        for (i = 0; i < 256; i = i + 1) begin
            for (j = 0; j < 256; j = j + 1) begin
                a = i;
                b = j;
                expected = i - j;
                #1;
                if (actual !== expected) $fatal(1, "subtractor failure at %d %d", i, j);
            end
        end
        $display("PASS subtractor 65536 pairs");
        $finish;
    end
endmodule
`default_nettype wire
