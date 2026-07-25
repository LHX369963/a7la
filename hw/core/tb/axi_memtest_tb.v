`timescale 1ns/1ps
module axi_memtest_tb;
reg clk=0,rst=1,en=0;always#5 clk=~clk;
wire[28:0]awaddr,araddr;wire awvalid,wvalid,bready,arvalid,rready;reg awready=1,wready=1,bvalid=0,arready=1,rvalid=0;wire[127:0]wdata;reg[127:0]rdata;reg[1:0]bresp=0,rresp=0;wire done,failed;wire[31:0]errors,index;reg[127:0]mem[0:15];reg[28:0]wa;
axi_memtest #(.WORDS(16)) d(.clk(clk),.rst(rst),.enable(en),.awaddr(awaddr),.awvalid(awvalid),.awready(awready),.wdata(wdata),.wvalid(wvalid),.wready(wready),.bresp(bresp),.bvalid(bvalid),.bready(bready),.araddr(araddr),.arvalid(arvalid),.arready(arready),.rdata(rdata),.rresp(rresp),.rvalid(rvalid),.rready(rready),.done(done),.failed(failed),.error_count(errors),.index(index));
always@(posedge clk)begin
 bvalid<=0;rvalid<=0;if(awvalid&&awready)wa<=awaddr;if(wvalid&&wready)begin mem[((awvalid&&awready)?awaddr:wa)>>4]<=wdata;bvalid<=1;end
 if(arvalid&&arready)begin rdata<=mem[araddr>>4];rvalid<=1;end
end
initial begin repeat(3)@(posedge clk);rst<=0;en<=1;wait(done);if(failed||errors)$fatal(1,"memory test failed");$display("A7LA_AXI_MEMTEST_TB_OK");$finish;end
initial begin#100000;$fatal(1,"timeout");end
endmodule
