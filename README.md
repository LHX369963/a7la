# A7LA

A 32-channel Ethernet logic analyzer for the MicroPhase A7-LITE
XC7A35T-FGG484 board. Development uses volatile JTAG loading only; no command
in this repository erases or writes QSPI flash.

## Fixed hardware assignment

- Logic inputs CH1..CH32: J10 pins 1-10, 13-28, 31-36.
- PWM1..PWM4: J10 pins 47-50.
- Network: on-board RTL8211E RGMII PHY, `192.168.7.2`, UDP 47000/47001.
- Deep storage: on-board 512 MiB x16 DDR3.

The FPGA pin map, clock, JTAG, RGMII control protocol, all four PWM outputs,
BRAM capture, RLE and incremental Stream have been verified on the connected
board. The compact image is timing-clean and is the current connected-test
image. DDR3 is not yet accepted: both the vendor example and the A7LA MIG
design lose the JTAG debug hub when MIG activity starts, while a diagnostic
image that holds MIG in reset remains stable. See the evidence documents for
the exact verified boundary. Full-width 20 MS/s Stream is accepted for one
second; its 60-second gate remains open because sustained high activity stops
the FPGA core clock domain after roughly 12-16 seconds.

## Reproducible checks

```bash
git submodule update --init --recursive
make test          # Python protocol/capture/CLI tests
make core-test     # Vivado xsim RTL regressions
make validation-bit
make ethernet-bit
make system-bit     # Full system, including the DDR capture engine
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
a7la capture stream stream-dir --rate 20000000 --seconds 10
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
