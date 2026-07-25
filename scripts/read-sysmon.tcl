open_hw_manager
connect_hw_server
open_hw_target

set device [lindex [get_hw_devices xc7a35t*] 0]
if {$device eq ""} {
    error "XC7A35T not found"
}

refresh_hw_device $device
set sysmon [lindex [get_hw_sysmons -of_objects $device] 0]
if {$sysmon eq ""} {
    error "system monitor not found"
}

refresh_hw_sysmon $sysmon
foreach property {TEMPERATURE VCCINT VCCAUX VCCBRAM} {
    puts "A7LA_SYSMON_$property=[get_property $property $sysmon]"
}

close_hw_manager
exit
