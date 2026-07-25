set dir [file normalize [file dirname [info script]]]
set out $dir/build-debug

open_checkpoint $out/system-reoptimized.dcp
disconnect_debug_port dbg_hub/clk
connect_debug_port dbg_hub/clk [get_nets clk_in]
route_design -directive AggressiveExplore
report_timing_summary -file $out/timing-hub-50mhz.txt
write_debug_probes -force $out/system-hub-50mhz.ltx
write_checkpoint -force $out/system-hub-50mhz.dcp
write_bitstream -force $out/system-hub-50mhz.bit

set setup_slack [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
set hold_slack [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
puts "A7LA_DEBUG_SETUP_SLACK=$setup_slack"
puts "A7LA_DEBUG_HOLD_SLACK=$hold_slack"
if {$setup_slack < 0 || $hold_slack < 0} {
    error "debug timing failed"
}
exit
