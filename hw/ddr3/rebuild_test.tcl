set dir [file normalize [file dirname [info script]]]
set out $dir/build/test
set hold_mig_reset 0
set memtest_words 65536
set artifact_name ddr3_test
if {$argc >= 1} {
    set hold_mig_reset [lindex $argv 0]
    if {$hold_mig_reset ni {0 1}} {
        error "usage: rebuild_test.tcl ?HOLD_MIG_RESET=0|1? ?MEMTEST_WORDS=65536?"
    }
}
if {$argc >= 2} {
    set memtest_words [lindex $argv 1]
    if {![string is integer -strict $memtest_words] ||
        $memtest_words < 1 || $memtest_words > 33554432} {
        error "MEMTEST_WORDS must be an integer from 1 to 33554432"
    }
}
if {$argc > 2} {
    error "usage: rebuild_test.tcl ?HOLD_MIG_RESET=0|1? ?MEMTEST_WORDS=65536?"
}
if {$hold_mig_reset} {
    set artifact_name ddr3_test_hold_reset
} elseif {$memtest_words == 33554432} {
    set artifact_name ddr3_test_full
}

open_project $out/a7la_ddr3_test.xpr
set_property generic \
    "HOLD_MIG_RESET=$hold_mig_reset MEMTEST_WORDS=$memtest_words" \
    [get_filesets sources_1]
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
report_drc -file $out/${artifact_name}_drc.rpt
set setup_slack [get_property SLACK \
    [get_timing_paths -delay_type max -max_paths 1]]
set hold_slack [get_property SLACK \
    [get_timing_paths -delay_type min -max_paths 1]]
puts "A7LA_DDR3_TEST_SETUP_SLACK=$setup_slack"
puts "A7LA_DDR3_TEST_HOLD_SLACK=$hold_slack"
if {$setup_slack < 0 || $hold_slack < 0} {
    error "timing failed"
}
write_debug_probes -force $out/${artifact_name}.ltx
file copy -force \
    $out/a7la_ddr3_test.runs/impl_1/ddr3_test_top.bit \
    $out/${artifact_name}.bit
puts "A7LA_DDR3_TEST_REBUILD_OK=$artifact_name WORDS=$memtest_words"
exit
