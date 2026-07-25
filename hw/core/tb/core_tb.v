`timescale 1ns/1ps
module core_tb;
reg clk=0,rst=1; always #5 clk=~clk;
reg [3:0] strobe=0,en=0; reg [127:0] period=0,high=0; wire [3:0] pwm;
pwm_bank p(.clk(clk),.rst(rst),.cfg_strobe(strobe),.cfg_enable(en),.cfg_period(period),.cfg_high(high),.pwm_out(pwm));
reg arm=0,stop=0; reg [31:0] sample_in=0,mask=1,value=0; reg [2:0] mode=1; reg [3:0] pre=4;
wire armed,triggered,done; wire [4:0] count; reg [3:0] rd=0; wire [31:0] data;
bram_capture #(.ADDR_WIDTH(4)) c(.clk(clk),.rst(rst),.arm(arm),.stop(stop),.sample_in(sample_in),.sample_valid(1'b1),.trigger_mask(mask),.trigger_value(value),.trigger_mode(mode),.capture_depth(5'd16),.pretrigger_count(pre),.armed(armed),.triggered(triggered),.done(done),.sample_count(count),.rd_index(rd),.rd_data(data));
integer i;
initial begin
 repeat(4) @(posedge clk); rst<=0;
 period[31:0]<=10; high[31:0]<=3; en[0]<=1; strobe[0]<=1; @(posedge clk); strobe<=0;
 arm<=1; @(posedge clk); arm<=0;
 repeat(7) @(posedge clk); sample_in<=1;
 wait(done); if(count!==16) $fatal(1,"capture count %d",count);
 for(i=0;i<20;i=i+1) @(posedge clk);
 if(pwm[0]!==1'b0 && pwm[0]!==1'b1) $fatal(1,"bad pwm");
 $display("A7LA_CORE_TB_OK"); $finish;
end
initial begin #10000; $fatal(1,"timeout"); end
endmodule
