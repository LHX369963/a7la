# BRAM capture and Ethernet control acceptance

Validated on the physical A7-LITE board on 2026-07-25 with the host at
`192.168.7.1/24` and the FPGA at `192.168.7.2`.

The RTL8211E receiver needs the FPGA input delay already present in the design.
The transmit side works with the 125 MHz TX clock at zero MMCM phase; adding a
second 90-degree FPGA delay produced one host `rx_error` for every otherwise
valid ARP response because this board's PHY path already supplies the required
TX clock relationship.

Acceptance results:

- 20 consecutive binary INFO transactions completed without retry failure.
- INFO reports 32 logic channels, four PWM channels and the PWM+BRAM capability
  mask (`0x3`).
- A finite 4096-sample, 100 MS/s raw capture completed with zero dropped packets.
- Physical loopbacks were PWM1->CH1, PWM2->CH8, PWM3->CH15 and PWM4->CH30.
- Measured results from the saved capture were 1.000 MHz, 2.016 MHz (the exact
  125 MHz integer-divider result), 3.125 MHz and 5.000 MHz respectively.
- The changing-channel mask was exactly `0x20004081`, matching CH1/8/15/30.
- Implementation closed timing at a 200 MHz acquisition clock and a 125 MHz
  network/control clock before programming.

The exercised host command was equivalent to:

```bash
PYTHONPATH=src python3 -m a7la.cli --host 192.168.7.2 \
  capture run /tmp/a7la-live.a7cap --rate 100000000 --samples 4096 \
  --channels 1,8,15,30 --overwrite
```
