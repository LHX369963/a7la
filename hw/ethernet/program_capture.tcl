set dir [file normalize [file dirname [info script]]]
open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target
set dev [lindex [get_hw_devices xc7a35t*] 0]
set_property PROGRAM.FILE $dir/build/ethernet.bit $dev
program_hw_devices $dev
refresh_hw_device $dev
exec sleep 4
catch {exec ping -c 3 -W 1 192.168.7.2} ping_output
puts "PING=$ping_output"
close_hw_manager
