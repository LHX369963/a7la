set dir [file normalize [file dirname [info script]]]
set out $dir/build/test-1600-sg2
file delete -force $out
file mkdir $out
file mkdir $out/ip

# MIG refuses to generate the required 4:1 topology for -2, so generate the
# supported 4:1 template in a disposable -3 project, patch it, and then compile
# those plain RTL sources against the physically fitted -2 device.
create_project -force mig_template $out/gen -part xc7a35t-fgg484-3
set_property target_language Verilog [current_project]
create_ip -name mig_7series -vendor xilinx.com -library ip -version 4.2 \
    -module_name mig_7series_0 -dir $out/ip
set_property CONFIG.XML_INPUT_FILE $dir/mig-1066.prj \
    [get_ips mig_7series_0]
generate_target all [get_ips mig_7series_0]
exec python3 $dir/patch_mig1600.py \
    $out/ip/mig_7series_0/mig_7series_0
close_project

create_project -force a7la_ddr3_test_1600 $out -part xc7a35t-fgg484-2
set_property target_language Verilog [current_project]
add_files $dir/ddr3_test_top_1600.v
add_files $dir/axi_memtest.v
set mig_root $out/ip/mig_7series_0/mig_7series_0
set mig_rtl {}
foreach f [split [exec find $mig_root/user_design/rtl -type f -name *.v] "\n"] {
    if {$f ne "" && ![string match "*_sim.v" $f]} {
        lappend mig_rtl $f
    }
}
add_files -norecurse $mig_rtl
add_files -fileset constrs_1 $dir/ddr3_test.xdc
set mig_xdc $mig_root/user_design/constraints/mig_7series_0.xdc
add_files -fileset constrs_1 $mig_xdc
set_property SCOPED_TO_REF mig_7series_0 [get_files $mig_xdc]
set_property top ddr3_test_top [current_fileset]
set_property generic "HOLD_MIG_RESET=0 MEMTEST_WORDS=33554432" \
    [get_filesets sources_1]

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
report_timing_summary -file $out/ddr3_test_1600_full_timing.rpt
report_utilization -file $out/ddr3_test_1600_full_utilization.rpt
report_drc -file $out/ddr3_test_1600_full_drc.rpt
set setup_slack [get_property SLACK \
    [get_timing_paths -delay_type max -max_paths 1]]
set hold_slack [get_property SLACK \
    [get_timing_paths -delay_type min -max_paths 1]]
puts "A7LA_DDR3_1600_SETUP_SLACK=$setup_slack"
puts "A7LA_DDR3_1600_HOLD_SLACK=$hold_slack"
# Artix-7 primitive pulse-width checks are reported in the timing summary but
# are not timing paths accepted by get_timing_paths.  800 MHz CK is outside
# the part specification, so this build is always explicitly experimental.
puts "A7LA_DDR3_1600_PULSE_WIDTH=SEE_TIMING_REPORT"
puts "A7LA_DDR3_1600_UNSUPPORTED_TIMING=1"

write_debug_probes -force $out/ddr3_test_1600_full.ltx
file copy -force \
    $out/a7la_ddr3_test_1600.runs/impl_1/ddr3_test_top.bit \
    $out/ddr3_test_1600_full.bit
puts "A7LA_DDR3_1600_BUILD_OK"
exit
