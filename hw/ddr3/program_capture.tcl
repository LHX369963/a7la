set dir [file normalize [file dirname [info script]]]
set out $dir/build/test
open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target
set dev [lindex [get_hw_devices xc7a35t*] 0]
# The generated debug hub uses USER1 (C_USER_SCAN_CHAIN=1).  Explicitly
# enable that boundary-scan chain; otherwise Vivado can leave the device in
# the chain-mask state inherited from the previously programmed image and
# fail to discover this image's ILA.
set_property BSCAN_SWITCH_USER_MASK 1 $dev
set_property PROGRAM.FILE $out/ddr3_test.bit $dev
set_property PROBES.FILE $out/ddr3_test.ltx $dev
program_hw_devices $dev
exec sleep 3
refresh_hw_device $dev
set ila [lindex [get_hw_ilas -of_objects $dev] 0]
run_hw_ila $ila
wait_on_hw_ila $ila
upload_hw_ila_data $ila
set data [get_hw_ila_data -of_objects $ila]
write_hw_ila_data -force -csv_file $out/ddr3_capture.csv $data
puts "A7LA_DDR3_CAPTURE=$out/ddr3_capture.csv"
close_hw_manager
exit
