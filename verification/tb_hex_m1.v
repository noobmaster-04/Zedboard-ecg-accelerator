`default_nettype none
`timescale 1ns / 1ps
module tb_hex_m1;
    localparam W = 16, O = 18, VECTORS = "M1";
    localparam N = 4096;
    reg clk = 0, rst = 1, in_valid = 0, out_ready = 0;
    reg signed  [W-1:0] din = 0;
    wire signed [O-1:0] dout;
    wire in_ready, out_valid;
    integer fd, i, tx = 0, rx = 0, cycles = 0, stalls = 0;
    reg signed [15:0] src[0:N-1];
    reg signed [17:0] gold[0:N-1];
    reg [31:0] rng = 32'h28acbf42;
    reg held = 0, accepted;
    reg signed [O-1:0] previous;
   
 // Keep each comparison visible until the next checked output.
 reg [31:0] check_row = 0;
 reg [63:0] python_value = 0, rtl_value = 0;
 reg [31:0] checks = 0;
 reg passed = 0;
 task compare_value;
   input [31:0] row;
   input [63:0] golden, observed;
   input show;
   begin
     check_row = row;
     python_value = golden;
     rtl_value = observed;
     if ((^golden === 1'bx) || observed !== golden)
       $fatal(1,"Mismatch at row %0d golden=%h RTL=%h",row,golden,observed);
     checks = checks + 1;
     if (show)
       $display("MATCH M%0d row=%0d Python=%0h RTL=%0h time=%0t",1,row,golden,observed,$time);
   end
 endtask
 always #5 clk = ~clk;
    integer actual;
 initial begin
  actual=$fopen("m1_actual.hex","w");
  if(!actual) $fatal(1,"Cannot open actual file");
        $readmemh("ecg_m1_input.mem",src);
        $readmemh("ecg_m1_expected.mem",gold);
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
                compare_value(rx,{gold[rx]},{dout},rx==840 || rx==848 || rx==856);
   $fdisplay(actual,"%h",dout);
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
        if(checks!=4096) $fatal(1,"Word count");
  $fclose(actual);
  $display("PASS %s accepted=%0d checked=%0d cycles=%0d stalled_cycles=%0d", VECTORS, tx, rx, cycles, stalls);
        passed = 1;
  #10;
  $finish;
    end
    module_1 dut (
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
        $dumpfile("module_1.vcd");
        $dumpvars(0, clk, rst, in_valid, in_ready, din, out_valid, out_ready, dout, tx, rx);
        #80000;
        $dumpoff;
    end
`endif
endmodule

`default_nettype wire
