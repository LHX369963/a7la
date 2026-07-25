set dir [file normalize [file dirname [info script]]]
set out $dir/build/test
set hold_mig_reset 0
set artifact_name ddr3_test
if {$argc == 1} {
    set hold_mig_reset [lindex $argv 0]
    if {$hold_mig_reset ni {0 1}} {
        error "usage: rebuild_test.tcl ?HOLD_MIG_RESET=0|1?"
    }
    if {$hold_mig_reset} {
        set artifact_name ddr3_test_hold_reset
    }
} elseif {$argc > 1} {
    error "usage: rebuild_test.tcl ?HOLD_MIG_RESET=0|1?"
}

open_project $out/a7la_ddr3_test.xpr
set_property generic "HOLD_MIG_RESET=$hold_mig_reset" [get_filesets sources_1]
update_compile_order -fileset sources_1
reset_run synth_1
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
report_timing_summary -file $out/${artifact_name}_timing.rpt
report_utilization -file $out/${artifact_name}_utilization.rpt
write_debug_probes -force $out/${artifact_name}.ltx
file copy -force \
    $out/a7la_ddr3_test.runs/impl_1/ddr3_test_top.bit \
    $out/${artifact_name}.bit
puts "A7LA_DDR3_TEST_REBUILD_OK=$artifact_name"
exit
