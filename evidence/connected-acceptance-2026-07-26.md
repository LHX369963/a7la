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

The 60-second 20 MS/s exit gate is not accepted. At sustained 10/20 MS/s, the
FPGA stops transmitting after roughly 12-16 seconds and no longer answers
control requests. A timing-clean debug image initially exposes its ILA, but
the Debug Hub becomes unreachable at the same failure. XADC remains readable
afterward and reports 41.8 C, VCCINT 1.006 V, VCCAUX 1.801 V and VCCBRAM
1.007 V. Low-load 1 MS/s remains stable for 60 seconds. This confines the
remaining fault to the board's high-activity core clock/power behavior, not
Stream termination or host disk reconstruction.

## DDR boundary

This evidence does not accept DDR3. With USB-hub auxiliary power connected,
the latest active-MIG system image failed configuration with FPGA
`End of startup status: LOW`. The compact production image then programmed
with startup HIGH and restored Ethernet with error count zero. See
`docs/hardware-audit.md` for the vendor-example, MIG-reset and JTAG isolation
results.
