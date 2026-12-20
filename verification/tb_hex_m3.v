`timescale 1ns/1ps
module tb_hex_m3;
 reg clk=0,rst=1,en=0;
 reg [35:0] sq;
 reg [41:0] ref_e;
 wire [41:0] energy;
 integer fd,i;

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
       $display("MATCH M%0d row=%0d Python=%0h RTL=%0h time=%0t",3,row,golden,observed,$time);
   end
 endtask
 always #5 clk=~clk;
 module_3 dut(.clk(clk),.rst(rst),.sq(sq),.en(en),.energy(energy));
 reg [35:0] stimulus[0:4095];
 reg [41:0] expected[0:4095];
 reg [17:0] captured_d;
 integer actual;
 initial begin
  actual=$fopen("m3_actual.hex","w");
  if(!actual) $fatal(1,"Cannot open actual file");
  $readmemh("ecg_m3_input.mem",stimulus);
  $readmemh("ecg_m3_expected.mem",expected);
  repeat(15) @(negedge clk);
  rst=0;
  for(i=0;i<4096;i=i+1) begin
   sq=stimulus[i]; ref_e=expected[i];
   en=1;
   @(negedge clk);

   compare_value(i,ref_e,energy,i==840 || i==848 || i==856);
   $fdisplay(actual,"%h",energy);
   if(energy!==ref_e) $fatal(1,"energy %d",i);
  end
  if(checks!=4096) $fatal(1,"Word count");
  $fclose(actual);
  $display("PASS M3 samples=%0d cycles=%0d",i,i);
  passed = 1;
  #10;
  $finish;
 end
endmodule
