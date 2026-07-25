# A7LA

A 32-channel Ethernet logic analyzer for the MicroPhase A7-LITE
XC7A35T-FGG484 board. Development uses volatile JTAG loading only; no command
in this repository erases or writes QSPI flash.

## Fixed hardware assignment

- Logic inputs CH1..CH32: J10 pins 1-10, 13-28, 31-36.
- PWM1..PWM4: J10 pins 47-50.
- Network: on-board RTL8211E RGMII PHY, `192.168.7.2`, UDP 47000/47001.
- Deep storage: on-board 512 MiB x16 DDR3.

The four PWM-to-input loopbacks, FPGA pin map, clock, JTAG and baseline timing
have been verified on the connected board. The RGMII build is timing-clean,
but packet acceptance remains blocked by a physical PHY link disagreement; see
`evidence/ethernet-bringup.md`. Unverified functions are never described as
passed in the evidence documents.

## Reproducible checks

```bash
git submodule update --init --recursive
make test          # Python protocol/capture/CLI tests
make core-test     # Vivado xsim RTL regressions
make validation-bit
make ethernet-bit
```

Vivado 2026.1 is invoked through `scripts/vivado.sh`, which loads the bundled
Ubuntu compatibility libraries. Generated bitstreams, projects, captures and
logs are ignored; all build inputs are versioned.

## Host CLI

Install into a virtual environment with `python -m pip install -e .`, or run
from source with `PYTHONPATH=src python -m a7la.cli`.

Connected commands currently defined are `list`, `info`, `status`, and `pwm`.
Offline commands operate on a capture directory without hardware:

```bash
a7la measure capture-dir 1
a7la search capture-dir --channel 1 --edge rising
a7la filter capture-dir selected --start 100 --stop 10000 --channels 1,8
a7la export capture-dir trace.vcd --format vcd
a7la decode capture-dir uart 1 115200
```

Capture directories contain `manifest.json` and `samples.u32le`; interrupted
streams can be retained with an explicit incomplete/loss record.

See `docs/hardware-audit.md`, `docs/development-plan.md`, `docs/protocol.md`,
and the source under `hw/`.
