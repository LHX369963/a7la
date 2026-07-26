# DDR3-1600 experiment

This is an unsupported experiment for the board's `XC7A35T-2` and must not
replace the default DDR3-1066 image.

## Result

- DDR clock: 800 MHz (`DDR3-1600`)
- MIG topology: 4:1, 200 MHz UI, 128-bit AXI
- Memory tested per pass: all 512 MiB (`0x02000000` 128-bit words)
- Test endpoint: `index=0x01ffffff`
- Readback errors: 0
- Verified passes:
  - 11 passes with a `-3` implementation
  - 11 passes with an implementation timed and routed for the fitted `-2`
  - 22 complete passes total, including 20 reconfiguration/calibration cycles
- Every verified reconfiguration completed all MIG calibration stages.
- After the `-2` reliability loop, XADC reported 61.9 °C and a 63.9 °C
  session maximum.

The fitted `-2` experiment artifact is:

```text
hw/ddr3/build/test-1600-sg2/ddr3_test_1600_full.bit
SHA256 e1164c3a0d55ad44843f046dae45f9ccdc20d546d2af086f50c5b27be4746fcc

hw/ddr3/build/test-1600-sg2/ddr3_test_1600_full.ltx
SHA256 5eec6dd692cf0395cd7339c4ec497f2f41aadad71c844ec78160532588bb8904
```

The per-cycle evidence is under:

```text
hw/ddr3/build/test-1600/reliability/
hw/ddr3/build/test-1600-sg2/reliability/
```

## Important limitation

The actual `-2` timing report does **not** pass sign-off:

```text
WNS   -0.355 ns, TNS  -1.121 ns, 14 failing setup endpoints
WHS   +0.048 ns
WPWS  -2.500 ns, TPWS -27.920 ns, 85 failing pulse-width endpoints
```

Therefore the test proves that this individual board can calibrate and pass
repeated full-memory tests at 1600 under the observed conditions. It does not
establish production reliability, voltage/temperature margin, or portability
to another board.

## Build

```bash
./scripts/vivado.sh -mode batch \
  -source hw/ddr3/build_test_1600_sg2.tcl
```

`patch_mig1600.py` converts a generated 4:1 DDR3-1066 MIG template to the
1600 experiment, enables the 400 MHz IDELAYCTRL group, and maps the unavailable
fine-delay primitive onto ordinary Artix-7 IDELAY taps with quantized feedback.
