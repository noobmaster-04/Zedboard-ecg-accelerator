`default_nettype none
`timescale 1ns / 1ps
module tb_fir;
    localparam W = 16, O = 17, VECTORS = "fir.dat";
    localparam N = 4096;
    reg clk = 0, rst = 1, in_valid = 0, out_ready = 0;
    reg signed  [W-1:0] din = 0;
    wire signed [O-1:0] dout;
    wire in_ready, out_valid;
    integer fd, i, tx = 0, rx = 0, cycles = 0, stalls = 0, src[0:N-1], gold[0:N-1], a, b;
    reg [31:0] rng = 32'h28acbf42;
    reg held = 0, accepted;
    reg signed [O-1:0] previous;
    always #5 clk = ~clk;
    initial begin
        fd = $fopen(VECTORS, "r");
        if (!fd) $fatal(1, "Cannot open vectors");
        for (i = 0; i < N; i = i + 1) begin
            if ($fscanf(fd, "%d %d", a, b) != 2) $fatal(1, "Invalid vector");
            src[i]  = a;
            gold[i] = b;
        end
        $fclose(fd);
        // Leave the configuration reset interval before applying stimuli.
        repeat (15) @(negedge clk);
        // Abort an active multiply. A stale output after reset must fail the scoreboard.
        rst = 0;
        in_valid = 1;
        din = -12345;
        repeat (5) @(negedge clk);
        in_valid = 0;
        rst = 1;
        repeat (2) @(negedge clk);
        if (out_valid !== 0) $fatal(1, "reset");
        rst = 0;
        while (rx < N) begin
            rng = {rng[30:0], rng[31] ^ rng[21] ^ rng[1] ^ rng[0]};
            out_ready = rng[2] && rng[5];
            if (!in_valid && tx < N && rng[7]) begin
                in_valid = 1;
                din = src[tx];
            end
            @(posedge clk);
            accepted = in_valid && in_ready;
            if (held && (out_valid !== 1 || dout !== previous))
                $fatal(1, "unstable stalled output");
            held = out_valid && !out_ready;
            previous = dout;
            if (held) stalls = stalls + 1;
            if (out_valid && out_ready) begin
                if (rx >= tx || $signed(dout) !== gold[rx])
                    $fatal(1, "sample %d expected %d got %d", rx, gold[rx], dout);
                rx = rx + 1;
            end
            if (accepted) tx = tx + 1;
            cycles = cycles + 1;
            if (cycles > 300000) $fatal(1, "timeout");
            @(negedge clk);
            if (accepted) in_valid = 0;
        end
        out_ready = 1;
        repeat (64) begin
            @(posedge clk);
            if (out_valid !== 0) $fatal(1, "extra output");
        end
        if (tx != N || stalls == 0) $fatal(1, "incomplete test");
        $display("PASS %s accepted=%0d checked=%0d stalled_cycles=%0d", VECTORS, tx, rx, stalls);
        $finish;
    end
    fir #(
        .N(5),
        .W(16),
        .LANES(2),
        .FILE("symmetric.mem")
    ) dut (
        .clk(clk),
        .rst(rst),
        .in_valid(in_valid),
        .out_ready(out_ready),
        .din(din),
        .in_ready(in_ready),
        .out_valid(out_valid),
        .dout(dout)
    );
`ifdef WAVES
    initial begin
        $dumpfile("fir.vcd");
        $dumpvars(0, clk, rst, in_valid, in_ready, din, out_valid, out_ready, dout, tx, rx);
        #80000;
        $dumpoff;
    end
`endif
endmodule

`default_nettype wire
