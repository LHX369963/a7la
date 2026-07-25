set dir [file normalize [file dirname [info script]]]
set out $dir/build
open_checkpoint $out/system.dcp
set delays [get_cells -hierarchical -filter {
 REF_NAME == IDELAYE2 && NAME !~ dram/*
}]
if {[llength $delays] != 5} {
 error "expected five RGMII IDELAYE2 cells, found [llength $delays]"
}
set_property IDELAY_VALUE 16 $delays
route_design -directive AggressiveExplore
report_timing_summary -file $out/timing.txt
report_bus_skew -file $out/bus-skew.txt
set setup_slack [get_property SLACK \
    [get_timing_paths -delay_type max -max_paths 1]]
set hold_slack [get_property SLACK \
    [get_timing_paths -delay_type min -max_paths 1]]
if {$setup_slack < 0 || $hold_slack < 0} {
 error "timing failed after RGMII delay update"
}
write_checkpoint -force $out/system.dcp
write_bitstream -force $out/system.bit
puts "A7LA_RGMII_DELAY_16_OK"
exit
