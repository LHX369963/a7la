# Connected acceptance, 2026-07-26

The compact Ethernet/BRAM image was built with Vivado 2026.1 and programmed
over volatile JTAG.

## Build

- DRC errors: 0
- setup WNS: +0.147 ns
- hold WHS: +0.058 ns
- failed or unrouted nets: 0
- bitstream SHA-256:
  `f31ce44eb222fa706560ccb443412bd36e72b7909edf2806291f73b44e1762c1`

## Physical loopback

The user moved the two previously unknown loopbacks before this run. A
4096-sample, 100 MS/s Ethernet capture identified:

| Output | Input | Programmed | Measured |
|---|---|---:|---:|
| PWM1 | CH1 | 1 MHz, 50% | 1.000 MHz, 48.95% |
| PWM2 | CH8 | 2 MHz, 25% | 2.016 MHz, 26.20% |
| PWM3 | CH18 | 2.5 MHz, 30% | 2.500 MHz, 30.00% |
| PWM4 | CH30 | 4 MHz, 40% | 4.032 MHz, 39.58% |

The small frequency and duty quantization on PWM2/PWM4 is consistent with
integer 125 MHz PWM periods and the bounded capture window.

## Capture modes

- Raw Buffer: 4096 samples at 50 MS/s, complete, zero dropped packets.
- RLE Buffer: 4096 samples at 100 MS/s, complete, zero dropped packets.
- Stream: 50,303 samples at 1 MS/s, terminal received, complete, zero dropped
  packets.
- Long Stream: 60,000,013 samples at 1 MS/s over 60 seconds, terminal
  received, complete, zero application or kernel UDP loss.
- Peak Stream: 20,002,731 samples at 20 MS/s over one second, terminal
  received, complete, zero application or kernel UDP loss.
- Release Stream: 20,002,985 samples at 20 MS/s over one second after the
  partial-capture persistence change, complete with zero dropped packets.
- Interrupted Stream: SIGINT after one second at 1 MS/s retained 916,067
  samples, received a clean terminal packet, recorded zero loss and wrote
  `complete=false`, `interrupted=true`.
- Final FPGA status: capture complete, all four PWM outputs enabled, error
  count zero.

The saved Stream manifest included `terminal_received=true`. The host and RTL
regressions cover out-of-order blocks, missing terminators, partial final
blocks and exact-boundary termination. The current packetizer carries 336
samples per full datagram.

## Sustained-load boundary

The earlier USB-hub setup stopped transmitting after roughly 12-16 seconds at
10/20 MS/s. After both board USB-C ports were connected directly to the
computer, the same full DDR system image completed the gate:

- requested mode: 32-channel raw Stream at 20 MS/s for 60 seconds
- retained samples: 1,199,992,649
- raw bytes: 4,799,970,596
- terminal packet: received
- application-reported dropped packets: 0
- NIC RX errors/drops added during the run: 0
- kernel `UdpInErrors`, `UdpRcvbufErrors`, `UdpInCsumErrors` added: 0
- final FPGA error count: 0

The board remained responsive after the run. XADC reported 65.8 C,
VCCINT 1.006 V, VCCAUX 1.798 V and VCCBRAM 1.006 V.

## DDR acceptance

After a cold cycle with direct USB-C connections, the full system configured
with `End of startup status: HIGH`, reported 536,870,912 DDR bytes and
`ddr_calibrated=true`.

The dedicated AXI test twice wrote and read 33,554,432 address-dependent
128-bit words, covering `0x00000000` through `0x1ffffff0`. All 4096 samples in
each post-test ILA snapshot showed:

- calibration complete and MMCM locked
- UI reset deasserted
- `done=1`, `failed=0`
- `error_count=0`
- final index `0x01ffffff`

The full system then completed 1,048,576-sample, all-channel Buffer captures
at both 100 and 200 MS/s. Each produced exactly 4,194,304 raw bytes, a complete
manifest, zero dropped packets and FPGA error count zero. PWM1..PWM4 loopbacks
on CH1, CH8, CH18 and CH30 measured at their expected frequencies in both
captures.

The same images failed or stalled through the former powered USB hub. Direct
computer connections removed both the DDR startup and sustained-Stream
failures, locating the prior boundary in the hub/power path.
