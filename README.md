# A7LA

A 32-channel Ethernet logic analyzer for the MicroPhase A7-LITE
XC7A35T-FGG484 board.

The project is currently in hardware-validation status.  FPGA configuration is
loaded over JTAG only; no QSPI flash is written.

## Fixed external pin assignment

- Logic inputs CH1..CH32: J10 pins 1-10, 13-28, 31-36.
- PWM1..PWM4: J10 pins 47-50.
- Ethernet: the on-board RTL8211E RGMII PHY.
- Capture storage: the on-board 512 MiB, x16 DDR3 device.

See:

- `docs/hardware-audit.md`
- `docs/development-plan.md`
- `hw/validation/`

