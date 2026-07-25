# Ethernet bring-up evidence

Date: 2026-07-25

The open-source RGMII/UDP echo image synthesizes, routes and generates a
bitstream for XC7A35T. Routed timing passes at 125 MHz (WNS 0.467 ns before the
debug ILA was added). The RTL8211E is held in reset for more than 10 ms, and the
board's no-delay straps are handled by a 90-degree TX clock and approximately
2 ns of IDELAYE2 on RX data/control.

Connected acceptance is currently blocked below the packet layer:

- MDIO PHY register 0: `0x1140`.
- MDIO PHY register 1: `0x7948` (link status clear, auto-negotiation incomplete).
- RGMII RX clock observed by ILA: 2.5 MHz rather than 125 MHz.
- RX control active-cycle count: zero while the host transmits ARP requests.
- The host interface reports carrier and 1000BASE-T, so the two ends disagree.

No UDP/ARP success is claimed. Recheck the physical cable/port and board RJ45
LED state, then rerun `hw/ethernet/program_capture.tcl` before proceeding.
