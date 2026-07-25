set origin [file normalize [file dirname [info script]]]
set build_dir [file join $origin build]
file mkdir $build_dir
file mkdir [file join $build_dir ip]

create_project -force a7la_validation $build_dir -part xc7a35t-fgg484-2
set_property target_language Verilog [current_project]
add_files [file join $origin validation_top.v]
add_files -fileset constrs_1 [file join $origin validation.xdc]
set_property top validation_top [current_fileset]

create_ip -name ila -vendor xilinx.com -library ip -version 6.2 \
    -module_name ila_inputs -dir [file join $build_dir ip]
set_property -dict [list \
    CONFIG.C_NUM_OF_PROBES {2} \
    CONFIG.C_PROBE0_WIDTH {32} \
    CONFIG.C_PROBE1_WIDTH {4} \
    CONFIG.C_DATA_DEPTH {4096} \
    CONFIG.C_INPUT_PIPE_STAGES {0} \
] [get_ips ila_inputs]
generate_target all [get_ips ila_inputs]

launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {
    error "synthesis did not complete"
}
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    error "implementation did not complete"
}

open_run impl_1
report_utilization -file [file join $build_dir utilization.rpt]
report_timing_summary -file [file join $build_dir timing.rpt]
write_debug_probes -force [file join $build_dir validation.ltx]
file copy -force \
    [file join $build_dir a7la_validation.runs impl_1 validation_top.bit] \
    [file join $build_dir validation.bit]
puts "VALIDATION_BIT=[file join $build_dir validation.bit]"
puts "VALIDATION_LTX=[file join $build_dir validation.ltx]"
exit
