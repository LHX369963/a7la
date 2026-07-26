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
| DDR3 calibration | Pass | Full system and dedicated test images report calibration complete |
| DDR3 full range | Pass | 33,554,432 address-dependent 128-bit words wrote/read with zero errors |
| DDR3 capture | Pass | 1,048,576 samples at both 100 and 200 MS/s read back with zero loss |
| Sustained Stream | Pass | 32-channel 20 MS/s Stream completed for 60 seconds with zero loss |
| Default 64-channel image | Pass | Firmware 0.2 reports 64 inputs/8 PWM; ten 512 MiB captures passed |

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
PWM4->CH30. The eight-PWM default image additionally identified
PWM5->CH54 and PWM6->CH60. PWM7/PWM8 configuration and readback pass, but
their physical loopback wires are not currently present.

## Pin assignment

CH1..CH32 uses J10 pins 1-10, 13-28, and 31-36. CH33..CH64 uses the same
positions on J11. PWM1..PWM4 uses J10 pins 47-50 and PWM5..PWM8 uses J11
pins 47-50. The package-pin mapping is encoded in the relevant XDC.

The selected pins are free FPGA GPIO and do not overlap DDR3, RGMII, QSPI,
JTAG, SD, HDMI, UART, LEDs, or the 50 MHz oscillator.

## Ethernet facts

- PHY: RTL8211E-VB, address 1.
- FPGA interface: 3.3 V RGMII.
- Schematic straps select no PHY-side RX or TX clock delay.
- The production FPGA design must therefore implement and constrain the RGMII
  clock/data skew explicitly.
- The host wired interface uses `192.168.7.1/24` without a gateway. Wi-Fi
  retains the default route.

## DDR3 facts

- Device: MT41K256M16TW-107.
- Capacity: 256M x 16 = 4 Gibit = 512 MiB.
- Existing constraint file describes a 16-bit, 400 MHz MIG interface.
- MIG 7 Series 4.2 is installed in Vivado.
- The schematic and active package constraints do not contain duplicate pins.
  A second `G3` occurrence in the vendor XDC is commented out.

DDR3 is functionally accepted with both board USB-C ports connected directly
to the computer. After a true cold cycle, the full system configured with FPGA
startup HIGH, calibrated 512 MiB DDR3 and restored the 1000BASE-T endpoint.
The dedicated test then wrote and read all 33,554,432 128-bit locations from
address `0x00000000` through `0x1ffffff0`. Its stable ILA result was
`done=1`, `failed=0`, `error_count=0`, `index=0x01ffffff`.

The full-range test build passed timing (`WNS +0.994 ns`, `WHS +0.054 ns`) and
bitstream DRC. The full system subsequently captured and read back 1,048,576
32-bit samples at both 100 and 200 MS/s with complete manifests, zero dropped
packets and hardware error count zero.

Earlier active-MIG and sustained high-rate tests failed while both board
USB-C connections passed through an externally powered USB hub. Direct
computer connections removed both failures. This is strong evidence that the
old boundary was in that USB hub/power path; it was not reproduced after the
wiring change.

## Electrical limitations

- The present test uses direct 3.3 V LVCMOS FPGA pins.
- There is no general-purpose overvoltage, 5 V tolerance, ESD front end, or
  adjustable input threshold.
- PWM drive is limited to 4 mA with slow slew for validation.
- J10 provides ground on pins 12, 30, and 42, but a future high-speed probe
  front end still needs short, distributed return paths.
- The default DDR3-1066/64-channel image targets speed grade `-3` while the fitted
  FPGA is marked `-2`; connected success does not convert this overclock into
  a guaranteed operating point.
- Until the front-end board exists, only known-safe 3.3 V sources may be
  connected.

## Available but not yet accepted

- External dynamic stimulation of every input; the connected test currently
  toggles CH1, CH8, CH18, CH30, CH54 and CH60 while all 64 channels are
  sampled.
- QSPI persistent boot.  Development remains JTAG-volatile.
