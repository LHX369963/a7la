# Default DDR3-1066 / 64-channel connected validation

This report qualified the `xc7a35t-fgg484-3` implementation that is now the
default 64-channel, 200 MSa/s DDR buffer. The physically fitted FPGA is marked
`-2`; therefore this default is an explicit overclock and is not a vendor
speed-grade guarantee.

## Static implementation

- Bitstream: `hw/system/build/system.bit`
- SHA-256:
  `718c8fa000ca93863e5a82aca43e5104e9158c697a3d34c5f46e742afdef6904`
- MIG: DDR3-1066, 16-bit, 128-bit AXI user port
- Setup WNS: `+0.032 ns`
- Hold WHS: `+0.034 ns`
- DRC: no error or critical warning
- J11 CH33..CH64 constraints were checked against the GPIO2 worksheet in
  `硬件资料/A7_LITE_GPIO.xlsx`; the invalid `Y13`/NC assignment found during
  the first implementation was removed.

## Regression

- Python: 30 tests passed.
- RTL/XSim: 12 tests passed, including RAW64 control, 64-bit frontend packing,
  64-bit DMA readback, eight-channel PWM control, and the 512 MiB
  word-capacity boundary.
- An initial 16-beat DMA implementation overflowed after 7,520 of 8,192
  requested samples. A 256-beat/4 KiB writer fixed the sustained-throughput
  failure.

## Connected results

- INFO: firmware 0.2, 64 logic channels, eight PWM channels, 512 MiB DDR.
- STATUS: PHY linked, DDR calibrated, zero protocol errors.
- The CLI accepted, enabled, read back and disabled PWM1..PWM8. STATUS reported
  enable mask `0xff` while all eight were enabled and `0x00` afterward.
- A 200,000-sample default RAW64 capture produced 1,600,000 bytes with no
  dropped packets. Connected loopbacks changed CH1, CH8, CH18, CH30, CH54 and
  CH60; these correspond to PWM1..PWM6. PWM7/PWM8 protocol and RTL operation
  passed, but no remaining physical loopback was present to identify them.
- Full-buffer qualification: five independent 67,108,864-sample captures
  passed. Each wrote exactly 536,870,912 bytes in 0.337 to 0.341 seconds;
  first, middle, and final 64-sample blocks were read back each round.
- Sustained stress: 100 further full-buffer rounds passed, for
  6,710,886,400 samples and 53,687,091,200 bytes written. Final capture ID was
  106, sample count was 67,108,864, and `capture_error` remained false.
- After promoting the eight-PWM image to `hw/system/build/system.bit`, ten
  further full-buffer captures passed: 671,088,640 samples and 5,368,709,120
  bytes written in 3.385 seconds, with dynamic CH1 probes and no capture error.
- Dynamic loopback capture changed exactly CH1, CH8, CH18, and CH30.
  Measurements were approximately 1.000, 2.016, 3.125, and 5.000 MHz.
- Post-stress SysMon: 71.4 C, VCCINT 1.006 V, VCCAUX 1.793 V, VCCBRAM
  1.005 V.

The stress test is reproducible with:

```bash
PYTHONPATH=src python scripts/stress-buffer64.py \
  --rounds 10 --require-changing-mask 0x1
```
