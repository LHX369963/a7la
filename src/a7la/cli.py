from __future__ import annotations
import argparse
import json
from .protocol import Command, PwmConfig
from .transport import UdpDevice

def parser():
    p = argparse.ArgumentParser(prog="a7la")
    p.add_argument("--host", default="192.168.7.2")
    sub = p.add_subparsers(dest="action", required=True)
    sub.add_parser("info")
    sub.add_parser("status")
    pwm = sub.add_parser("pwm")
    pwm.add_argument("channel", type=int, choices=range(1, 5))
    pwm.add_argument("frequency", type=float)
    pwm.add_argument("duty", type=float)
    pwm.add_argument("--off", action="store_true")
    return p

def main(argv=None):
    args = parser().parse_args(argv)
    with UdpDevice(args.host) as dev:
        if args.action in ("info", "status"):
            cmd = Command.INFO if args.action == "info" else Command.STATUS
            response = dev.request(cmd)
            try: print(json.dumps(json.loads(response.payload), indent=2))
            except (UnicodeDecodeError, json.JSONDecodeError): print(response.payload.hex())
        elif args.action == "pwm":
            if not 0 < args.frequency <= 20_000_000: raise SystemExit("frequency must be 0..20 MHz")
            if not 0 <= args.duty <= 100: raise SystemExit("duty must be 0..100")
            period = max(1, round(50_000_000 / args.frequency))
            high = round(period * args.duty / 100)
            cfg = PwmConfig(args.channel - 1, not args.off, period, high)
            dev.request(Command.PWM_SET, cfg.encode())
            print(f"PWM{args.channel}: {'off' if args.off else 'on'}")
