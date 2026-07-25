set dir [file normalize [file dirname [info script]]]
set out $dir/build/mig
file mkdir $out
file mkdir $out/ip
create_project -force a7la_mig $out -part xc7a35t-fgg484-2
create_ip -name mig_7series -vendor xilinx.com -library ip -version 4.2 -module_name mig_7series_0 -dir $out/ip
set_property CONFIG.XML_INPUT_FILE $dir/mig.prj [get_ips mig_7series_0]
generate_target all [get_ips mig_7series_0]
create_ip_run [get_ips mig_7series_0]
launch_runs mig_7series_0_synth_1 -jobs 4
wait_on_run mig_7series_0_synth_1
report_property [get_ips mig_7series_0] -file $out/mig-properties.txt
puts "A7LA_MIG_GENERATED"
exit
