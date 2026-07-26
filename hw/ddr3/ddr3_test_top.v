`timescale 1ns/1ps
`default_nettype none
module ddr3_test_top #(
 parameter HOLD_MIG_RESET=0,
 parameter integer MEMTEST_WORDS=65536
)(
 input wire clk_50mhz,
 inout wire[15:0]ddr3_dq,inout wire[1:0]ddr3_dqs_n,inout wire[1:0]ddr3_dqs_p,
 output wire[14:0]ddr3_addr,output wire[2:0]ddr3_ba,output wire ddr3_ras_n,ddr3_cas_n,ddr3_we_n,ddr3_reset_n,
 output wire[0:0]ddr3_ck_p,ddr3_ck_n,ddr3_cke,output wire[1:0]ddr3_dm,output wire[0:0]ddr3_odt,
 output wire[1:0]led);
wire clk50_ibuf,clk50_debug,sys200_mmcm,sys200,fb_mmcm,fb_buf,lock;
IBUF clkin(.I(clk_50mhz),.O(clk50_ibuf));
BUFG debugbuf(.I(clk50_ibuf),.O(clk50_debug));
// Match the board vendor's Clocking Wizard topology and 1 GHz VCO.
MMCME2_BASE #(
 .BANDWIDTH("OPTIMIZED"),.CLKIN1_PERIOD(20.0),.CLKFBOUT_MULT_F(20.0),
 .DIVCLK_DIVIDE(1),.CLKOUT0_DIVIDE_F(5.0),.STARTUP_WAIT("FALSE")
) mm(
 .CLKIN1(clk50_ibuf),.CLKFBIN(fb_buf),.CLKFBOUT(fb_mmcm),
 .CLKOUT0(sys200_mmcm),.LOCKED(lock),.RST(1'b0),.PWRDWN(1'b0)
);
BUFG fbbuf(.I(fb_mmcm),.O(fb_buf));
BUFG sysbuf(.I(sys200_mmcm),.O(sys200));
reg[15:0] reset_count=0;always@(posedge sys200)if(!lock)reset_count<=0;else if(!(&reset_count))reset_count<=reset_count+1;
wire reset_n=&reset_count;
wire mig_reset_n=HOLD_MIG_RESET ? 1'b0 : reset_n;
wire ui_clk,ui_rst,calib;
wire[28:0]awaddr,araddr;wire awvalid,awready,wvalid,wready,bvalid,bready,arvalid,arready,rvalid,rready;wire[127:0]wdata,rdata;wire[1:0]bresp,rresp;
wire done,failed;wire[31:0]errors,index;
	mig_7series_0 mig(.ddr3_dq(ddr3_dq),.ddr3_dqs_n(ddr3_dqs_n),.ddr3_dqs_p(ddr3_dqs_p),.ddr3_addr(ddr3_addr),.ddr3_ba(ddr3_ba),.ddr3_ras_n(ddr3_ras_n),.ddr3_cas_n(ddr3_cas_n),.ddr3_we_n(ddr3_we_n),.ddr3_reset_n(ddr3_reset_n),.ddr3_ck_p(ddr3_ck_p),.ddr3_ck_n(ddr3_ck_n),.ddr3_cke(ddr3_cke),.ddr3_dm(ddr3_dm),.ddr3_odt(ddr3_odt),.sys_clk_i(sys200),.ui_clk(ui_clk),.ui_clk_sync_rst(ui_rst),.mmcm_locked(),.aresetn(mig_reset_n),.app_sr_req(0),.app_ref_req(0),.app_zq_req(0),.app_sr_active(),.app_ref_ack(),.app_zq_ack(),
	.s_axi_awid(0),.s_axi_awaddr(awaddr),.s_axi_awlen(0),.s_axi_awsize(4),.s_axi_awburst(1),.s_axi_awlock(0),.s_axi_awcache(0),.s_axi_awprot(0),.s_axi_awqos(0),.s_axi_awvalid(awvalid),.s_axi_awready(awready),.s_axi_wdata(wdata),.s_axi_wstrb(16'hffff),.s_axi_wlast(1),.s_axi_wvalid(wvalid),.s_axi_wready(wready),.s_axi_bready(bready),.s_axi_bid(),.s_axi_bresp(bresp),.s_axi_bvalid(bvalid),.s_axi_arid(0),.s_axi_araddr(araddr),.s_axi_arlen(0),.s_axi_arsize(4),.s_axi_arburst(1),.s_axi_arlock(0),.s_axi_arcache(0),.s_axi_arprot(0),.s_axi_arqos(0),.s_axi_arvalid(arvalid),.s_axi_arready(arready),.s_axi_rready(rready),.s_axi_rid(),.s_axi_rdata(rdata),.s_axi_rresp(rresp),.s_axi_rlast(),.s_axi_rvalid(rvalid),.init_calib_complete(calib),.device_temp(),.sys_rst(mig_reset_n));
axi_memtest #(.WORDS(MEMTEST_WORDS)) test(.clk(ui_clk),.rst(ui_rst),.enable(calib),.awaddr(awaddr),.awvalid(awvalid),.awready(awready),.wdata(wdata),.wvalid(wvalid),.wready(wready),.bresp(bresp),.bvalid(bvalid),.bready(bready),.araddr(araddr),.arvalid(arvalid),.arready(arready),.rdata(rdata),.rresp(rresp),.rvalid(rvalid),.rready(rready),.done(done),.failed(failed),.error_count(errors),.index(index));
assign led={failed,calib};
ila_ddr debug(.clk(clk50_debug),.probe0({27'd0,lock,failed,done,ui_rst,calib}),.probe1(errors),.probe2(index));
endmodule
`default_nettype wire
