# A7LA

A 64-channel Ethernet logic analyzer for the MicroPhase A7-LITE
XC7A35T-FGG484 board. Development uses volatile JTAG loading only; no command
in this repository erases or writes QSPI flash.

## Fixed hardware assignment

- Logic inputs CH1..CH32: J10 pins 1-10, 13-28, 31-36.
- Logic inputs CH33..CH64: J11 pins 1-10, 13-28, 31-36.
- PWM1..PWM4: J10 pins 47-50.
- PWM5..PWM8: J11 pins 47-50.
- Network: on-board RTL8211E RGMII PHY, `192.168.7.2`, UDP 47000/47001.
- Deep storage: on-board 512 MiB x16 DDR3.

The default system is 64 channels at up to 200 MSa/s with eight PWM outputs
and a DDR3-1066, 512 MiB finite-capture buffer. It uses a `-3` timing target
even though the fitted FPGA is marked `-2`, so it remains an explicit
overclock rather than a speed-grade guarantee. The current eight-PWM default
image passed ten consecutive full-buffer captures with zero reported overflow;
the preceding 64-channel build passed 100. See the evidence documents for
exact results.

## Reproducible checks

```bash
git submodule update --init --recursive
make test          # Python protocol/capture/CLI tests
make core-test     # Vivado xsim RTL regressions
make validation-bit
make ethernet-bit
make system-bit     # Default 64ch/8-PWM/DDR3-1066 system
make system-program # Build and load the default image over volatile JTAG
make ddr3-full-test-program
```

Vivado 2026.1 is invoked through `scripts/vivado.sh`, which loads the bundled
Ubuntu compatibility libraries. Generated bitstreams, projects, captures and
logs are ignored; all build inputs are versioned.

## Host network

Give the dedicated wired interface `192.168.7.1/24`, without a gateway or
default route. For NetworkManager:

```bash
nmcli connection add type ethernet ifname <interface> con-name a7la \
  ipv4.method manual ipv4.addresses 192.168.7.1/24 \
  ipv4.never-default yes ipv6.method disabled
nmcli connection up a7la
```

Full-width Stream needs a larger UDP receive ceiling:

```bash
sudo install -m 0644 config/90-a7la.conf /etc/sysctl.d/90-a7la.conf
sudo sysctl --system
```

## Host CLI

Install into a virtual environment with `python -m pip install -e .`, or run
from source with `PYTHONPATH=src python -m a7la.cli`.

Connected commands include discovery/status, PWM, raw or RLE finite capture,
loss-aware incremental Stream and session control. Offline commands operate
on a capture directory without hardware:

```bash
a7la pwm 1 1000000 50
a7la capture run capture-dir --rate 100000000 --samples 4096 --rle
a7la capture run capture64 --rate 200000000 --samples 1048576 --channels all
a7la capture stream stream-dir --rate 20000000 --seconds 10
a7la measure capture-dir 1
a7la search capture-dir --channel 1 --edge rising
a7la filter capture-dir selected --start 100 --stop 10000 --channels 1,8
a7la export capture-dir trace.vcd --format vcd
a7la decode capture-dir uart 1 115200
```

Capture directories contain `manifest.json` and either `samples.u32le` or
`samples.u64le`; interrupted streams can be retained with an explicit
incomplete/loss record.

See `docs/hardware-audit.md`, `docs/development-plan.md`, `docs/protocol.md`,
and the source under `hw/`.
