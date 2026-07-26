# DDR capture-engine evidence

Date: 2026-07-25 (Asia/Shanghai)

## Implemented path

- 32-bit samples are registered and triggered in the 200 MHz sample domain.
- Four samples are packed into each 128-bit DDR beat.
- A 512-beat asynchronous FIFO crosses into the 100 MHz MIG AXI user domain.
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

## Connected proof

With both board USB-C ports connected directly to the computer, the full MIG
system image starts with FPGA startup HIGH and reports calibration complete.
The dedicated full-range AXI test was run twice with an address-dependent
128-bit pattern over all 33,554,432 locations:

- covered byte addresses: `0x00000000` through `0x1ffffff0`
- stable result: `done=1`, `failed=0`, `error_count=0`
- final word index: `0x01ffffff`
- full-test timing: WNS +0.994 ns, WHS +0.054 ns
- bitstream DRC errors: 0

The production capture path then completed two 1,048,576-sample, 32-channel
captures, one at 100 MS/s and one at 200 MS/s. Each saved exactly 4,194,304
bytes, was marked complete with zero dropped packets and left the FPGA error
count at zero. PWM loopback measurements confirmed sample order and timing.

The full-range build, program, wait and result capture are reproducible with:

```bash
make ddr3-full-test-program
```

After allowing the test to complete, `scripts/capture-ila-now.tcl` reads its
stable result without reprogramming the FPGA.
