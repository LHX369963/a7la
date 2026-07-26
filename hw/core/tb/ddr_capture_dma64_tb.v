`timescale 1ns/1ps
module ddr_capture_dma64_tb;
reg clk=0,rst=1,init_done=1,arm=0;
always #5 clk=~clk;
reg [31:0] capture_depth=32'd67108864;
reg [131:0] sdata=0;reg svalid=0;wire sready;
wire active,done,error;wire[31:0]count;wire[63:0]rdata;wire[24:0]start;
reg rreq=0;reg[31:0]rindex=0;wire rvalid;
wire[28:0]awaddr,araddr;wire[1:0]awburst,arburst;
wire[2:0]awid,arsize,awsize,arid;
wire[7:0]awlen,arlen;reg awready=1;wire awvalid;wire[2:0]bid;wire bready;
reg[1:0]bresp=0;reg bvalid=0;wire[127:0]wdata;wire wlast;reg wready=1;
wire[15:0]wstrb;wire wvalid;reg arready=1;wire arvalid;
reg[127:0]axi_rdata=0;reg axi_rlast=1;wire axi_rready;
reg[1:0]rresp=0;reg axi_rvalid=0;
reg[127:0]mem[0:63];reg[24:0]wrword=0;
reg strobe_error=0;
assign bid=0;

ddr_capture_dma #(.SAMPLE_WIDTH(64)) dut(
 .clk(clk),.rst(rst),.init_done(init_done),.arm(arm),.capture_depth(capture_depth),
 .stream_data(sdata),.stream_valid(svalid),.stream_ready(sready),
 .active(active),.done(done),.error(error),.captured_samples(count),
 .logical_start_word(start),.read_req(rreq),.read_index(rindex),
 .read_data(rdata),.read_valid(rvalid),
 .m_axi_awaddr(awaddr),.m_axi_awburst(awburst),.m_axi_awid(awid),
 .m_axi_awlen(awlen),.m_axi_awready(awready),.m_axi_awsize(awsize),
 .m_axi_awvalid(awvalid),.m_axi_bid(bid),.m_axi_bready(bready),
 .m_axi_bresp(bresp),.m_axi_bvalid(bvalid),.m_axi_wdata(wdata),
 .m_axi_wlast(wlast),.m_axi_wready(wready),.m_axi_wstrb(wstrb),
 .m_axi_wvalid(wvalid),.m_axi_araddr(araddr),.m_axi_arburst(arburst),
 .m_axi_arid(arid),.m_axi_arlen(arlen),.m_axi_arready(arready),
 .m_axi_arsize(arsize),.m_axi_arvalid(arvalid),.m_axi_rdata(axi_rdata),
 .m_axi_rid(3'd0),.m_axi_rlast(axi_rlast),.m_axi_rready(axi_rready),
 .m_axi_rresp(rresp),.m_axi_rvalid(axi_rvalid));

always @(posedge clk)begin
 bvalid<=0;axi_rvalid<=0;
 if(awvalid&&awready)wrword<=awaddr[28:4];
 if(wvalid&&wready)begin
  if(wstrb!==16'hffff)strobe_error<=1;
  mem[wrword]<=wdata;wrword<=wrword+1'b1;
  if(wlast)bvalid<=1;
 end
 if(arvalid&&arready)begin
  axi_rdata<=mem[araddr[9:4]];axi_rvalid<=1;
 end
end

task sendword;
 input[63:0] low_value;input last;
 begin
  while(!sready)@(posedge clk);
  sdata<={last,3'd2,low_value+1'b1,low_value};
  svalid<=1;@(posedge clk);svalid<=0;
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

integer i;
initial begin
 repeat(4)@(posedge clk);rst<=0;arm<=1;@(posedge clk);arm<=0;
 #1;
 if(dut.word_capacity!==26'd33554432)
  $fatal(1,"maximum word capacity truncated: %d",dut.word_capacity);
 capture_depth<=8;arm<=1;@(posedge clk);arm<=0;
 // Six words into a four-word ring retain samples 4 through 11.
 for(i=0;i<6;i=i+1)sendword(64'h8000000000000000+(i*2),i==5);
 wait(done);repeat(3)@(posedge clk);
 if(error||count!=8||start!=2)
  $fatal(1,"status err=%d count=%d start=%d",error,count,start);
 readsample(0);
 if(rdata!==64'h8000000000000004)$fatal(1,"read0 %h",rdata);
 readsample(7);
 if(rdata!==64'h800000000000000b)$fatal(1,"read7 %h",rdata);
 if(strobe_error)$fatal(1,"64-bit full beat used a partial strobe");
 $display("A7LA_DDR_DMA64_TB_OK");$finish;
end
initial begin #100000;$fatal(1,"timeout");end
endmodule
