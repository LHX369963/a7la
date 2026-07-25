`timescale 1ns/1ps
`default_nettype none
module axi_memtest #(parameter WORDS=65536)(
 input wire clk,input wire rst,input wire enable,
 output reg [28:0] awaddr,output reg awvalid,input wire awready,
 output reg [127:0] wdata,output reg wvalid,input wire wready,
 input wire [1:0] bresp,input wire bvalid,output wire bready,
 output reg [28:0] araddr,output reg arvalid,input wire arready,
 input wire [127:0] rdata,input wire [1:0] rresp,input wire rvalid,output wire rready,
 output reg done,output reg failed,output reg [31:0] error_count,output reg [31:0] index
);
localparam IDLE=0,W_SEND=1,W_RESP=2,R_SEND=3,R_DATA=4,DONE=5;
reg [2:0] state;reg aw_sent,w_sent;
function [127:0] pattern;
 input [31:0] word_index;
 begin
  pattern={word_index^32'h3c3c3c3c,~word_index,
           word_index^32'ha5a5a5a5,word_index};
 end
endfunction
assign bready=1;assign rready=1;
always@(posedge clk)begin
 if(rst)begin state<=IDLE;awvalid<=0;wvalid<=0;arvalid<=0;done<=0;failed<=0;error_count<=0;index<=0;aw_sent<=0;w_sent<=0;awaddr<=0;araddr<=0;wdata<=0;end
 else case(state)
 IDLE:if(enable)begin index<=0;done<=0;failed<=0;error_count<=0;aw_sent<=0;w_sent<=0;awaddr<=0;wdata<=pattern(0);awvalid<=1;wvalid<=1;state<=W_SEND;end
 W_SEND:begin
  if(awvalid&&awready)begin awvalid<=0;aw_sent<=1;end
  if(wvalid&&wready)begin wvalid<=0;w_sent<=1;end
  if((aw_sent||(awvalid&&awready))&&(w_sent||(wvalid&&wready)))state<=W_RESP;
 end
 W_RESP:if(bvalid)begin
  if(bresp!=0)begin failed<=1;error_count<=error_count+1;end
  if(index==WORDS-1)begin index<=0;araddr<=0;arvalid<=1;state<=R_SEND;end
  else begin index<=index+1;awaddr<=(index+1)<<4;wdata<=pattern(index+1);awvalid<=1;wvalid<=1;aw_sent<=0;w_sent<=0;state<=W_SEND;end
 end
 R_SEND:if(arvalid&&arready)begin arvalid<=0;state<=R_DATA;end
 R_DATA:if(rvalid)begin
  if(rresp!=0||rdata!=pattern(index))begin failed<=1;error_count<=error_count+1;end
  if(index==WORDS-1)begin done<=1;state<=DONE;end
  else begin index<=index+1;araddr<=(index+1)<<4;arvalid<=1;state<=R_SEND;end
 end
 DONE:state<=DONE;
 endcase
end
endmodule
`default_nettype wire
