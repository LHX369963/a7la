set dir [file normalize [file dirname [info script]]]
set out $dir/build
create_project -force a7la_litedram_memtest $out -part xc7a35t-fgg484-2
add_files $dir/memtest_top.v
add_files $dir/generated/litedram_a7la_cpu_min.v
add_files $dir/generated/litedram_a7la_cpu_min_rom.init
add_files $dir/generated/litedram_a7la_cpu_min_sram.init
add_files $dir/vendor/VexRiscv_Min.v
add_files -fileset constrs_1 $dir/board.xdc
add_files -fileset constrs_1 $dir/generated/litedram_a7la_cpu_min.xdc
set_property top top [current_fileset]
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {error "synthesis failed"}
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "implementation failed"}
open_run impl_1
report_timing_summary -file $out/timing.rpt
report_utilization -file $out/utilization.rpt
file copy -force $out/a7la_litedram_memtest.runs/impl_1/top.bit $out/memtest.bit
exit
