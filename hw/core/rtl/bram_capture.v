`timescale 1ns/1ps
`default_nettype none
module bram_capture #(
 parameter WIDTH=32, parameter ADDR_WIDTH=10
)(
 input wire clk, input wire rst,
 input wire arm, input wire stop,
 input wire [WIDTH-1:0] sample_in,
 input wire [WIDTH-1:0] trigger_mask,
 input wire [WIDTH-1:0] trigger_value,
 input wire [2:0] trigger_mode, // 0 immediate,1 rise,2 fall,3 either,4 high,5 low,6 pattern
 input wire [ADDR_WIDTH-1:0] pretrigger_count,
 output reg armed, output reg triggered, output reg done,
 output reg [ADDR_WIDTH:0] sample_count,
 input wire [ADDR_WIDTH-1:0] rd_index,
 output reg [WIDTH-1:0] rd_data
);
localparam DEPTH=(1<<ADDR_WIDTH);
reg [WIDTH-1:0] mem[0:DEPTH-1];
reg [ADDR_WIDTH-1:0] wr_ptr, start_ptr;
reg [ADDR_WIDTH:0] post_remaining;
reg [WIDTH-1:0] previous;
wire any_rise = |((~previous & sample_in) & trigger_mask);
wire any_fall = |((previous & ~sample_in) & trigger_mask);
wire trig = trigger_mode==0 ? 1'b1 : trigger_mode==1 ? any_rise :
            trigger_mode==2 ? any_fall : trigger_mode==3 ? (any_rise|any_fall) :
            trigger_mode==4 ? |(sample_in & trigger_mask) :
            trigger_mode==5 ? |(~sample_in & trigger_mask) :
            trigger_mode==6 ? ((sample_in & trigger_mask)==(trigger_value & trigger_mask)) : 1'b0;
wire [ADDR_WIDTH:0] pre_limited = pretrigger_count >= DEPTH ? DEPTH-1 : pretrigger_count;
always @(posedge clk) begin
 rd_data <= mem[start_ptr + rd_index];
 if (rst) begin
   armed<=0; triggered<=0; done<=0; sample_count<=0; wr_ptr<=0; start_ptr<=0;
   post_remaining<=0; previous<=0;
 end else begin
   previous <= sample_in;
   if (arm) begin
     armed<=1; triggered<=0; done<=0; sample_count<=0; wr_ptr<=0; start_ptr<=0; post_remaining<=0;
   end else if (stop && armed) begin
     armed<=0; done<=1; start_ptr<=wr_ptr-sample_count[ADDR_WIDTH-1:0];
   end else if (armed) begin
     mem[wr_ptr] <= sample_in;
     wr_ptr <= wr_ptr+1;
     if (!triggered) begin
       if (sample_count < pre_limited) sample_count <= sample_count+1;
       if (trig) begin
         triggered<=1;
         post_remaining <= DEPTH-pre_limited-1;
         sample_count <= pre_limited+1;
         start_ptr <= wr_ptr-pre_limited[ADDR_WIDTH-1:0];
         if (DEPTH-pre_limited-1==0) begin armed<=0; done<=1; end
       end
     end else if (post_remaining>0) begin
       post_remaining<=post_remaining-1;
       sample_count<=sample_count+1;
       if (post_remaining==1) begin armed<=0; done<=1; end
     end
   end
 end
end
endmodule
`default_nettype wire
