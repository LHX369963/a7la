# LiteDRAM DDR3 subsystem

This directory replaces the Xilinx MIG bring-up path with a generated LiteDRAM
controller for the board's single MT41K256M16TW-107 (512 MiB, x16) device.
The committed core runs the memory at DDR3-800 from the board's 50 MHz clock and
exports a 128-bit AXI port clocked at 100 MHz.

The generated files are retained so an ordinary Vivado build does not need a
Python/LiteX environment. They were generated from:

- LiteDRAM `1b7cc79add189989fb5604a93f59a9837eaa24b8`
- LiteX `93c8d230e2e7e66fa823fb26d3f7fe5e442c72ee`
- `pythondata-cpu-vexriscv` 1.0.1.post407, `VexRiscv_Min.v`

The embedded LiteX BIOS performs JEDEC initialization and PHY training, then
sets `init_done`. `memtest_top.v` performs two complete write/read pattern passes
over 65,536 128-bit locations (2 MiB of verified traffic). It holds the on-board
Ethernet PHY in reset until the test passes, providing a host-observable result:
stable carrier means both calibration and AXI data comparison passed; a periodic
carrier cycle means an explicit initialization or comparison failure.

Build and volatile-load (never writes QSPI):

```bash
scripts/vivado.sh -mode batch -source hw/litedram/build_memtest.tcl
scripts/vivado.sh -mode batch -source hw/litedram/program_memtest.tcl
```

The board pin constraints use SSTL15/DIFF_SSTL15, 0.750 V internal reference,
and `UNTUNED_SPLIT_40` DQ/DQS termination. The board ties DDR3 CS low, so the
generated `ddram_cs_n` output is intentionally left unconnected at the top.
