`timescale 1ns/1ps
module ddr_capture_frontend_tb;
reg clk=0,rst=1,arm=0,stop=0,valid=0,ready=1;
always #2.5 clk=~clk;
reg [31:0] sample_in=0,mask=1,value=0,depth=16,pre=4;
reg [2:0] mode=1;
wire armed,triggered,done,overflow,out_valid;
wire [31:0] retained;
wire [131:0] out_data;
ddr_capture_frontend dut(
 .clk(clk),.rst(rst),.arm(arm),.stop(stop),.sample_in(sample_in),
 .sample_valid(valid),.trigger_mask(mask),.trigger_value(value),
 .trigger_mode(mode),.capture_depth(depth),.pretrigger_count(pre),
 .armed(armed),.triggered(triggered),.done(done),.overflow(overflow),
 .retained_samples(retained),.packed_data(out_data),
 .packed_valid(out_valid),.packed_ready(ready));
integer words=0,samples=0,last_count=0,i;
always @(posedge clk) if(out_valid&&ready) begin
 words<=words+1;samples<=samples+out_data[130:128];
 if(out_data[131])last_count<=last_count+1;
end
task send;
 input[31:0]v;
 begin sample_in<=v;valid<=1;@(posedge clk);valid<=0;@(posedge clk);end
endtask
initial begin
 repeat(4)@(posedge clk);rst<=0;arm<=1;@(posedge clk);arm<=0;
 for(i=0;i<7;i=i+1)send(0);
 send(1);
 for(i=0;i<20&&armed;i=i+1)send(i[0]);
 wait(done);repeat(4)@(posedge clk);
 if(!triggered||overflow) $fatal(1,"bad status");
 if(retained!==16) $fatal(1,"retained %0d",retained);
 if(last_count!==1) $fatal(1,"last markers %0d",last_count);
 if(samples<16) $fatal(1,"packed samples %0d",samples);

 // Immediate capture with a non-multiple-of-four depth must flush a short
 // final beat with count=2.
 words=0;samples=0;last_count=0;mode=0;depth=10;pre=0;
 arm<=1;@(posedge clk);arm<=0;
 for(i=0;i<10;i=i+1)send(32'h100+i);
 wait(done);repeat(4)@(posedge clk);
 if(samples!==10||last_count!==1||out_data[130:128]!==2)
   $fatal(1,"short final beat samples=%0d last=%0d count=%0d",
          samples,last_count,out_data[130:128]);
 $display("A7LA_DDR_FRONTEND_TB_OK");$finish;
end
initial begin #20000;$fatal(1,"timeout");end
endmodule
