################################################################################
# LiteDRAM CDC constraints
#
# The XDC emitted by LiteDRAM uses unscoped attribute filters.  Reading it at
# the system top level would therefore apply the false paths to unrelated A7LA
# logic (including the Ethernet CDC synchronizers).  Keep the generated intent,
# but restrict every collection to the `dram` instance.
################################################################################

set dram_mr_ffs [get_cells -quiet -hierarchical -filter \
    {NAME =~ dram/* && mr_ff == TRUE}]
set_false_path -quiet -to $dram_mr_ffs

set dram_async_ffs [get_cells -quiet -hierarchical -filter \
    {NAME =~ dram/* && (ars_ff1 == TRUE || ars_ff2 == TRUE)}]
set_false_path -quiet -to [get_pins -quiet -filter {REF_PIN_NAME == PRE} \
    -of_objects $dram_async_ffs]

set dram_ars_ff1 [get_cells -quiet -hierarchical -filter \
    {NAME =~ dram/* && ars_ff1 == TRUE}]
set dram_ars_ff2 [get_cells -quiet -hierarchical -filter \
    {NAME =~ dram/* && ars_ff2 == TRUE}]
set_max_delay 2 -quiet \
    -from [get_pins -quiet -filter {REF_PIN_NAME == C} -of_objects $dram_ars_ff1] \
    -to   [get_pins -quiet -filter {REF_PIN_NAME == D} -of_objects $dram_ars_ff2]
