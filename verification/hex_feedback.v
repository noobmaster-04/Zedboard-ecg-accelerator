`timescale 1ns/1ps
// 4 = stub morphology and RR state, 5 = drive Python commands, 45 = real feedback.
module hex_feedback #(parameter MODE=45);
 reg clk=0,rst=1,send=0,go=0,publish=0,ack=0;
 reg signed [15:0] raw;
 reg [41:0] energy;
 reg [31:0] pos=0,which,expected_r,expected_rr,expected_used;
 reg [35:0] expected_sum,stub_sum=0;
 reg [31:0] stub_used=0;
 reg [15:0] expected_w;
 reg [3:0] expected_label;
 wire ready,start,commit,done,valid;
 wire [31:0] n,idx,c,r,rr,used,refined;
 wire [15:0] width,span;
 wire [35:0] sum;
 wire [2:0] label;
 reg [41:0] energies[0:4095];
 reg [15:0] samples[0:4095];
 reg [115:0] commands[0:8191];
 reg [151:0] responses[0:8191];
 reg [31:0] count[0:0];
 reg [31:0] cmd_r;
 reg [31:0] reply_r;
 reg [15:0] reply_w;
 reg [15:0] cmd_w;
 reg [3:0] tag_code;
 integer a4,a5,k,at,action,rc,cycles=0,beats=0,requests=0;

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
       $display("MATCH M%0d row=%0d Python=%0h RTL=%0h time=%0t",MODE,row,golden,observed,$time);
   end
 endtask
 always #5 clk=~clk;
 always @(posedge clk) if(!rst) cycles<=cycles+1;
 initial #5000000 $fatal(1,"timeout");
 generate
 if(MODE!=5) begin: detector
  module_4 m4(.clk(clk),.rst(rst),.in_valid(send),.out_ready(ack),.energy(energy),
   .sum(MODE==4?stub_sum:sum),.used(MODE==4?stub_used:used),
   .refined(MODE==4?reply_r:refined),.span(MODE==4?reply_w:span),
   .done(MODE==4?go:done),.in_ready(ready),.start(start),.commit(commit),
   .out_valid(valid),.n(n),.idx(idx),.candidate(c),.rpeak(r),.width(width));
 end
 if(MODE!=4) begin: features
  module_5 m5(.clk(clk),.rst(rst),.start(MODE==5?go:start),.commit(MODE==5?publish:commit),
   .write_sample(send),.raw(raw),.n(MODE==5?pos:n),.idx(MODE==5?which:idx),
   .rpeak(MODE==5?cmd_r:r),.width(MODE==5?cmd_w:width),
   .done(done),.refined(refined),.span(span),.rr(rr),.used(used),.sum(sum),.label(label));
 end
 endgenerate
 task feed;
 begin
  if(MODE!=5) while(!ready) begin
   if(start || commit || valid) $fatal(1,"extra event %d",pos);
   @(negedge clk);
  end
  raw=samples[pos]; energy=energies[pos];
  send=1;
  @(negedge clk);
  send=0; pos=pos+1;
 end
 endtask
 initial begin
  $readmemh("ecg_m4_input.mem",energies);
  $readmemh("ecg_m5_input.mem",samples);
  $readmemh("ecg_count.mem",count);
  if(^count[0]===1'bx || count[0]!=26) $fatal(1,"Invalid trace count");
  if(MODE!=5) begin
   if(MODE==4) a4=$fopen("m4_actual.hex","w");
   else a4=$fopen("joined_m4_actual.hex","w");
   if(!a4) $fatal(1,"M4 file");
  end
  if(MODE!=4) begin
   if(MODE==5) a5=$fopen("m5_actual.hex","w");
   else a5=$fopen("joined_m5_actual.hex","w");
   if(!a5) $fatal(1,"M5 file");
  end
  if(count[0]!=0) begin
   if(MODE==5) $readmemh("ecg_m5_commands.mem",commands,0,count[0]-1);
   else $readmemh("ecg_m4_expected.mem",commands,0,count[0]-1);
   if(MODE==4) $readmemh("ecg_m4_feedback.mem",responses,0,count[0]-1);
   else $readmemh("ecg_m5_expected.mem",responses,0,count[0]-1);
  end
  repeat(15) @(negedge clk);
  rst=0;
  for(k=0;k<count[0];k=k+1) begin
    {at,tag_code,which,cmd_r,cmd_w}=commands[k];
    action=tag_code;
    {expected_r,expected_w,expected_rr,expected_label,expected_used,expected_sum}=responses[k];
    if(at>4096 || at<pos || (action!=1 && action!=2)) $fatal(1,"Bad transaction %d",k);
    while(pos<at) feed;
    if(action==1) begin
     if(MODE!=5) begin
      while(!start) @(negedge clk);

      if(k==0 || k==2 || k==4) $display("Candidate index %0d",idx);
      compare_value(k,which,idx,k==0 || k==2 || k==4);
      $fdisplay(a4,"%h",{n,4'd1,idx,48'd0});
      if(idx!==which || n!==pos) $fatal(1,"M4 request %d",pos);
     end
     reply_r=expected_r; reply_w=expected_w; go=1;
     if(MODE!=4) begin
      while(!done) @(negedge clk);


      if(k==0) $display("Refined index %0d width %0d",refined,span);
      compare_value(k,{expected_r,expected_w},{refined,span},k==0);
      $fdisplay(a5,"%h",{refined,span,104'd0});
      if(refined!==expected_r || span!==expected_w) $fatal(1,"M5 window %d",pos);
     end
     @(negedge clk);
     go=0; requests=requests+1;
    end else begin
     if(MODE!=5) begin
      while(!commit) @(negedge clk);

      compare_value(k,{cmd_r,cmd_w},{r,width},0);
      $fdisplay(a4,"%h",{n,4'd2,c,r,width});
      if(c!==which || r!==cmd_r || width!==cmd_w || n!==pos) $fatal(1,"commit %d",pos);
     end
     publish=1;
     @(negedge clk);
     publish=0; stub_used=expected_used; stub_sum=expected_sum;
     repeat(3) @(negedge clk);
     
     if(MODE==5 && (k==3 || k==21)) $display("RR %0d class %0d",rr,label);
     if(MODE!=4) compare_value(k,{expected_rr,expected_label},{rr,1'b0,label},k==3 || k==21);
      if(MODE!=4) $fdisplay(a5,"%h",{48'd0,rr,1'b0,label,used,sum});
     if(MODE!=4 && (rr!==expected_rr || label!==expected_label || used!==expected_used || sum!==expected_sum))
       $fatal(1,"M5 feedback at %d",pos);
     if(MODE!=5) begin
      repeat(4) begin
       if(valid!==1 || c!==which || r!==cmd_r || width!==cmd_w) $fatal(1,"hold %d",pos);
       @(negedge clk);
      end
      ack=1; @(negedge clk); ack=0;
     end
     beats=beats+1;
    end
  end
  while(pos<4096) feed;
  repeat(20) begin
   if(MODE!=5 && (start || valid || commit)) $fatal(1,"extra output");
   @(negedge clk);
  end
  if(MODE!=5) $fclose(a4);
  if(MODE!=4) $fclose(a5);
  if(checks!=26 || beats!=13 || requests!=13 || beats+requests!=count[0]) $fatal(1,"counts");
  $display("PASS M%0d samples=%0d requests=%0d beats=%0d cycles=%0d",MODE,pos,requests,beats,cycles);
  passed = 1;
  #10;
  $finish;
 end
endmodule
