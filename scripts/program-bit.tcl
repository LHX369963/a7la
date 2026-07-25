if {$argc < 1 || $argc > 3} {
    error "usage: program-bit.tcl BITSTREAM ?PROBES_LTX? ?CAPTURE_CSV?"
}

set bit_file [file normalize [lindex $argv 0]]
set probes_file ""
set capture_file ""
if {$argc >= 2} {
    set probes_file [file normalize [lindex $argv 1]]
}
if {$argc >= 3} {
    set capture_file [file normalize [lindex $argv 2]]
}

open_hw_manager
connect_hw_server
open_hw_target
set device [lindex [get_hw_devices xc7a35t*] 0]
if {$device eq ""} {
    error "XC7A35T not found"
}
set_property BSCAN_SWITCH_USER_MASK 1 $device
set_property PROGRAM.FILE $bit_file $device
if {$probes_file ne ""} {
    set_property PROBES.FILE $probes_file $device
}
program_hw_devices $device
after 3000
set_property BSCAN_SWITCH_USER_MASK 1 $device
for {set attempt 1} {$attempt <= 3} {incr attempt} {
    refresh_hw_device $device
    if {[llength [get_hw_ilas -quiet -of_objects $device]] > 0} {
        break
    }
    if {$attempt < 3} {
        after 1000
        set_property BSCAN_SWITCH_USER_MASK 1 $device
    }
}
puts "A7LA_PROGRAMMED=$bit_file"

set ilas [get_hw_ilas -quiet -of_objects $device]
puts "A7LA_ILA_COUNT=[llength $ilas]"
if {$capture_file ne ""} {
    if {[llength $ilas] == 0} {
        error "capture requested but no ILA was detected"
    }
    foreach ila $ilas {
        run_hw_ila $ila
        wait_on_hw_ila $ila
        upload_hw_ila_data $ila
    }
    set data [get_hw_ila_data -of_objects [lindex $ilas 0]]
    write_hw_ila_data -force -csv_file $capture_file $data
    puts "A7LA_CAPTURE=$capture_file"
}
close_hw_manager
exit
