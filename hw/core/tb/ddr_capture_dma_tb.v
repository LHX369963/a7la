`timescale 1ns/1ps
module ddr_capture_dma_tb;
reg clk=0,rst=1,init_done=1,arm=0;
always #5 clk=~clk;
reg [131:0] sdata=0;reg svalid=0;wire sready;
wire active,done,error;wire[31:0]count,rdata;wire[24:0]start;
reg rreq=0;reg[31:0]rindex=0;wire rvalid;
wire[28:0]awaddr,araddr;wire[1:0]awburst,arburst;wire[2:0]awid,arsize,awsize,arid;
wire[7:0]awlen,arlen;reg awready=1;wire awvalid;wire[2:0]bid;wire bready;
reg[1:0]bresp=0;reg bvalid=0;wire[127:0]wdata;wire wlast;reg wready=1;
wire[15:0]wstrb;wire wvalid;reg arready=1;wire arvalid;
reg[127:0]axi_rdata=0;reg axi_rlast=1;wire axi_rready;reg[1:0]rresp=0;reg axi_rvalid=0;
reg[127:0]mem[0:63];reg[24:0]wrword=0,rdword=0;reg[7:0]beats=0;
assign bid=0;
ddr_capture_dma dut(
 .clk(clk),.rst(rst),.init_done(init_done),.arm(arm),.capture_depth(32'd64),
 .stream_data(sdata),.stream_valid(svalid),.stream_ready(sready),
 .active(active),.done(done),.error(error),.captured_samples(count),
 .logical_start_word(start),.read_req(rreq),.read_index(rindex),
 .read_data(rdata),.read_valid(rvalid),
 .m_axi_awaddr(awaddr),.m_axi_awburst(awburst),.m_axi_awid(awid),
 .m_axi_awlen(awlen),.m_axi_awready(awready),.m_axi_awsize(awsize),.m_axi_awvalid(awvalid),
 .m_axi_bid(bid),.m_axi_bready(bready),.m_axi_bresp(bresp),.m_axi_bvalid(bvalid),
 .m_axi_wdata(wdata),.m_axi_wlast(wlast),.m_axi_wready(wready),.m_axi_wstrb(wstrb),.m_axi_wvalid(wvalid),
 .m_axi_araddr(araddr),.m_axi_arburst(arburst),.m_axi_arid(arid),.m_axi_arlen(arlen),
 .m_axi_arready(arready),.m_axi_arsize(arsize),.m_axi_arvalid(arvalid),
 .m_axi_rdata(axi_rdata),.m_axi_rid(3'd0),.m_axi_rlast(axi_rlast),
 .m_axi_rready(axi_rready),.m_axi_rresp(rresp),.m_axi_rvalid(axi_rvalid));
always @(posedge clk)begin
 bvalid<=0;axi_rvalid<=0;
 if(awvalid&&awready)begin wrword<=awaddr[28:4];beats<=awlen+1'b1;end
 if(wvalid&&wready)begin
  mem[wrword]<=wdata;wrword<=wrword+1'b1;beats<=beats-1'b1;
  if(wlast)bvalid<=1;
 end
 if(arvalid&&arready)begin rdword<=araddr[28:4];axi_rdata<=mem[araddr[9:4]];axi_rvalid<=1;end
end
integer i;
task sendword;
 input[127:0]v;input last;
 begin
  while(!sready)@(posedge clk);
  sdata<={last,3'd4,v};svalid<=1;@(posedge clk);svalid<=0;
 end
endtask
task readsample;
 input[31:0]idx;
 begin
  @(negedge clk);rindex=idx;rreq=1;
  @(negedge clk);rreq=0;
  wait(rvalid);
 end
endtask
initial begin
 repeat(4)@(posedge clk);rst<=0;arm<=1;@(posedge clk);arm<=0;
 // 20 words into a 16-word ring verifies a full burst plus wrap and tail.
 for(i=0;i<20;i=i+1)sendword({4{i[31:0]}},i==19);
 wait(done);repeat(3)@(posedge clk);
 if(error||count!=64||start!=4)$fatal(1,"status err=%d count=%d start=%d",error,count,start);
 // Logical sample zero is word 4, lane zero.
 readsample(0);
 if(rdata!==32'd4)$fatal(1,"read0 %h",rdata);
 // Last logical word is physical word 3.
 readsample(60);
 if(rdata!==32'd19)$fatal(1,"read last %h",rdata);
 // A user stop can terminate before the configured depth; report only the
 // samples that were actually committed, not the configured maximum.
 @(negedge clk);arm=1;@(negedge clk);arm=0;
 sendword({32'd103,32'd102,32'd101,32'd100},0);
 sendword({32'd107,32'd106,32'd105,32'd104},1);
 wait(done);repeat(2)@(posedge clk);
 if(error||count!=8||start!=0)
  $fatal(1,"short status err=%d count=%d start=%d",error,count,start);
 readsample(7);
 if(rdata!==32'd107)$fatal(1,"short read last %h",rdata);
 $display("A7LA_DDR_DMA_TB_OK");$finish;
end
initial begin #100000;$fatal(1,"timeout");end
endmodule
