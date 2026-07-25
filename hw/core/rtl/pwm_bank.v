`timescale 1ns/1ps
`default_nettype none
module pwm_bank #(
    parameter CHANNELS=4,
    parameter WIDTH=32
)(
    input wire clk,
    input wire rst,
    input wire [CHANNELS-1:0] cfg_strobe,
    input wire [CHANNELS-1:0] cfg_enable,
    input wire [CHANNELS*WIDTH-1:0] cfg_period,
    input wire [CHANNELS*WIDTH-1:0] cfg_high,
    output reg [CHANNELS-1:0] pwm_out
);
reg [WIDTH-1:0] period[0:CHANNELS-1], high[0:CHANNELS-1], count[0:CHANNELS-1];
reg [WIDTH-1:0] next_period[0:CHANNELS-1], next_high[0:CHANNELS-1];
reg enabled[0:CHANNELS-1], next_enabled[0:CHANNELS-1], pending[0:CHANNELS-1];
integer i;
always @(posedge clk) begin
  if (rst) begin
    pwm_out <= 0;
    for (i=0;i<CHANNELS;i=i+1) begin
      period[i]<=1; high[i]<=0; count[i]<=0; enabled[i]<=0;
      next_period[i]<=1; next_high[i]<=0; next_enabled[i]<=0; pending[i]<=0;
    end
  end else for (i=0;i<CHANNELS;i=i+1) begin
    if (cfg_strobe[i]) begin
      next_period[i] <= cfg_period[i*WIDTH +: WIDTH] == 0 ? 1 : cfg_period[i*WIDTH +: WIDTH];
      next_high[i] <= cfg_high[i*WIDTH +: WIDTH];
      next_enabled[i] <= cfg_enable[i];
      pending[i] <= 1;
    end
    if (!enabled[i] || count[i] >= period[i]-1) begin
      count[i] <= 0;
      if (pending[i] || cfg_strobe[i]) begin
        period[i] <= cfg_strobe[i] ? (cfg_period[i*WIDTH +: WIDTH] == 0 ? 1 : cfg_period[i*WIDTH +: WIDTH]) : next_period[i];
        high[i] <= cfg_strobe[i] ? cfg_high[i*WIDTH +: WIDTH] : next_high[i];
        enabled[i] <= cfg_strobe[i] ? cfg_enable[i] : next_enabled[i];
        pending[i] <= 0;
      end
    end else count[i] <= count[i]+1;
    pwm_out[i] <= enabled[i] && (count[i] < high[i]) && (high[i] != 0);
  end
end
endmodule
`default_nettype wire
