set dir [file normalize [file dirname [info script]]]
open_hw_manager
connect_hw_server
open_hw_target
set dev [lindex [get_hw_devices xc7a35t_0] 0]
if {$dev eq ""} {error "XC7A35T not found"}
set_property PROGRAM.FILE $dir/build/memtest.bit $dev
program_hw_devices $dev
refresh_hw_device $dev
puts "A7LA_LITEDRAM_MEMTEST_PROGRAMMED"
close_hw_manager
exit
