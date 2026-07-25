`timescale 1ns/1ps
`default_nettype none
module bram_capture #(
 parameter WIDTH=32, parameter ADDR_WIDTH=10
)(
 input wire clk, input wire rst,
 input wire arm, input wire stop,
 input wire [WIDTH-1:0] sample_in,
 input wire sample_valid,
 input wire [WIDTH-1:0] trigger_mask,
 input wire [WIDTH-1:0] trigger_value,
 input wire [2:0] trigger_mode, // 0 immediate,1 rise,2 fall,3 either,4 high,5 low,6 pattern
 input wire [ADDR_WIDTH:0] capture_depth,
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
reg [ADDR_WIDTH:0] active_depth,active_pre;
reg [WIDTH-1:0] previous;
reg [WIDTH-1:0] sample_pipe;
reg sample_valid_pipe, trig_pipe;
wire any_rise = |((~previous & sample_in) & trigger_mask);
wire any_fall = |((previous & ~sample_in) & trigger_mask);
wire trig_comb = trigger_mode==0 ? 1'b1 : trigger_mode==1 ? any_rise :
            trigger_mode==2 ? any_fall : trigger_mode==3 ? (any_rise|any_fall) :
            trigger_mode==4 ? |(sample_in & trigger_mask) :
            trigger_mode==5 ? |(~sample_in & trigger_mask) :
            trigger_mode==6 ? ((sample_in & trigger_mask)==(trigger_value & trigger_mask)) : 1'b0;
wire [ADDR_WIDTH:0] actual_pre =
 sample_count < active_pre ? sample_count : active_pre;
always @(posedge clk) begin
 rd_data <= mem[start_ptr + rd_index];
 if (rst) begin
   armed<=0; triggered<=0; done<=0; sample_count<=0; wr_ptr<=0; start_ptr<=0;
   post_remaining<=0; previous<=0; sample_pipe<=0; sample_valid_pipe<=0; trig_pipe<=0;
   active_depth<=DEPTH;active_pre<=0;
 end else begin
   sample_valid_pipe <= sample_valid;
   if (sample_valid) begin
     sample_pipe <= sample_in;
     trig_pipe <= trig_comb;
     previous <= sample_in;
   end
   if (arm) begin
     armed<=1; triggered<=0; done<=0; sample_count<=0; wr_ptr<=0; start_ptr<=0; post_remaining<=0;
     sample_valid_pipe<=0; trig_pipe<=0;
     active_depth<=capture_depth;active_pre<={1'b0,pretrigger_count};
   end else if (stop && armed) begin
     armed<=0; done<=1; start_ptr<=wr_ptr-sample_count[ADDR_WIDTH-1:0];
   end else if (armed && sample_valid_pipe) begin
     mem[wr_ptr] <= sample_pipe;
     wr_ptr <= wr_ptr+1;
     if (!triggered) begin
       if (sample_count < active_pre) sample_count <= sample_count+1;
       if (trig_pipe) begin
         triggered<=1;
         post_remaining <= active_depth-actual_pre-1;
         sample_count <= actual_pre+1;
         start_ptr <= wr_ptr-actual_pre[ADDR_WIDTH-1:0];
       end
     end else begin
       if(post_remaining==0)begin armed<=0;done<=1;end
       else begin
         post_remaining<=post_remaining-1;
         sample_count<=sample_count+1;
         if (post_remaining==1) begin armed<=0; done<=1; end
       end
     end
   end
 end
end
endmodule
`default_nettype wire
