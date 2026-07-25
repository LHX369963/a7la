set dir [file normalize [file dirname [info script]]]
set root [file normalize $dir/../..]
set eth $root/third_party/verilog-ethernet
if {![info exists DEBUG_ILA]} {set DEBUG_ILA 0}
set out [expr {$DEBUG_ILA ? "$dir/build-debug" : "$dir/build"}]
file mkdir $out
if {$DEBUG_ILA} {
 create_project -in_memory -part xc7a35t-fgg484-2
 set ila_xci $out/ila_inputs/ila_inputs.xci
 if {[file exists $ila_xci]} {
  read_ip $ila_xci
 } else {
  create_ip -name ila -vendor xilinx.com -library ip -module_name ila_inputs \
   -dir $out
  set_property -dict [list CONFIG.C_NUM_OF_PROBES {2} \
   CONFIG.C_PROBE0_WIDTH {32} CONFIG.C_PROBE1_WIDTH {4} \
   CONFIG.C_DATA_DEPTH {4096}] [get_ips ila_inputs]
  generate_target all [get_ips ila_inputs]
 }
 synth_ip [get_ips ila_inputs]
}
set rtl [list \
 $dir/rtl/ethernet_top.v \
 $dir/rtl/mdio_scanner.v \
 $dir/rtl/eth_echo_core.v \
 $root/hw/core/rtl/a7la_control.v \
 $root/hw/core/rtl/pwm_bank.v \
 $root/hw/core/rtl/sample_tick.v \
 $root/hw/core/rtl/bram_capture.v \
 $root/hw/core/rtl/bram_capture_backend.v \
 $root/hw/core/rtl/stream_sampler.v \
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
if {$DEBUG_ILA} {
 read_verilog $rtl
 read_ip $out/ila_inputs/ila_inputs.xci
} else {
 read_verilog $rtl
}
read_xdc $dir/ethernet.xdc
if {$DEBUG_ILA} {
 synth_design -top ethernet_top -part xc7a35t-fgg484-2 -generic DEBUG_ILA=1
} else {
 synth_design -top ethernet_top -part xc7a35t-fgg484-2
}
# The acquisition and network/control domains intentionally communicate only
# through toggle synchronizers and stable configuration/status snapshots.
# Treat them as asynchronous CDC domains instead of imposing the 1 ns
# coincident-edge requirement created by their 125/200 MHz clock ratio.
set_clock_groups -asynchronous \
 -group [get_clocks clk125_mmcm] -group [get_clocks clk200_mmcm]
source $eth/syn/vivado/rgmii_phy_if.tcl
source $eth/syn/vivado/eth_mac_1g_rgmii.tcl
source $eth/syn/vivado/eth_mac_fifo.tcl
source $eth/lib/axis/syn/vivado/axis_async_fifo.tcl
source $eth/lib/axis/syn/vivado/sync_reset.tcl
opt_design
place_design
phys_opt_design
route_design
report_timing_summary -file $out/timing.txt
report_bus_skew -file $out/bus-skew.txt
report_utilization -file $out/utilization.txt
write_checkpoint -force $out/ethernet.dcp
if {$DEBUG_ILA} {write_debug_probes -force $out/ethernet.ltx}
write_bitstream -force $out/ethernet.bit
set setup_slack [get_property SLACK \
 [get_timing_paths -delay_type max -max_paths 1]]
set hold_slack [get_property SLACK \
 [get_timing_paths -delay_type min -max_paths 1]]
if {$setup_slack < 0 || $hold_slack < 0} {error "timing failed"}
puts "A7LA_ETHERNET_BUILD_OK"
