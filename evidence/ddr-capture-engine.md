# DDR capture-engine evidence

Date: 2026-07-25 (Asia/Shanghai)

## Implemented path

- 32-bit samples are registered and triggered in the 200 MHz sample domain.
- Four samples are packed into each 128-bit DDR beat.
- A 512-beat asynchronous FIFO crosses into the 100 MHz LiteDRAM user domain.
- The AXI writer emits up to 16-beat bursts, splits at 4 KiB boundaries and
  wraps over the configured circular buffer.
- Finite reads preserve logical order after wrap and cache each 128-bit word
  for its four sequential sample requests.
- The control endpoint aggregates up to 64 samples in one UDP response.

`scripts/xsim-core.sh` covers the trigger/packer, AXI DMA (including wrap and
early stop), three-clock-domain engine, delayed read handshake and the
existing protocol/PWM/BRAM regressions.

## Reproducible full-system build

Command:

```bash
scripts/vivado.sh -mode batch -source hw/system/build.tcl -notrace
```

Result:

- Vivado 2026.1
- DRC errors: 0
- setup WNS: 0.097 ns
- hold WHS: 0.028 ns
- LUTs: 9,388 / 20,800
- registers: 9,700 / 41,600
- block RAM tiles: 23 / 50
- DSPs: 2 / 90
- bitstream SHA-256:
  `7456ddceeddf2b0dea5cc9d70eb108c76721dee27db242758f4a6e6f81346459`

## Connected proof available without the DDR power blocker

The current compact BRAM image was rebuilt from the same controller/backend
interface, programmed over JTAG, and used for a 128-sample immediate capture:

- result: `complete=true`
- raw byte count: 512
- FPGA status: `captured_samples=128`, `error_count=0`
- packet trace request commands:
  `[CAPTURE_CONFIG, CAPTURE_ARM, STATUS, STATUS, CAPTURE_READ, CAPTURE_READ]`

Thus each of the two reads returned 64 consecutive samples; the host rebuilt
the exact requested 128 samples.

## Remaining connected gate

The combined Ethernet/DDR bitstream is not claimed as connected-passed.
Loading it currently causes the board's USB hub and FT232H JTAG adapter to
physically disconnect and re-enumerate after about one second. The compact
image remains stable. This is the documented board-power/reset blocker that
requires a physical supply change before DDR capture can be accepted on the
real board.
