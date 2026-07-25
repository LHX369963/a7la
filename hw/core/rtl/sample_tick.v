`timescale 1ns/1ps
`default_nettype none
module sample_tick(input wire clk,input wire rst,input wire cfg_strobe,input wire[7:0]cfg_divider,output reg tick,output reg[7:0]active_divider);
reg[7:0]count;reg[7:0]pending_divider;reg pending;
always@(posedge clk)begin
 if(rst)begin tick<=0;count<=0;active_divider<=1;pending_divider<=1;pending<=0;end
 else begin tick<=0;if(cfg_strobe)begin pending_divider<=cfg_divider==0?1:cfg_divider;pending<=1;end
  if(count>=active_divider-1)begin count<=0;tick<=1;if(pending||cfg_strobe)begin active_divider<=cfg_strobe?(cfg_divider==0?1:cfg_divider):pending_divider;pending<=0;end end
  else count<=count+1;
 end
end
endmodule
`default_nettype wire
