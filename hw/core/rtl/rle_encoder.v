`timescale 1ns/1ps
`default_nettype none
module rle_encoder #(parameter WIDTH=32,parameter COUNT_WIDTH=32)(
 input wire clk,input wire rst,
 input wire [WIDTH-1:0] s_data,input wire s_valid,output wire s_ready,input wire s_last,
 output reg [WIDTH-1:0] m_data,output reg [COUNT_WIDTH-1:0] m_count,
 output reg m_valid,input wire m_ready,output reg m_last
);
reg have_run;reg [WIDTH-1:0] run_data;reg [COUNT_WIDTH-1:0] run_count;reg run_last;
reg pending;reg [WIDTH-1:0] pending_data;reg pending_last;
assign s_ready=!pending && (!m_valid || m_ready);
always @(posedge clk) begin
 if(rst) begin have_run<=0;run_data<=0;run_count<=0;run_last<=0;pending<=0;m_valid<=0;m_last<=0; end
 else begin
  if(m_valid&&m_ready)m_valid<=0;
  if(!m_valid || m_ready) begin
   if(pending) begin
    run_data<=pending_data;run_count<=1;run_last<=pending_last;have_run<=1;pending<=0;
    if(pending_last) begin m_data<=pending_data;m_count<=1;m_last<=1;m_valid<=1;have_run<=0; end
   end
   if(s_valid&&s_ready) begin
    if(!have_run) begin
     run_data<=s_data;run_count<=1;run_last<=s_last;have_run<=1;
     if(s_last) begin m_data<=s_data;m_count<=1;m_last<=1;m_valid<=1;have_run<=0; end
    end else if(s_data==run_data && run_count!={COUNT_WIDTH{1'b1}}) begin
     run_count<=run_count+1;run_last<=s_last;
     if(s_last) begin m_data<=run_data;m_count<=run_count+1;m_last<=1;m_valid<=1;have_run<=0; end
    end else begin
     m_data<=run_data;m_count<=run_count;m_last<=0;m_valid<=1;have_run<=0;
     pending<=1;pending_data<=s_data;pending_last<=s_last;
    end
   end
  end
 end
end
endmodule
`default_nettype wire
