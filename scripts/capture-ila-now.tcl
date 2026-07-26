if {$argc != 2} {
    error "usage: capture-ila-now.tcl PROBES_LTX CAPTURE_CSV"
}

set probes_file [file normalize [lindex $argv 0]]
set capture_file [file normalize [lindex $argv 1]]

open_hw_manager
connect_hw_server
open_hw_target
set device [lindex [get_hw_devices xc7a35t*] 0]
if {$device eq ""} {
    error "XC7A35T not found"
}
set_property BSCAN_SWITCH_USER_MASK 1 $device
set_property PROBES.FILE $probes_file $device
refresh_hw_device $device
set ilas [get_hw_ilas -quiet -of_objects $device]
if {[llength $ilas] == 0} {
    error "no ILA was detected"
}

foreach ila $ilas {
    run_hw_ila $ila
    wait_on_hw_ila $ila
    upload_hw_ila_data $ila
}
set data [get_hw_ila_data -of_objects [lindex $ilas 0]]
write_hw_ila_data -force -csv_file $capture_file $data
puts "A7LA_CAPTURE=$capture_file"
close_hw_manager
exit
