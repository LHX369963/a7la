# Hardware and software audit

Date: 2026-07-26

## Verified on the connected board

| Item | Result | Evidence |
|---|---|---|
| FPGA identity | Pass | Vivado Hardware Manager identifies `xc7a35t_0`, part `xc7a35t` |
| JTAG | Pass | On-board FT232H target `Digilent/210241713407` opens and programs without sudo |
| Vivado | Pass | Vivado 2026.1 BASIC license detects and synthesizes/implements XC7A35T |
| Compatibility libraries | Pass | `~/.local/bin/vivado-2026.1-gui` loads Vivado's Ubuntu 24 ncurses/tinfo compatibility libraries |
| FPGA support files | Pass | `xc7a35t-fgg484-2` part, MIG 7 Series 4.2, ILA 6.2, FIFO Generator and TEMAC definitions are installed |
| Simulation tools | Pass | `xvlog`, `xelab`, and `xsim` are installed |
| 50 MHz oscillator | Pass | The ILA clocked from package pin J19 armed, triggered and captured 4096 samples |
| Synthesis | Pass | 0 errors, 0 critical warnings |
| Implementation | Pass | Routed with no failed nets; timing WNS 13.995 ns and WHS 0.084 ns at 50 MHz |
| Bitstream/JTAG load | Pass | A 2.1 MiB volatile bitstream programs successfully |
| CH1..CH32 pin map | Pass for connected channels | Four external loopbacks were recovered at the expected frequency and duty cycle |
| PWM1..PWM4 pin map | Pass | Internal ILA probes and external loopbacks agree |
| Ethernet physical link | Pass | Host `enp3s0` negotiates 1000BASE-T full duplex with carrier present |
| Ethernet control/data | Pass | INFO/status, PWM, Buffer, RLE and Stream completed through FPGA UDP logic |

## Loopback result

The validation design generated four distinct waveforms and sampled all 32 J10
inputs at 50 MHz:

| Output | J10 output pin | Detected input | Measured result |
|---|---:|---:|---|
| PWM1 | 47 | CH1 | 1 MHz, 50% |
| PWM2 | 48 | CH8 | 2 MHz, 32% |
| PWM3 | 49 | CH15 | 3.125 MHz, 31.25% |
| PWM4 | 50 | CH30 | 5 MHz, 70% |

The raw ILA capture is `hw/validation/build/ila_capture.csv`. On 2026-07-26,
after the user moved the two unknown loopbacks, connected Ethernet capture
identified the current mapping as PWM1->CH1, PWM2->CH8, PWM3->CH18 and
PWM4->CH30.

## Pin assignment

CH1..CH32 uses J10 pins 1-10, 13-28, and 31-36.  PWM1..PWM4 uses
J10 pins 47-50.  The complete package-pin mapping is encoded in
`hw/validation/validation.xdc`.

The selected pins are free FPGA GPIO and do not overlap DDR3, RGMII, QSPI,
JTAG, SD, HDMI, UART, LEDs, or the 50 MHz oscillator.

## Ethernet facts

- PHY: RTL8211E-VB, address 1.
- FPGA interface: 3.3 V RGMII.
- Schematic straps select no PHY-side RX or TX clock delay.
- The production FPGA design must therefore implement and constrain the RGMII
  clock/data skew explicitly.
- The host wired interface has carrier but intentionally has no IPv4 address.
  Wi-Fi retains the default route, so a dedicated static subnet is safe.

## DDR3 facts

- Device: MT41K256M16TW-107.
- Capacity: 256M x 16 = 4 Gibit = 512 MiB.
- Existing constraint file describes a 16-bit, 400 MHz MIG interface.
- MIG 7 Series 4.2 is installed in Vivado.
- The schematic and active package constraints do not contain duplicate pins.
  A second `G3` occurrence in the vendor XDC is commented out.

DDR3 is **not yet functionally accepted**. The vendor DDR example and A7LA
MIG image both lose the JTAG debug hub after MIG activity begins. A diagnostic
build holding MIG in reset remains stable, reports its 200 MHz clock locked and
passes timing (`WNS +0.994 ns`, `WHS +0.053 ns`). The next gate is a true cold
power cycle followed by measurement of `VCC_DDR3` (nominal 1.5 V) and
`VREF_DDR3` (nominal 0.75 V) if calibration still fails. After auxiliary power
was added to the USB hub, the latest active-MIG system image reported FPGA
`End of startup status: LOW`; the compact image immediately reprogrammed with
startup HIGH and restored Ethernet. Hub-side auxiliary power therefore did
not remove the board-side startup/power boundary.

## Electrical limitations

- The present test uses direct 3.3 V LVCMOS FPGA pins.
- There is no general-purpose overvoltage, 5 V tolerance, ESD front end, or
  adjustable input threshold.
- PWM drive is limited to 4 mA with slow slew for validation.
- J10 provides ground on pins 12, 30, and 42, but a future high-speed probe
  front end still needs short, distributed return paths.
- Until the front-end board exists, only known-safe 3.3 V sources may be
  connected.

## Available but not yet accepted

- DDR3 data integrity and sustained bandwidth.
- 100/200 MHz simultaneous input timing across all 32 channels.
- Long-duration packet-loss-free Ethernet streaming.
- QSPI persistent boot.  Development remains JTAG-volatile.
