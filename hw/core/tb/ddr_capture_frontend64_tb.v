`timescale 1ns/1ps
module ddr_capture_frontend64_tb;
reg clk=0,rst=1,arm=0,stop=0,valid=0,ready=1;
always #2.5 clk=~clk;
reg [63:0] sample_in=0,mask=64'h8000000000000000,value=0;
reg [31:0] depth=6,pre=0;
reg [2:0] mode=0;
wire armed,triggered,done,overflow,out_valid;
wire [31:0] retained;
wire [131:0] out_data;
integer words=0,samples=0,last_count=0;
reg [127:0] captured[0:2];

ddr_capture_frontend #(.SAMPLE_WIDTH(64)) dut(
 .clk(clk),.rst(rst),.arm(arm),.stop(stop),.sample_in(sample_in),
 .sample_valid(valid),.trigger_mask(mask),.trigger_value(value),
 .trigger_mode(mode),.capture_depth(depth),.pretrigger_count(pre),
 .armed(armed),.triggered(triggered),.done(done),.overflow(overflow),
 .retained_samples(retained),.packed_data(out_data),
 .packed_valid(out_valid),.packed_ready(ready));

always @(posedge clk) if(out_valid&&ready) begin
 captured[words]<=out_data[127:0];
 words<=words+1;
 samples<=samples+out_data[130:128];
 if(out_data[131])last_count<=last_count+1;
end

integer i;
task send;
 input [63:0] value_in;
 begin
  sample_in<=value_in;valid<=1;@(posedge clk);valid<=0;@(posedge clk);
 end
endtask

initial begin
 repeat(4)@(posedge clk);rst<=0;arm<=1;@(posedge clk);arm<=0;
 for(i=0;i<6;i=i+1)
  send(64'h8000000000000000|i);
 wait(done);repeat(4)@(posedge clk);
 if(!triggered||overflow||retained!==6||samples!==6||words!==3||
    last_count!==1)
  $fatal(1,"status trig=%d ov=%d retained=%d samples=%d words=%d last=%d",
         triggered,overflow,retained,samples,words,last_count);
 if(captured[0]!=={64'h8000000000000001,64'h8000000000000000} ||
    captured[2]!=={64'h8000000000000005,64'h8000000000000004})
  $fatal(1,"packed order %h %h",captured[0],captured[2]);
 $display("A7LA_DDR_FRONTEND64_TB_OK");$finish;
end
initial begin #20000;$fatal(1,"timeout");end
endmodule
