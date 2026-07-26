# Development plan

The implemented default has since advanced to 64 finite-capture channels,
eight PWM outputs and DDR3-1066. The 32-channel gates below are retained as
the historical baseline and Stream remains limited to CH1..CH32.

## Current status

Phases 1 through 6 have connected evidence. Raw and RLE Buffer capture,
explicit Stream termination, all four PWM outputs, 32-channel sampling and
the public CLI are connected-passed. With both board USB-C ports connected
directly to the computer, the DDR system starts and calibrates. A full 512 MiB
address-dependent write/read test completed with zero errors. One-million
sample Buffer captures passed at both 100 and 200 MS/s. A 60-second,
32-channel 20 MS/s Stream retained 1,199,992,649 samples with an explicit
terminal packet and zero application, protocol, NIC or kernel UDP loss.

## Target for the first usable version

- 32 logic inputs on the fixed J10 assignment.
- Four independent PWM outputs on J10 pins 47-50.
- JTAG-only FPGA loading during development.
- Ethernet discovery, configuration, status, capture and data transfer.
- BRAM bring-up capture followed by 512 MiB DDR3 deep capture.
- Internal sampling rates of 1, 2, 4, 5, 10, 20, 25, 40, 50, 100 and
  200 MHz.
- Pattern/level/edge trigger with configurable pre-trigger percentage.
- Ordinary Buffer, RLE Buffer and incremental Stream modes.
- Python CLI with capture preservation, measurement, search, export and
  protocol decoding behavior modelled after `dl16-cli`.

## Architecture

```text
J10 inputs -> input registers -> channel mask -> trigger/RLE -> capture DMA
                                   |                         |
                                   +-> Stream packetizer     +-> BRAM/DDR3

J10 PWM <- four NCO/counter PWM engines

RTL8211E <-> RGMII MAC <-> ARP/IPv4/UDP <-> control and data endpoints
```

Initial network defaults:

- Host: `192.168.7.1/24`
- FPGA: `192.168.7.2/24`
- UDP control: 47000
- UDP data: 47001

Every packet and command will carry a protocol version and session identifier.
Data packets will additionally carry a sequence number, sample offset, channel
mask, sample rate, payload length and checksum.  Buffered reads will support
missing-block retransmission.

## Phase 1: reproducible foundation

- Initialize the repository and deterministic Vivado batch build.
- Preserve the completed JTAG/ILA validation as a regression target.
- Add host Python virtual environment and unit-test configuration.
- Vendor a pinned, permissively licensed RGMII/Ethernet HDL implementation.
- Define the binary wire protocol and golden packet fixtures.
- Add RTL simulations for reset, CDC, counters, FIFO boundaries and malformed
  commands.

Exit gate: clean rebuild from source, protocol tests pass, validation
bitstream still reproduces all four loopbacks.

## Phase 2: RGMII and control plane

- Implement PHY reset and MDIO read access.
- Implement RGMII input/output DDR registers and required clock skew.
- Bring up Ethernet transmit, receive, ARP, IPv4 and UDP.
- Implement discovery, `info`, `status`, `stop`, and register read/write.
- Configure the host's dedicated static address without changing Wi-Fi routes.

Exit gate: repeated host/FPGA request-response, PHY register dump, sequence and
CRC checks, and no packet loss in a bounded control-plane stress test.

## Phase 3: four-channel PWM

- Independent 32/48-bit phase accumulators or period/high counters.
- 1 Hz through 20 MHz target range.
- 0 through 100% duty, start/stop and static-low/static-high states.
- Glitch-free parameter updates at period boundaries.
- CLI: `a7la pwm start|stop|status`.

Exit gate: the hidden loopbacks are rediscovered through the Ethernet API and
their frequency/duty measurements match the programmed values.

## Phase 4: BRAM capture MVP

- 32-channel simultaneous sampling.
- Channel mask and packed sample format.
- Immediate capture and finite depth.
- Rising, falling, either, high and low triggers.
- Multi-channel level/pattern trigger.
- Configurable pre/post-trigger split.
- Ethernet download with gap detection and retry.

Exit gate: CH1/CH8/CH18/CH30 PWM loopbacks are captured and measured without
ILA or Vivado Hardware Manager.

## Phase 5: DDR3

- Generate and constrain MIG for MT41K256M16TW-107.
- Repeated calibration at cold and warm resets.
- Walking-one/zero, address-line, pseudorandom burst and full-range tests.
- CDC-safe capture DMA and circular pre-trigger buffer.
- Expose detected DDR capacity and calibration state in `info`.

Exit gate: repeated full-memory tests pass and 32-channel 100 MHz capture is
read back without corruption.

Status: connected-passed for two full-range tests and 100/200 MS/s bounded
captures.

## Phase 6: performance modes

- Buffer at 100 MHz, then 200 MHz after timing and hardware validation.
- Vector RLE preserving exact channel alignment.
- Incremental Stream with explicit dropped-packet accounting.
- Target full-width Stream rate: 20 MHz (80 MB/s payload).
- Optional selected-channel packing for higher per-channel Stream rates.
- Flow control and safe stop/interrupt handling.

Exit gate: 60-second 32-channel/20 MHz Stream run without unreported loss;
bounded 32-channel/200 MHz DDR capture passes loopback checks.

Status: connected-passed.

## Phase 7: host feature parity

- Commands: `list`, `info`, `pwm`, `capture run`, `capture stream`,
  `measure`, `search`, `filter`, `export`, `decode`, and persistent `session`.
- Capture directory containing `manifest.json`, raw transport data and packed
  channel files.
- CSV, edge CSV, VCD and sigrok bridge.
- Native UART, I2C and SPI decoding; other protocols through sigrok.
- Refuse overwrite unless explicitly requested.
- Preserve aligned partial Stream data after Ctrl-C.

Exit gate: automated tests and connected acceptance matrix cover every public
command.

## Phase 8: deployment

- Keep JTAG loading as the default until all connected tests pass.
- Add a recovery-tested QSPI image only after explicit approval.
- Package the Python CLI and udev/network setup.
- Document front-end voltage, grounding and bandwidth requirements.

No QSPI erase or write is part of the earlier phases.
