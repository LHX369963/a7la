`timescale 1ns/1ps
module rle_tb;
reg clk=0,rst=1;always #5 clk=~clk;
reg [31:0] din;reg vin=0,last=0;wire ready;wire [31:0] dout,count;wire valid,olast;reg oready=1;
rle_encoder d(.clk(clk),.rst(rst),.s_data(din),.s_valid(vin),.s_ready(ready),.s_last(last),.m_data(dout),.m_count(count),.m_valid(valid),.m_ready(oready),.m_last(olast));
integer n=0;
task send;input[31:0]v;input l;begin @(negedge clk);din=v;last=l;vin=1;while(!ready)@(negedge clk);@(negedge clk);vin=0;last=0;end endtask
always@(posedge clk)if(valid&&oready)begin
 case(n)0:if(dout!=32'h11||count!=3||olast)$fatal(1,"run0");1:if(dout!=32'h22||count!=2||!olast)$fatal(1,"run1");endcase n=n+1;end
initial begin repeat(3)@(posedge clk);rst<=0;send(32'h11,0);send(32'h11,0);send(32'h11,0);send(32'h22,0);send(32'h22,1);wait(n==2);$display("A7LA_RLE_TB_OK");$finish;end
initial begin #5000;$fatal(1,"timeout");end
endmodule
