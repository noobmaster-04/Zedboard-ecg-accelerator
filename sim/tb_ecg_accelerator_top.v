`default_nettype none
`timescale 1ns / 1ps
module tb_ecg_accelerator_top;
    reg clk = 0, rn = 0, in_valid = 0, out_ready = 0;
    reg [15:0] raw[0:4095];
    reg [31:0] expected[0:4143], din = 0;
    reg last = 0, held = 0, accepted;
    reg [32:0] stalled;
    reg [31:0] seed = 32'h41520abc;
    wire ir, out_valid, ol, busy, done;
    wire [ 3:0] keep;
    wire [31:0] data;
`ifdef RECORD_PACKETS
    integer packet_file;
    initial packet_file = $fopen("packets.hex", "w");
`endif
    integer i = 0, j = 0, t = 0, blocks = 0, stalls = 0;
    always #5 clk = ~clk;
    ecg_accelerator_top dut (
        .aclk(clk),
        .aresetn(rn),
        .s_axis_tdata(din),
        .s_axis_tvalid(in_valid),
        .s_axis_tlast(last),
        .s_axis_tready(ir),
        .m_axis_tdata(data),
        .m_axis_tkeep(keep),
        .m_axis_tvalid(out_valid),
        .m_axis_tlast(ol),
        .m_axis_tready(out_ready),
        .busy(busy),
        .done(done)
    );
    initial begin
        $readmemh("raw.mem", raw);
        $readmemh("expected.mem", expected);
        // Leave the configuration reset interval before applying stimuli.
        repeat (15) @(negedge clk);
        rn = 1;
        while (j < 4144) begin
            seed = {seed[30:0], seed[31] ^ seed[21] ^ seed[1] ^ seed[0]};
            out_ready = seed[4] && seed[8];
            if (!in_valid && i < 4096 && seed[2]) begin
                din = {16'b0, raw[i]};
                last = (i == 511 || i == 849 || i == 4095);
                in_valid = 1;
            end
            @(posedge clk);
            accepted = in_valid && ir;
            if (held && (!out_valid || {ol, data} !== stalled)) $fatal(1, "unstable output");
            held = out_valid && !out_ready;
            stalled = {ol, data};
            if (held) stalls = stalls + 1;
            if (out_valid && out_ready) begin
`ifdef RECORD_PACKETS
                $fdisplay(packet_file, "%08h", data);
`endif
                if (keep !== 15 || ol !== (expected[j] == 32'hf2000000)) $fatal(1, "framing %d", j);
                if (expected[j] == 32'hf1000000) begin
                    if (!data || (^data === 1'bx)) $fatal(1, "cycles");
                end else if (expected[j] == 32'hf2000000) begin
                    if (data !== 0) $fatal(1, "cycle high");
                    blocks = blocks + 1;
                end else if (data !== expected[j])
                    $fatal(1, "word %d got %h expected %h", j, data, expected[j]);
                j = j + 1;
            end
            t = t + 1;
            if (t > 600000) $fatal(1, "timeout");
            @(negedge clk);
            if (accepted) begin
                in_valid = 0;
                i = i + 1;
            end
        end
        if (i != 4096 || blocks != 3 || busy || !done) $fatal(1, "completion");
        $display("PASS samples=%d words=%d blocks=%d stalled_cycles=%d", i, j, blocks, stalls);
        $finish;
    end
endmodule

`default_nettype wire
