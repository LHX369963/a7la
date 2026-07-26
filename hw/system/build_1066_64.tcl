set dir [file normalize [file dirname [info script]]]
set root [file normalize $dir/../..]
set eth $root/third_party/verilog-ethernet
set out $dir/build-1066-64
file mkdir $out
file mkdir $out/ip
create_project -in_memory -part xc7a35t-fgg484-3
set mig_xci $out/ip/mig_7series_0/mig_7series_0.xci
if {[file exists $mig_xci]} {
 set mig_file [open $mig_xci r]
 set mig_text [read $mig_file]
 close $mig_file
 if {[string first "mig-1066.prj" $mig_text] < 0} {
  file delete -force $out/ip/mig_7series_0
 }
}
if {[file exists $mig_xci]} {
 read_ip $mig_xci
} else {
 create_ip -name mig_7series -vendor xilinx.com -library ip -version 4.2 \
  -module_name mig_7series_0 -dir $out/ip
 set_property CONFIG.XML_INPUT_FILE \
  $root/hw/ddr3/mig-1066.prj [get_ips mig_7series_0]
}
generate_target all [get_ips mig_7series_0]
synth_ip [get_ips mig_7series_0]
set rtl [list \
 $dir/a7la_system_top.v \
 $root/hw/ethernet/rtl/mdio_scanner.v $root/hw/ethernet/rtl/eth_echo_core.v \
 $root/hw/core/rtl/a7la_control.v $root/hw/core/rtl/pwm_bank.v \
 $root/hw/core/rtl/sample_tick.v $root/hw/core/rtl/bram_capture.v \
 $root/hw/core/rtl/bram_capture_backend.v \
 $root/hw/core/rtl/stream_sampler.v \
 $root/hw/core/rtl/ddr_capture_frontend.v \
 $root/hw/core/rtl/ddr_capture_dma.v \
 $root/hw/core/rtl/ddr_capture_engine.v \
 $eth/rtl/iddr.v $eth/rtl/oddr.v $eth/rtl/ssio_ddr_in.v $eth/rtl/ssio_ddr_out.v \
 $eth/rtl/rgmii_phy_if.v $eth/rtl/eth_mac_1g_rgmii_fifo.v $eth/rtl/eth_mac_1g_rgmii.v \
 $eth/rtl/eth_mac_1g.v $eth/rtl/axis_gmii_rx.v $eth/rtl/axis_gmii_tx.v \
 $eth/rtl/lfsr.v $eth/rtl/eth_axis_rx.v $eth/rtl/eth_axis_tx.v \
 $eth/rtl/udp_complete.v $eth/rtl/udp_checksum_gen.v $eth/rtl/udp.v \
 $eth/rtl/udp_ip_rx.v $eth/rtl/udp_ip_tx.v $eth/rtl/ip_complete.v $eth/rtl/ip.v \
 $eth/rtl/ip_eth_rx.v $eth/rtl/ip_eth_tx.v $eth/rtl/ip_arb_mux.v \
 $eth/rtl/arp.v $eth/rtl/arp_cache.v $eth/rtl/arp_eth_rx.v $eth/rtl/arp_eth_tx.v \
 $eth/rtl/eth_arb_mux.v \
 $eth/lib/axis/rtl/arbiter.v $eth/lib/axis/rtl/priority_encoder.v \
 $eth/lib/axis/rtl/axis_fifo.v $eth/lib/axis/rtl/axis_async_fifo.v \
 $eth/lib/axis/rtl/axis_async_fifo_adapter.v $eth/lib/axis/rtl/sync_reset.v]
read_verilog $rtl
read_xdc $dir/system.xdc
synth_design -top a7la_system_top -part xc7a35t-fgg484-3
set ddr_clks [get_clocks -quiet -of_objects [get_pins -quiet dram/ui_clk]]
set_clock_groups -asynchronous \
 -group [get_clocks clk125_mmcm] -group [get_clocks clk200_mmcm] \
 -group $ddr_clks
set_property LOC MMCME2_ADV_X0Y1 [get_cells eth_mmcm]
set_property LOC BUFGCTRL_X0Y16 [get_cells eth_b0]
set_property LOC BUFGCTRL_X0Y18 [get_cells eth_b1]
set_property LOC BUFGCTRL_X0Y17 [get_cells eth_b2]
set_property LOC IDELAYCTRL_X0Y1 [get_cells eth_delayctrl]
set_property IODELAY_GROUP A7LA_RGMII [get_cells -hierarchical -filter \
 {NAME =~ eth_delayctrl || NAME =~ rgmii_delay/* || NAME =~ idel_ctl}]
source $eth/syn/vivado/rgmii_phy_if.tcl
source $eth/syn/vivado/eth_mac_1g_rgmii.tcl
source $eth/syn/vivado/eth_mac_fifo.tcl
source $eth/lib/axis/syn/vivado/axis_async_fifo.tcl
source $eth/lib/axis/syn/vivado/sync_reset.tcl
opt_design
place_design -directive ExtraNetDelay_high
phys_opt_design -directive AggressiveExplore
route_design -directive AggressiveExplore
report_timing_summary -file $out/timing.txt
report_bus_skew -file $out/bus-skew.txt
report_utilization -file $out/utilization.txt
report_drc -file $out/drc.txt
write_checkpoint -force $out/system.dcp
write_bitstream -force $out/system64-1066.bit
set setup_slack [get_property SLACK \
 [get_timing_paths -delay_type max -max_paths 1]]
set hold_slack [get_property SLACK \
 [get_timing_paths -delay_type min -max_paths 1]]
if {$setup_slack < 0 || $hold_slack < 0} {error "timing failed"}
puts "A7LA_SYSTEM64_1066_BUILD_OK"
