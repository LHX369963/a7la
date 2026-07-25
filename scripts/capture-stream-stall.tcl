if {$argc != 3} {
    error "usage: capture-stream-stall.tcl BITSTREAM PROBES_LTX CAPTURE_CSV"
}

set bit_file [file normalize [lindex $argv 0]]
set probes_file [file normalize [lindex $argv 1]]
set capture_file [file normalize [lindex $argv 2]]

open_hw_manager
connect_hw_server
open_hw_target
set device [lindex [get_hw_devices xc7a35t*] 0]
if {$device eq ""} {
    error "XC7A35T not found"
}

set_property PROGRAM.FILE $bit_file $device
set_property PROBES.FILE $probes_file $device
set_property BSCAN_SWITCH_USER_MASK 1 $device
program_hw_devices $device
after 3000
set_property BSCAN_SWITCH_USER_MASK 1 $device
refresh_hw_device $device

set ila [lindex [get_hw_ilas -of_objects $device] 0]
if {$ila eq ""} {
    error "ILA not found"
}
set probe [lindex [get_hw_probes -of_objects $ila] 0]
if {$probe eq ""} {
    error "32-bit debug probe not found"
}
puts "A7LA_STREAM_STALL_PROBE=$probe"

# debug_bus[0] rises after endpoint TX valid has waited for UDP ready for
# 2^20 cycles (about 8.4 ms at 125 MHz).
set_property TRIGGER_COMPARE_VALUE \
    eq32'bxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx1 $probe
run_hw_ila $ila
wait_on_hw_ila $ila
upload_hw_ila_data $ila
set data [get_hw_ila_data -of_objects $ila]
write_hw_ila_data -force -csv_file $capture_file $data
puts "A7LA_STREAM_STALL_CAPTURE=$capture_file"

close_hw_manager
exit
