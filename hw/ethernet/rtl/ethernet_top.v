`timescale 1ns / 1ps
`default_nettype none
module ethernet_top #(
    parameter integer DEBUG_ILA = 0
)(
    input wire clk_50mhz,
    input wire [31:0] la_in,
    output wire [3:0] pwm_out,
    output wire ETH_nRST,
    output wire ETH_MDC,
    inout wire ETH_MDIO,
    input wire ETH_RXCK,
    input wire ETH_RXCTL,
    input wire [3:0] ETH_RXD,
    output wire ETH_TXCK,
    output wire ETH_TXCTL,
    output wire [3:0] ETH_TXD
);
wire clk_in, clk125_mmcm, clk125_90_mmcm, clk200_mmcm;
wire clk125, clk125_90, clk200, fb, locked;
IBUF clk_ibuf (.I(clk_50mhz), .O(clk_in));
MMCME2_BASE #(
 .BANDWIDTH("OPTIMIZED"), .CLKIN1_PERIOD(20.0),
 .CLKFBOUT_MULT_F(20.0), .DIVCLK_DIVIDE(1),
 .CLKOUT0_DIVIDE_F(8.0), .CLKOUT0_PHASE(0.0),
 .CLKOUT1_DIVIDE(8), .CLKOUT1_PHASE(0.0),
 .CLKOUT2_DIVIDE(5), .CLKOUT2_PHASE(0.0)
) mmcm (
 .CLKIN1(clk_in), .CLKFBIN(fb), .CLKFBOUT(fb), .RST(1'b0), .PWRDWN(1'b0),
 .CLKOUT0(clk125_mmcm), .CLKOUT0B(), .CLKOUT1(clk125_90_mmcm), .CLKOUT1B(),
 .CLKOUT2(clk200_mmcm), .CLKOUT2B(), .CLKOUT3(), .CLKOUT3B(), .CLKOUT4(),
 .CLKOUT5(), .CLKOUT6(), .CLKFBOUTB(), .LOCKED(locked)
);
BUFG b0(.I(clk125_mmcm), .O(clk125));
BUFG b1(.I(clk125_90_mmcm), .O(clk125_90));
BUFG b2(.I(clk200_mmcm), .O(clk200));
wire rst125;
sync_reset #(.N(4)) reset_sync(.clk(clk125), .rst(~locked), .out(rst125));
wire rst200;
sync_reset #(.N(4)) reset_sync_200(.clk(clk200), .rst(~locked), .out(rst200));
// RTL8211E requires reset asserted for at least 10 ms after clocks/power settle.
reg [20:0] phy_reset_count = 0;
always @(posedge clk125) begin
 if (rst125) phy_reset_count <= 0;
 else if (!phy_reset_count[20]) phy_reset_count <= phy_reset_count + 1;
end
wire core_rst = rst125 | ~phy_reset_count[20];
IDELAYCTRL delayctrl(.REFCLK(clk200), .RST(rst125), .RDY());
wire [3:0] rxd_delay;
wire rxctl_delay;
genvar n;
generate for (n=0; n<4; n=n+1) begin: in_delay
 IDELAYE2 #(.IDELAY_TYPE("FIXED"), .IDELAY_VALUE(25), .REFCLK_FREQUENCY(200.0)) idel(
  .IDATAIN(ETH_RXD[n]), .DATAOUT(rxd_delay[n]), .DATAIN(1'b0), .C(1'b0),
  .CE(1'b0), .INC(1'b0), .CINVCTRL(1'b0), .CNTVALUEIN(5'd0), .CNTVALUEOUT(),
  .LD(1'b0), .LDPIPEEN(1'b0), .REGRST(1'b0));
end endgenerate
IDELAYE2 #(.IDELAY_TYPE("FIXED"), .IDELAY_VALUE(25), .REFCLK_FREQUENCY(200.0)) idel_ctl(
 .IDATAIN(ETH_RXCTL), .DATAOUT(rxctl_delay), .DATAIN(1'b0), .C(1'b0),
 .CE(1'b0), .INC(1'b0), .CINVCTRL(1'b0), .CNTVALUEIN(5'd0), .CNTVALUEOUT(),
 .LD(1'b0), .LDPIPEEN(1'b0), .REGRST(1'b0));
wire [15:0] mdio_reg0, mdio_reg1, mdio_reg17, mdio_reg26; wire [4:0] mdio_last_reg;
mdio_scanner phy_scan(.clk(clk125),.rst(core_rst),.mdc(ETH_MDC),.mdio(ETH_MDIO),
 .reg0(mdio_reg0),.reg1(mdio_reg1),.reg17(mdio_reg17),.reg26(mdio_reg26),.last_reg(mdio_last_reg));
wire [7:0] unused_led;
wire [31:0] debug_bus;
wire [31:0] core_status = {30'd0,mdio_reg1[2],1'b1};
eth_echo_core #(.TARGET("XILINX")) core(
 .clk(clk125), .clk90(clk125_90), .rst(core_rst),
 .sample_clk(clk200),.sample_rst(rst200),
 .btnu(1'b0), .btnl(1'b0), .btnd(1'b0), .btnr(1'b0), .btnc(1'b0),
	 .sw(la_in[7:0]),.logic_inputs({32'd0,la_in}),
	 .led(unused_led), .pwm_out(pwm_out),
 .status_flags(core_status), .debug_bus(debug_bus),
 .phy_rx_clk(ETH_RXCK), .phy_rxd(rxd_delay), .phy_rx_ctl(rxctl_delay),
 .phy_tx_clk(ETH_TXCK), .phy_txd(ETH_TXD), .phy_tx_ctl(ETH_TXCTL),
 .phy_reset_n(ETH_nRST), .phy_int_n(1'b1), .phy_pme_n(1'b1),
 .uart_rxd(1'b1), .uart_txd());
generate if(DEBUG_ILA) begin: debug
    ila_inputs ethernet_ila(
     .clk(clk125),
     .probe0(debug_bus),
     .probe1(rxd_delay)
    );
end endgenerate
endmodule
`default_nettype wire
