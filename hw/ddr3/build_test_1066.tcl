set dir [file normalize [file dirname [info script]]]
set out $dir/build/test-1066
file mkdir $out
file mkdir $out/ip

# The system default uses this -3 timing target as an explicit overclock of
# the physically fitted -2 device.
create_project -force a7la_ddr3_test_1066 $out -part xc7a35t-fgg484-3
set_property target_language Verilog [current_project]
add_files $dir/ddr3_test_top_1066.v
add_files $dir/axi_memtest.v
add_files -fileset constrs_1 $dir/ddr3_test.xdc
set_property top ddr3_test_top [current_fileset]
set_property generic "HOLD_MIG_RESET=0 MEMTEST_WORDS=33554432" \
    [get_filesets sources_1]

create_ip -name mig_7series -vendor xilinx.com -library ip -version 4.2 \
    -module_name mig_7series_0 -dir $out/ip
set_property CONFIG.XML_INPUT_FILE $dir/mig-1066.prj \
    [get_ips mig_7series_0]
generate_target all [get_ips mig_7series_0]

create_ip -name ila -vendor xilinx.com -library ip -version 6.2 \
    -module_name ila_ddr -dir $out/ip
set_property -dict [list \
    CONFIG.C_NUM_OF_PROBES {3} \
    CONFIG.C_PROBE0_WIDTH {32} \
    CONFIG.C_PROBE1_WIDTH {32} \
    CONFIG.C_PROBE2_WIDTH {32} \
    CONFIG.C_DATA_DEPTH {4096}] [get_ips ila_ddr]
generate_target all [get_ips ila_ddr]

launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {
    error "synthesis failed"
}

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    error "implementation failed"
}

open_run impl_1
report_timing_summary -file $out/ddr3_test_1066_full_timing.rpt
report_utilization -file $out/ddr3_test_1066_full_utilization.rpt
report_drc -file $out/ddr3_test_1066_full_drc.rpt
set setup_slack [get_property SLACK \
    [get_timing_paths -delay_type max -max_paths 1]]
set hold_slack [get_property SLACK \
    [get_timing_paths -delay_type min -max_paths 1]]
puts "A7LA_DDR3_1066_SETUP_SLACK=$setup_slack"
puts "A7LA_DDR3_1066_HOLD_SLACK=$hold_slack"
if {$setup_slack < 0 || $hold_slack < 0} {
    error "timing failed"
}

write_debug_probes -force $out/ddr3_test_1066_full.ltx
file copy -force \
    $out/a7la_ddr3_test_1066.runs/impl_1/ddr3_test_top.bit \
    $out/ddr3_test_1066_full.bit
puts "A7LA_DDR3_1066_BUILD_OK"
exit
