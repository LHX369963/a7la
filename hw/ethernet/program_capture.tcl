set dir [file normalize [file dirname [info script]]]
open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target
set dev [lindex [get_hw_devices xc7a35t*] 0]
set_property PROGRAM.FILE $dir/build/ethernet.bit $dev
set_property PROBES.FILE $dir/build/ethernet.ltx $dev
program_hw_devices $dev
refresh_hw_device $dev
set ila [lindex [get_hw_ilas -of_objects $dev] 0]
run_hw_ila $ila
exec sleep 4
catch {exec ping -c 3 -W 1 192.168.7.2} ping_output
puts "PING=$ping_output"
wait_on_hw_ila $ila
upload_hw_ila_data $ila
set data [get_hw_ila_data -of_objects $ila]
write_hw_ila_data -force -csv_file $dir/build/rgmii_capture.csv $data
puts "RGMII_CAPTURE=$dir/build/rgmii_capture.csv"
close_hw_manager
