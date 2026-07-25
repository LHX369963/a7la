# LiteDRAM connected bring-up

Date: 2026-07-25; board: MicroPhase A7-LITE XC7A35T-FGG484-2.

The generated DDR3-800 LiteDRAM controller was loaded through volatile JTAG.
The embedded BIOS completed PHY calibration (`init_done`), after which a custom
128-bit AXI master wrote and read two address-dependent patterns across 65,536
locations. All 131,072 writes and 131,072 reads completed with OKAY responses,
correct `RLAST`, and exact 128-bit data comparison.

The result was physically observed without relying on JTAG debug state: the test
holds RTL8211E `nRST` low until `test_pass`. Host `enp3s0` carrier transitioned
from 0 to 1 about 4.5 seconds after programming and remained continuously high
for a 40-second observation. The failure path instead cycles reset, so a stable
carrier is reachable only from the completed comparison state.

The repository-retained sources were then rebuilt independently and the
resulting image was tested again. Vivado 2026.1 reported WNS 0.261 ns,
WHS 0.059 ns, no failing endpoints, and no DRC errors. The tested bitstream
SHA-256 was `c05252c351eb2d735022e00373b4787f7bba0c0724b36dd6ede1352aaba3ef26`;
carrier again changed from 0 to a stable 1 at the pass state.

A misleading earlier symptom was also resolved: experimental wrappers omitted
the generated `*_rom.init` file, so the VexRiscv executed uninitialized ROM.
All production build scripts explicitly add both generated ROM/SRAM init files.
