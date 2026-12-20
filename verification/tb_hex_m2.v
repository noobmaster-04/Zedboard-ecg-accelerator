`timescale 1ns/1ps
module tb_hex_m2;
 reg clk=0,rst=1,en=0;
 reg signed [17:0] hp,ref_d;
 reg [35:0] ref_sq;
 wire signed [17:0] d;
 wire [35:0] sq;
 wire valid;
 integer fd,i,cycles=0;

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
       $display("MATCH M%0d row=%0d Python=%0h RTL=%0h time=%0t",2,row,golden,observed,$time);
   end
 endtask
 always #5 clk=~clk;
 always @(posedge clk) if(!rst) cycles<=cycles+1;
 module_2 dut(.clk(clk),.rst(rst),.hp(hp),.en(en),.d(d),.sq(sq),.sq_valid(valid));
 reg [17:0] stimulus[0:4095];
 reg [53:0] expected[0:4095];
 reg [17:0] captured_d;
 integer actual;
 initial begin
  actual=$fopen("m2_actual.hex","w");
  if(!actual) $fatal(1,"Cannot open actual file");
  $readmemh("ecg_m2_input.mem",stimulus);
  $readmemh("ecg_m2_expected.mem",expected);
  repeat(15) @(negedge clk);
  rst=0;
  for(i=0;i<4096;i=i+1) begin
   hp=stimulus[i]; {ref_d,ref_sq}=expected[i];
   en=1;
   @(posedge clk);

   captured_d=d;
   if(d!==ref_d) $fatal(1,"derivative %d",i);
   @(negedge clk);
   en=0;
   if(valid!==0) $fatal(1,"early valid");
   @(negedge clk);

   if(i==840 || i==848 || i==856) $display("Derivative %0d square %0d",$signed(captured_d),sq);
   compare_value(i,expected[i],{captured_d,sq},i==840 || i==848 || i==856);
   $fdisplay(actual,"%h",{captured_d,sq});
   if(valid!==1 || sq!==ref_sq) $fatal(1,"square %d",i);
  end
  if(checks!=4096) $fatal(1,"Word count");
  $fclose(actual);
  $display("PASS M2 samples=%0d cycles=%0d",i,cycles);
  passed = 1;
  #10;
  $finish;
 end
endmodule
