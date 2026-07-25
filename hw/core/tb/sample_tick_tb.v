`timescale 1ns/1ps
module sample_tick_tb;reg clk=0,rst=1,strobe=0;reg[7:0]div=1;wire tick;wire[7:0]active;always#2.5 clk=~clk;sample_tick d(.clk(clk),.rst(rst),.cfg_strobe(strobe),.cfg_divider(div),.tick(tick),.active_divider(active));integer cycles=0,hits=0,last=-1;
always@(posedge clk)begin cycles=cycles+1;if(tick)begin if(last>=0&&cycles-last!=5)$fatal(1,"spacing");last=cycles;hits=hits+1;end end
initial begin repeat(3)@(posedge clk);rst<=0;div<=5;strobe<=1;@(posedge clk);strobe<=0;wait(hits==5);$display("A7LA_SAMPLE_TICK_TB_OK");$finish;end initial begin#1000;$fatal(1,"timeout");end endmodule
