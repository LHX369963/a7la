set_property PACKAGE_PIN J19 [get_ports clk_50mhz]
set_property IOSTANDARD LVCMOS33 [get_ports clk_50mhz]
create_clock -period 20.000 [get_ports clk_50mhz]
# Match the independently validated GPIO image's free-running debug clock
# site; MIG uses several neighboring global-clock resources.
set_property LOC BUFGCTRL_X0Y16 [get_cells clk_50mhz_IBUF_BUFG_inst]
set_property PACKAGE_PIN M18 [get_ports {led[0]}]
set_property PACKAGE_PIN N18 [get_ports {led[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[*]}]
