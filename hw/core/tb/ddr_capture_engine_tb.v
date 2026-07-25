`timescale 1ns/1ps
module ddr_capture_engine_tb;
reg ctrl_clk=0,sample_clk=0,mem_clk=0;
always #4 ctrl_clk=~ctrl_clk;
always #2.5 sample_clk=~sample_clk;
always #5 mem_clk=~mem_clk;
reg ctrl_rst=1,sample_rst=1,mem_rst=1,init_done=1;
reg[31:0]inputs=0;
always @(posedge sample_clk)if(!sample_rst)inputs<=inputs+1'b1;

reg arm=0,stop=0,rreq=0;reg[31:0]rindex=0;
wire armed,triggered,done,error,rvalid;wire[31:0]count,rdata;
wire[28:0]awaddr,araddr;wire[1:0]awburst,arburst;
wire[2:0]awid,arid,awsize,arsize;wire[7:0]awlen,arlen;
wire awvalid,bready,wlast,wvalid,arvalid,rready;reg awready=1,wready=1,arready=1;
wire[127:0]wdata;wire[15:0]wstrb;
reg[1:0]bresp=0,rresp=0;reg bvalid=0,axi_rvalid=0;
reg[127:0]axi_rdata=0;reg axi_rlast=1;
reg[127:0]mem[0:255];reg[24:0]wrword=0;

ddr_capture_engine dut(
 .ctrl_clk(ctrl_clk),.ctrl_rst(ctrl_rst),.sample_clk(sample_clk),
 .sample_rst(sample_rst),.mem_clk(mem_clk),.mem_rst(mem_rst),
 .mem_init_done(init_done),.logic_inputs(inputs),
 .cfg_sample_rate(32'd200000000),.cfg_depth(32'd64),
 .cfg_channel_mask(32'hffffffff),.cfg_trigger_value(0),
 .cfg_trigger_mask(0),.cfg_trigger_mode(3'd0),.cfg_pretrigger_percent(8'd50),
 .arm_pulse(arm),.stop_pulse(stop),.read_req(rreq),.read_index(rindex),
 .armed(armed),.triggered(triggered),.done(done),.error(error),
 .sample_count(count),.read_data(rdata),.read_valid(rvalid),
 .m_axi_awaddr(awaddr),.m_axi_awburst(awburst),.m_axi_awid(awid),
 .m_axi_awlen(awlen),.m_axi_awready(awready),.m_axi_awsize(awsize),
 .m_axi_awvalid(awvalid),.m_axi_bid(3'd0),.m_axi_bready(bready),
 .m_axi_bresp(bresp),.m_axi_bvalid(bvalid),.m_axi_wdata(wdata),
 .m_axi_wlast(wlast),.m_axi_wready(wready),.m_axi_wstrb(wstrb),
 .m_axi_wvalid(wvalid),.m_axi_araddr(araddr),.m_axi_arburst(arburst),
 .m_axi_arid(arid),.m_axi_arlen(arlen),.m_axi_arready(arready),
 .m_axi_arsize(arsize),.m_axi_arvalid(arvalid),.m_axi_rdata(axi_rdata),
 .m_axi_rid(3'd0),.m_axi_rlast(axi_rlast),.m_axi_rready(rready),
 .m_axi_rresp(rresp),.m_axi_rvalid(axi_rvalid));

integer lane;
always @(posedge mem_clk)begin
 bvalid<=0;axi_rvalid<=0;
 if(awvalid&&awready)wrword<=awaddr[28:4];
 if(wvalid&&wready)begin
  for(lane=0;lane<16;lane=lane+1)
   if(wstrb[lane])mem[wrword][lane*8 +: 8]<=wdata[lane*8 +: 8];
  wrword<=wrword+1'b1;
  if(wlast)bvalid<=1;
 end
 if(arvalid&&arready)begin
  axi_rdata<=mem[araddr[11:4]];
  axi_rvalid<=1;
 end
end

task read_sample;
 input[31:0]idx;
 begin
  @(negedge ctrl_clk);rindex=idx;rreq=1;
  @(negedge ctrl_clk);rreq=0;
  wait(rvalid);
 end
endtask
reg[31:0]first,last;
initial begin
 repeat(8)@(posedge ctrl_clk);
 ctrl_rst=0;sample_rst=0;mem_rst=0;
 repeat(4)@(posedge ctrl_clk);
 @(negedge ctrl_clk);arm=1;@(negedge ctrl_clk);arm=0;
 wait(done);
 if(error||count!=64)$fatal(1,"capture status error=%d count=%d",error,count);
 if(dut.sample_pre_count!=32)
  $fatal(1,"pretrigger divider result=%d",dut.sample_pre_count);
 read_sample(0);first=rdata;
 read_sample(63);last=rdata;
 if(last-first!=63)
  $fatal(1,"non-consecutive capture first=%h last=%h",first,last);
 $display("A7LA_DDR_ENGINE_TB_OK");
 $finish;
end
initial begin #200000;$fatal(1,"timeout");end
endmodule
