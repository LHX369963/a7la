# Experimental DDR3-1066 / 64-channel connected validation

This report covers the experimental `xc7a35t-fgg484-3` implementation of the
64-channel, 200 MSa/s DDR buffer. The physically fitted FPGA is marked `-2`;
therefore this image is an experimental overclock and is not a production
speed-grade guarantee.

## Static implementation

- Bitstream: `hw/system/build-1066-64/system64-1066.bit`
- SHA-256:
  `bc9305fa81969821c1f5ca569aeb9efa285be97ce33e87189da18a148b03e989`
- MIG: DDR3-1066, 16-bit, 128-bit AXI user port
- Setup WNS: `+0.031 ns`
- Hold WHS: `+0.056 ns`
- DRC: no error or critical warning
- J11 CH33..CH64 constraints were checked against the GPIO2 worksheet in
  `硬件资料/A7_LITE_GPIO.xlsx`; the invalid `Y13`/NC assignment found during
  the first implementation was removed.

## Regression

- Python: 28 tests passed.
- RTL/XSim: 12 tests passed, including RAW64 control, 64-bit frontend packing,
  64-bit DMA readback, and the 512 MiB word-capacity boundary.
- An initial 16-beat DMA implementation overflowed after 7,520 of 8,192
  requested samples. A 256-beat/4 KiB writer fixed the sustained-throughput
  failure.

## Connected results

- INFO: 64 logic channels, four PWM channels, 512 MiB DDR.
- STATUS: PHY linked, DDR calibrated, zero protocol errors.
- Short RAW64 capture: 8,192/8,192 samples, 65,536 bytes, zero capture error.
- Full-buffer qualification: five independent 67,108,864-sample captures
  passed. Each wrote exactly 536,870,912 bytes in 0.337 to 0.341 seconds;
  first, middle, and final 64-sample blocks were read back each round.
- Sustained stress: 100 further full-buffer rounds passed, for
  6,710,886,400 samples and 53,687,091,200 bytes written. Final capture ID was
  106, sample count was 67,108,864, and `capture_error` remained false.
- Dynamic loopback capture changed exactly CH1, CH8, CH18, and CH30.
  Measurements were approximately 1.000, 2.016, 3.125, and 5.000 MHz.
- Post-stress SysMon: 71.4 C, VCCINT 1.006 V, VCCAUX 1.793 V, VCCBRAM
  1.005 V.

The stress test is reproducible with:

```bash
PYTHONPATH=src python scripts/stress-buffer64.py \
  --rounds 100 --require-changing-mask 0x20020081
```
