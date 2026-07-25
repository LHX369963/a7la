set dir [file normalize [file dirname [info script]]]
set checkpoint $dir/build/system.dcp
if {$argc == 1} {
    set checkpoint [file normalize [lindex $argv 0]]
}
open_checkpoint $checkpoint

puts "MMCMS"
foreach cell [get_cells -hier -filter {REF_NAME =~ MMCME2*}] {
    puts "$cell [get_property LOC $cell]"
}

puts "IDELAYCTRLS"
foreach cell [get_cells -hier -filter {REF_NAME == IDELAYCTRL}] {
    puts "$cell [get_property LOC $cell]"
}

puts "ETH_IDELAYS"
foreach cell [get_cells -hier -filter {REF_NAME == IDELAYE2 && NAME !~ dram/*}] {
    puts "$cell [get_property LOC $cell] [get_property IDELAY_VALUE $cell]"
}

puts "DEBUG_CORES"
foreach core [get_debug_cores] {
    if {[lsearch -exact [list_property $core] C_USER_SCAN_CHAIN] >= 0} {
        puts "$core USER_SCAN_CHAIN=[get_property C_USER_SCAN_CHAIN $core]"
    } else {
        puts $core
    }
}
puts "DEBUG_HUB_CLOCK=[get_nets -quiet -of_objects [get_pins -quiet dbg_hub/clk]]"

exit
