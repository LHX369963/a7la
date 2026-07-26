`timescale 1ns / 1ps
`default_nettype none
module a7la_system_top #(
    parameter integer DEBUG_ILA = 0,
    parameter integer HOLD_MIG_RESET = 0,
    parameter integer DIAGNOSTIC_BEACON = 0
) (
    input wire clk_50mhz,
    input wire [63:0] la_in,
    output wire [7:0] pwm_out,
    output wire ETH_nRST, output wire ETH_MDC, inout wire ETH_MDIO,
    input wire ETH_RXCK, input wire ETH_RXCTL, input wire [3:0] ETH_RXD,
    output wire ETH_TXCK, output wire ETH_TXCTL, output wire [3:0] ETH_TXD,
    inout wire [15:0] ddr3_dq, inout wire [1:0] ddr3_dqs_n, ddr3_dqs_p,
    output wire [14:0] ddr3_addr, output wire [2:0] ddr3_ba,
    output wire ddr3_ras_n, ddr3_cas_n, ddr3_we_n, ddr3_reset_n,
    output wire [0:0] ddr3_ck_p, ddr3_ck_n, ddr3_cke,
    output wire [1:0] ddr3_dm, output wire [0:0] ddr3_odt
);
wire clk_in, clk125_mmcm, clk125_90_mmcm, clk200_mmcm;
wire clk125, clk125_90, clk200, fb, eth_locked;
IBUF clk_ibuf (.I(clk_50mhz), .O(clk_in));
MMCME2_BASE #(
 .BANDWIDTH("OPTIMIZED"), .CLKIN1_PERIOD(20.0),
 .CLKFBOUT_MULT_F(20.0), .DIVCLK_DIVIDE(1),
 .CLKOUT0_DIVIDE_F(8.0), .CLKOUT0_PHASE(0.0),
 .CLKOUT1_DIVIDE(8), .CLKOUT1_PHASE(0.0),
 .CLKOUT2_DIVIDE(5), .CLKOUT2_PHASE(0.0)
) eth_mmcm (
 .CLKIN1(clk_in), .CLKFBIN(fb), .CLKFBOUT(fb), .RST(1'b0), .PWRDWN(1'b0),
 .CLKOUT0(clk125_mmcm), .CLKOUT0B(), .CLKOUT1(clk125_90_mmcm), .CLKOUT1B(),
 .CLKOUT2(clk200_mmcm), .CLKOUT2B(), .CLKOUT3(), .CLKOUT3B(), .CLKOUT4(),
 .CLKOUT5(), .CLKOUT6(), .CLKFBOUTB(), .LOCKED(eth_locked)
);
BUFG eth_b0(.I(clk125_mmcm), .O(clk125));
BUFG eth_b1(.I(clk125_90_mmcm), .O(clk125_90));
BUFG eth_b2(.I(clk200_mmcm), .O(clk200));

wire ddr200_mmcm,ddr200,ddr_fb_mmcm,ddr_fb,ddr_ref_locked;
MMCME2_BASE #(
 .BANDWIDTH("OPTIMIZED"),.CLKIN1_PERIOD(20.0),
 .CLKFBOUT_MULT_F(20.0),.DIVCLK_DIVIDE(1),
 .CLKOUT0_DIVIDE_F(5.0),.CLKOUT0_PHASE(0.0)
) ddr_ref_mmcm (
 .CLKIN1(clk_in),.CLKFBIN(ddr_fb),.CLKFBOUT(ddr_fb_mmcm),
 .RST(1'b0),.PWRDWN(1'b0),.CLKOUT0(ddr200_mmcm),.CLKOUT0B(),
 .CLKOUT1(),.CLKOUT1B(),.CLKOUT2(),.CLKOUT2B(),.CLKOUT3(),.CLKOUT3B(),
 .CLKOUT4(),.CLKOUT5(),.CLKOUT6(),.CLKFBOUTB(),.LOCKED(ddr_ref_locked)
);
BUFG ddr_ref_fb(.I(ddr_fb_mmcm),.O(ddr_fb));
BUFG ddr_ref_clk(.I(ddr200_mmcm),.O(ddr200));
wire rst125,rst200;
sync_reset #(.N(4)) eth_reset_sync(.clk(clk125),.rst(~eth_locked),.out(rst125));
sync_reset #(.N(4)) sample_reset_sync(.clk(clk200),.rst(~eth_locked),.out(rst200));
reg [20:0] phy_reset_count=0;
always @(posedge clk125) begin
 if(rst125) phy_reset_count<=0;
 else if(!phy_reset_count[20]) phy_reset_count<=phy_reset_count+1'b1;
end
wire core_rst=rst125|~phy_reset_count[20];
IDELAYCTRL eth_delayctrl(.REFCLK(clk200),.RST(rst125),.RDY());
wire [3:0] rxd_delay; wire rxctl_delay;
genvar n;
generate for(n=0;n<4;n=n+1) begin: rgmii_delay
 IDELAYE2 #(.IDELAY_TYPE("FIXED"),.IDELAY_VALUE(16),.REFCLK_FREQUENCY(200.0)) idel(
  .IDATAIN(ETH_RXD[n]),.DATAOUT(rxd_delay[n]),.DATAIN(1'b0),.C(1'b0),
  .CE(1'b0),.INC(1'b0),.CINVCTRL(1'b0),.CNTVALUEIN(5'd0),.CNTVALUEOUT(),
  .LD(1'b0),.LDPIPEEN(1'b0),.REGRST(1'b0));
end endgenerate
IDELAYE2 #(.IDELAY_TYPE("FIXED"),.IDELAY_VALUE(16),.REFCLK_FREQUENCY(200.0)) idel_ctl(
 .IDATAIN(ETH_RXCTL),.DATAOUT(rxctl_delay),.DATAIN(1'b0),.C(1'b0),
 .CE(1'b0),.INC(1'b0),.CINVCTRL(1'b0),.CNTVALUEIN(5'd0),.CNTVALUEOUT(),
 .LD(1'b0),.LDPIPEEN(1'b0),.REGRST(1'b0));
wire [15:0] mdio_reg0,mdio_reg1,mdio_reg17,mdio_reg26; wire[4:0]mdio_last_reg;
mdio_scanner phy_scan(.clk(clk125),.rst(core_rst),.mdc(ETH_MDC),.mdio(ETH_MDIO),
 .reg0(mdio_reg0),.reg1(mdio_reg1),.reg17(mdio_reg17),.reg26(mdio_reg26),.last_reg(mdio_last_reg));

wire ddr_init_done,ddr_pll_locked,ddr_user_clk,ddr_user_rst;
wire [28:0] cap_axi_awaddr,cap_axi_araddr;
wire [1:0] cap_axi_awburst,cap_axi_arburst,cap_axi_bresp,cap_axi_rresp;
wire [2:0] cap_axi_awid,cap_axi_arid,cap_axi_bid,cap_axi_rid;
wire [7:0] cap_axi_awlen,cap_axi_arlen;
wire [2:0] cap_axi_awsize,cap_axi_arsize;
wire cap_axi_awready,cap_axi_awvalid,cap_axi_bready,cap_axi_bvalid;
wire [127:0] cap_axi_wdata,cap_axi_rdata;
wire cap_axi_wlast,cap_axi_wready,cap_axi_wvalid;
wire [15:0] cap_axi_wstrb;
wire cap_axi_arready,cap_axi_arvalid,cap_axi_rlast,cap_axi_rready,cap_axi_rvalid;
mig_7series_0 dram(
 .ddr3_dq(ddr3_dq),.ddr3_dqs_n(ddr3_dqs_n),.ddr3_dqs_p(ddr3_dqs_p),
 .ddr3_addr(ddr3_addr),.ddr3_ba(ddr3_ba),.ddr3_ras_n(ddr3_ras_n),
 .ddr3_cas_n(ddr3_cas_n),.ddr3_we_n(ddr3_we_n),.ddr3_reset_n(ddr3_reset_n),
 .ddr3_ck_p(ddr3_ck_p),.ddr3_ck_n(ddr3_ck_n),.ddr3_cke(ddr3_cke),
 .ddr3_dm(ddr3_dm),.ddr3_odt(ddr3_odt),.sys_clk_i(ddr200),
 .ui_clk(ddr_user_clk),.ui_clk_sync_rst(ddr_user_rst),
 .mmcm_locked(ddr_pll_locked),.aresetn(HOLD_MIG_RESET ? 1'b0 : ddr_ref_locked),
 .app_sr_req(1'b0),.app_ref_req(1'b0),.app_zq_req(1'b0),
 .app_sr_active(),.app_ref_ack(),.app_zq_ack(),
 .s_axi_awid(cap_axi_awid),.s_axi_awaddr(cap_axi_awaddr),
 .s_axi_awlen(cap_axi_awlen),.s_axi_awsize(cap_axi_awsize),
 .s_axi_awburst(cap_axi_awburst),.s_axi_awlock(1'b0),
 .s_axi_awcache(4'b0011),.s_axi_awprot(3'b000),.s_axi_awqos(4'b0000),
 .s_axi_awvalid(cap_axi_awvalid),.s_axi_awready(cap_axi_awready),
 .s_axi_wdata(cap_axi_wdata),.s_axi_wstrb(cap_axi_wstrb),
 .s_axi_wlast(cap_axi_wlast),.s_axi_wvalid(cap_axi_wvalid),
 .s_axi_wready(cap_axi_wready),.s_axi_bready(cap_axi_bready),
 .s_axi_bid(cap_axi_bid),.s_axi_bresp(cap_axi_bresp),.s_axi_bvalid(cap_axi_bvalid),
 .s_axi_arid(cap_axi_arid),.s_axi_araddr(cap_axi_araddr),
 .s_axi_arlen(cap_axi_arlen),.s_axi_arsize(cap_axi_arsize),
 .s_axi_arburst(cap_axi_arburst),.s_axi_arlock(1'b0),
 .s_axi_arcache(4'b0011),.s_axi_arprot(3'b000),.s_axi_arqos(4'b0000),
 .s_axi_arvalid(cap_axi_arvalid),.s_axi_arready(cap_axi_arready),
 .s_axi_rready(cap_axi_rready),.s_axi_rid(cap_axi_rid),
 .s_axi_rdata(cap_axi_rdata),.s_axi_rresp(cap_axi_rresp),
 .s_axi_rlast(cap_axi_rlast),.s_axi_rvalid(cap_axi_rvalid),
 .init_calib_complete(ddr_init_done),.device_temp(),
 .sys_rst(HOLD_MIG_RESET ? 1'b0 : ddr_ref_locked));

wire [7:0] unused_led; wire [31:0] debug_bus;
(* ASYNC_REG = "TRUE" *) reg [1:0] ddr_done_sync=0,ddr_error_sync=0;
reg [27:0] ddr_calib_timeout=0;
wire ddr_init_error=&ddr_calib_timeout && !ddr_done_sync[1];
always @(posedge clk125) begin
 if(core_rst) begin
  ddr_done_sync<=0;ddr_error_sync<=0;ddr_calib_timeout<=0;
 end
 else begin
  ddr_done_sync<={ddr_done_sync[0],ddr_init_done};
  ddr_error_sync<={ddr_error_sync[0],ddr_init_error};
  if(!ddr_done_sync[1] && !(&ddr_calib_timeout))
   ddr_calib_timeout<=ddr_calib_timeout+1'b1;
 end
end
wire [31:0] backend_sample_rate,backend_depth,backend_read_index;
wire [63:0] backend_channel_mask;
wire [63:0] backend_trigger_value,backend_trigger_mask;
wire [2:0] backend_trigger_mode;
wire [7:0] backend_pretrigger_percent;
wire backend_arm_pulse,backend_stop_pulse,backend_read_req;
wire backend_armed,backend_triggered,backend_done,backend_error;
wire [31:0] backend_sample_count;
wire [63:0] backend_read_data;
wire backend_read_valid;
wire [31:0] core_status={26'd0,backend_error,1'b0,ddr_error_sync[1],
                         ddr_done_sync[1],mdio_reg1[2],1'b1};
eth_echo_core #(.TARGET("XILINX"),.EXTERNAL_CAPTURE(1),
 .CHANNELS(64),
 .PWM_CHANNELS(8),
 .DIAGNOSTIC_BEACON(DIAGNOSTIC_BEACON),
 .CAPABILITIES(32'h0000001f)) core(
 .clk(clk125),.clk90(clk125_90),.rst(core_rst),.sample_clk(clk200),.sample_rst(rst200),
 .btnu(1'b0),.btnl(1'b0),.btnd(1'b0),.btnr(1'b0),.btnc(1'b0),
 .sw(la_in[7:0]),.logic_inputs(la_in),.led(unused_led),.pwm_out(pwm_out),
 .status_flags(core_status),.debug_bus(debug_bus),
 .backend_sample_rate(backend_sample_rate),.backend_depth(backend_depth),
 .backend_channel_mask(backend_channel_mask),
 .backend_trigger_value(backend_trigger_value),
 .backend_trigger_mask(backend_trigger_mask),
 .backend_trigger_mode(backend_trigger_mode),
 .backend_pretrigger_percent(backend_pretrigger_percent),
 .backend_arm_pulse(backend_arm_pulse),.backend_stop_pulse(backend_stop_pulse),
 .backend_read_req(backend_read_req),.backend_read_index(backend_read_index),
 .backend_armed(backend_armed),.backend_triggered(backend_triggered),
 .backend_done(backend_done),.backend_sample_count(backend_sample_count),
 .backend_read_data(backend_read_data),.backend_read_valid(backend_read_valid),
 .phy_rx_clk(ETH_RXCK),.phy_rxd(rxd_delay),.phy_rx_ctl(rxctl_delay),
 .phy_tx_clk(ETH_TXCK),.phy_txd(ETH_TXD),.phy_tx_ctl(ETH_TXCTL),
 .phy_reset_n(ETH_nRST),.phy_int_n(1'b1),.phy_pme_n(1'b1),
 .uart_rxd(1'b1),.uart_txd());

ddr_capture_engine #(.SAMPLE_WIDTH(64)) capture_engine(
 .ctrl_clk(clk125),.ctrl_rst(core_rst),.sample_clk(clk200),
 .sample_rst(rst200),.mem_clk(ddr_user_clk),.mem_rst(ddr_user_rst),
 .mem_init_done(ddr_init_done),.logic_inputs(la_in),
 .cfg_sample_rate(backend_sample_rate),.cfg_depth(backend_depth),
 .cfg_channel_mask(backend_channel_mask),
 .cfg_trigger_value(backend_trigger_value),
 .cfg_trigger_mask(backend_trigger_mask),.cfg_trigger_mode(backend_trigger_mode),
 .cfg_pretrigger_percent(backend_pretrigger_percent),
 .arm_pulse(backend_arm_pulse),.stop_pulse(backend_stop_pulse),
 .read_req(backend_read_req),.read_index(backend_read_index),
 .armed(backend_armed),.triggered(backend_triggered),.done(backend_done),
 .error(backend_error),.sample_count(backend_sample_count),
 .read_data(backend_read_data),.read_valid(backend_read_valid),
 .m_axi_awaddr(cap_axi_awaddr),.m_axi_awburst(cap_axi_awburst),
 .m_axi_awid(cap_axi_awid),.m_axi_awlen(cap_axi_awlen),
 .m_axi_awready(cap_axi_awready),.m_axi_awsize(cap_axi_awsize),
 .m_axi_awvalid(cap_axi_awvalid),.m_axi_bid(cap_axi_bid),
 .m_axi_bready(cap_axi_bready),.m_axi_bresp(cap_axi_bresp),
 .m_axi_bvalid(cap_axi_bvalid),.m_axi_wdata(cap_axi_wdata),
 .m_axi_wlast(cap_axi_wlast),.m_axi_wready(cap_axi_wready),
 .m_axi_wstrb(cap_axi_wstrb),.m_axi_wvalid(cap_axi_wvalid),
 .m_axi_araddr(cap_axi_araddr),.m_axi_arburst(cap_axi_arburst),
 .m_axi_arid(cap_axi_arid),.m_axi_arlen(cap_axi_arlen),
 .m_axi_arready(cap_axi_arready),.m_axi_arsize(cap_axi_arsize),
 .m_axi_arvalid(cap_axi_arvalid),.m_axi_rdata(cap_axi_rdata),
 .m_axi_rid(cap_axi_rid),.m_axi_rlast(cap_axi_rlast),
 .m_axi_rready(cap_axi_rready),.m_axi_rresp(cap_axi_rresp),
 .m_axi_rvalid(cap_axi_rvalid));
generate if(DEBUG_ILA) begin: debug
ila_system system_ila(
 .clk(clk125),
 .probe0(debug_bus),
 .probe1({11'b0,mdio_reg1[2],rxctl_delay,ddr_pll_locked,
          ddr_error_sync[1],ddr_done_sync[1],core_rst})
);
end endgenerate
endmodule
`default_nettype wire
