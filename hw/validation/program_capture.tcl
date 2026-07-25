set origin [file normalize [file dirname [info script]]]
set build_dir [file join $origin build]
set bit_file [file join $build_dir validation.bit]
set ltx_file [file join $build_dir validation.ltx]
set csv_file [file join $build_dir ila_capture.csv]

open_hw_manager
connect_hw_server -allow_non_jtag
set target [lindex [get_hw_targets] 0]
current_hw_target $target
open_hw_target
set device [lindex [get_hw_devices xc7a35t*] 0]
current_hw_device $device
set_property PROGRAM.FILE $bit_file $device
set_property PROBES.FILE $ltx_file $device
program_hw_devices $device
refresh_hw_device $device

set ilas [get_hw_ilas -of_objects $device]
puts "ILA_COUNT=[llength $ilas]"
foreach ila $ilas {
    puts "ILA=$ila"
    puts "PROBES=[get_hw_probes -of_objects $ila]"
    run_hw_ila $ila
    wait_on_hw_ila $ila
    upload_hw_ila_data $ila
}
set data [get_hw_ila_data -of_objects [lindex $ilas 0]]
write_hw_ila_data -force -csv_file $csv_file $data
puts "CAPTURE_CSV=$csv_file"
close_hw_target
disconnect_hw_server
close_hw_manager
exit
