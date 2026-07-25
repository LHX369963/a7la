`timescale 1ns/1ps
module stream_sampler_tb;
reg ctrl_clk=0,sample_clk=0,ctrl_rst=1,sample_rst=1;
always #4 ctrl_clk=~ctrl_clk;
always #2.5 sample_clk=~sample_clk;
reg[31:0]inputs=0;always @(posedge sample_clk)if(!sample_rst)inputs<=inputs+1;
reg start=0,stop=0,ready=1;wire[31:0]data;wire valid,overflow,running;
stream_sampler dut(
 .ctrl_clk(ctrl_clk),.ctrl_rst(ctrl_rst),.sample_clk(sample_clk),
 .sample_rst(sample_rst),.logic_inputs(inputs),
 .cfg_sample_rate(32'd20000000),.cfg_channel_mask(32'h0000ffff),
 .start_pulse(start),.stop_pulse(stop),.data(data),.valid(valid),
 .ready(ready),.overflow(overflow),.running(running));
integer count=0;reg[31:0]previous=0;
always @(posedge ctrl_clk)if(valid&&ready)begin
 if(count!=0&&data<=previous)$fatal(1,"stream order");
 if(data[31:16]!=0)$fatal(1,"stream mask");
 previous<=data;count<=count+1;
end
initial begin
 repeat(8)@(posedge ctrl_clk);ctrl_rst=0;sample_rst=0;
 @(negedge ctrl_clk);start=1;@(negedge ctrl_clk);start=0;
 wait(count>=32);
 @(negedge ctrl_clk);stop=1;@(negedge ctrl_clk);stop=0;
 repeat(50)@(posedge ctrl_clk);
 if(overflow)$fatal(1,"unexpected overflow");
 $display("A7LA_STREAM_SAMPLER_TB_OK");$finish;
end
initial begin #100000;$fatal(1,"timeout");end
endmodule
