# A7LA complete-system pin constraints.
set_property PACKAGE_PIN J19 [get_ports clk_50mhz]
set_property IOSTANDARD LVCMOS33 [get_ports clk_50mhz]
create_clock -name clk_50mhz -period 20.000 [get_ports clk_50mhz]

# LA channel 1..32 maps exactly to J10 pins:
# 1-10, 13-28, 31-36.
set_property PACKAGE_PIN F13 [get_ports {la_in[0]}]
set_property PACKAGE_PIN F14 [get_ports {la_in[1]}]
set_property PACKAGE_PIN E13 [get_ports {la_in[2]}]
set_property PACKAGE_PIN E14 [get_ports {la_in[3]}]
set_property PACKAGE_PIN D14 [get_ports {la_in[4]}]
set_property PACKAGE_PIN D15 [get_ports {la_in[5]}]
set_property PACKAGE_PIN E16 [get_ports {la_in[6]}]
set_property PACKAGE_PIN D16 [get_ports {la_in[7]}]
set_property PACKAGE_PIN D17 [get_ports {la_in[8]}]
set_property PACKAGE_PIN C17 [get_ports {la_in[9]}]
set_property PACKAGE_PIN C13 [get_ports {la_in[10]}]
set_property PACKAGE_PIN B13 [get_ports {la_in[11]}]
set_property PACKAGE_PIN A13 [get_ports {la_in[12]}]
set_property PACKAGE_PIN A14 [get_ports {la_in[13]}]
set_property PACKAGE_PIN C14 [get_ports {la_in[14]}]
set_property PACKAGE_PIN C15 [get_ports {la_in[15]}]
set_property PACKAGE_PIN A15 [get_ports {la_in[16]}]
set_property PACKAGE_PIN A16 [get_ports {la_in[17]}]
set_property PACKAGE_PIN B15 [get_ports {la_in[18]}]
set_property PACKAGE_PIN B16 [get_ports {la_in[19]}]
set_property PACKAGE_PIN F16 [get_ports {la_in[20]}]
set_property PACKAGE_PIN E17 [get_ports {la_in[21]}]
set_property PACKAGE_PIN A18 [get_ports {la_in[22]}]
set_property PACKAGE_PIN A19 [get_ports {la_in[23]}]
set_property PACKAGE_PIN B17 [get_ports {la_in[24]}]
set_property PACKAGE_PIN B18 [get_ports {la_in[25]}]
set_property PACKAGE_PIN B20 [get_ports {la_in[26]}]
set_property PACKAGE_PIN A20 [get_ports {la_in[27]}]
set_property PACKAGE_PIN F19 [get_ports {la_in[28]}]
set_property PACKAGE_PIN F20 [get_ports {la_in[29]}]
set_property PACKAGE_PIN E19 [get_ports {la_in[30]}]
set_property PACKAGE_PIN D19 [get_ports {la_in[31]}]
set_property IOSTANDARD LVCMOS33 [get_ports {la_in[*]}]
# Analyzer inputs are asynchronous to the internal 200 MHz sample clock.
# Their first-stage registers are forced into the IOBs above; there is no
# meaningful external setup/hold relationship to constrain.
set_false_path -from [get_ports {la_in[*]}]

# PWM1..PWM4 maps to J10 pins 47..50.
set_property PACKAGE_PIN D21 [get_ports {pwm_out[0]}]
set_property PACKAGE_PIN G21 [get_ports {pwm_out[1]}]
set_property PACKAGE_PIN C22 [get_ports {pwm_out[2]}]
set_property PACKAGE_PIN B22 [get_ports {pwm_out[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {pwm_out[*]}]
set_property DRIVE 4 [get_ports {pwm_out[*]}]
set_property SLEW SLOW [get_ports {pwm_out[*]}]

# RTL8211E RGMII, PHY address 1
set_property PACKAGE_PIN N22 [get_ports ETH_nRST]
set_property PACKAGE_PIN M22 [get_ports ETH_MDC]
set_property PACKAGE_PIN M20 [get_ports ETH_MDIO]
set_property PACKAGE_PIN K18 [get_ports ETH_RXCK]
set_property PACKAGE_PIN K19 [get_ports ETH_RXCTL]
set_property PACKAGE_PIN M16 [get_ports {ETH_RXD[3]}]
set_property PACKAGE_PIN L16 [get_ports {ETH_RXD[2]}]
set_property PACKAGE_PIN M15 [get_ports {ETH_RXD[1]}]
set_property PACKAGE_PIN L14 [get_ports {ETH_RXD[0]}]
set_property PACKAGE_PIN K17 [get_ports ETH_TXCK]
set_property PACKAGE_PIN N20 [get_ports ETH_TXCTL]
set_property PACKAGE_PIN M13 [get_ports {ETH_TXD[3]}]
set_property PACKAGE_PIN L13 [get_ports {ETH_TXD[2]}]
set_property PACKAGE_PIN L15 [get_ports {ETH_TXD[1]}]
set_property PACKAGE_PIN K16 [get_ports {ETH_TXD[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {ETH_*}]
set_property SLEW FAST [get_ports {ETH_TXCK ETH_TXCTL ETH_TXD[*]}]
# The PHY is strapped for no internal RGMII delay. The design uses a 90-degree
# TX clock and 25-tap IDELAYE2 on RX data/control.
create_clock -name rgmii_rx_clk -period 8.000 [get_ports ETH_RXCK]

# DDR3 pins and electrical properties are generated from hw/ddr3/mig.prj.
