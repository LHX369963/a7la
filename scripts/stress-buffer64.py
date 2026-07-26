#!/usr/bin/env python3
"""Exercise the complete 64-channel DDR buffer without downloading 512 MiB."""
from __future__ import annotations

import argparse
import json
import struct
import time

from a7la.device import read_status
from a7la.protocol import (
    CaptureConfig,
    Command,
    DataBlock,
    ENCODING_RAW64,
)
from a7la.transport import UdpDevice


DEPTH = 67_108_864
READ = struct.Struct("!IQ")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="192.168.7.2")
    parser.add_argument("--rounds", type=int, default=100)
    parser.add_argument("--timeout", type=float, default=3.0)
    parser.add_argument(
        "--require-changing-mask",
        type=lambda value: int(value, 0),
        default=0,
        help="fail unless each 64-sample probe changes one of these bits",
    )
    args = parser.parse_args()
    if args.rounds < 1:
        parser.error("--rounds must be positive")

    config = CaptureConfig(
        200_000_000,
        DEPTH,
        0xFFFFFFFFFFFFFFFF,
        0,
        0xFFFFFFFFFFFFFFFF,
        0,
        50,
        ENCODING_RAW64,
    )
    started_all = time.monotonic()
    with UdpDevice(args.host, timeout=0.5, retries=8) as device:
        for round_number in range(1, args.rounds + 1):
            device.request(config.command, config.encode())
            capture_id = struct.unpack(
                "!I", device.request(Command.CAPTURE_ARM).payload
            )[0]
            started = time.monotonic()
            deadline = started + args.timeout
            while True:
                status = read_status(device)
                if status.capture_id == capture_id and status.flags & 0x10:
                    break
                if time.monotonic() >= deadline:
                    raise RuntimeError(
                        f"round {round_number}: timeout: {status.as_dict()}"
                    )
                time.sleep(0.005)
            if status.flags & 0x20 or status.captured_samples != DEPTH:
                raise RuntimeError(
                    f"round {round_number}: capture failed: {status.as_dict()}"
                )

            offset = ((round_number * 2_654_435_761) % (DEPTH - 64)) & ~1
            block = DataBlock.decode(
                device.request(
                    Command.CAPTURE_READ,
                    READ.pack(capture_id, offset),
                ).payload
            )
            if block.sample_offset != offset or block.sample_count != 64:
                raise RuntimeError(
                    f"round {round_number}: invalid probe at {offset}"
                )
            values = struct.unpack("<64Q", block.data)
            changed_mask = 0
            for previous, current in zip(values, values[1:]):
                changed_mask |= previous ^ current
            if (
                args.require_changing_mask
                and not changed_mask & args.require_changing_mask
            ):
                raise RuntimeError(
                    f"round {round_number}: expected dynamic input is absent"
                )

            print(
                json.dumps(
                    {
                        "round": round_number,
                        "capture_id": capture_id,
                        "samples": status.captured_samples,
                        "bytes": DEPTH * 8,
                        "seconds": round(time.monotonic() - started, 6),
                        "capture_error": False,
                        "probe_offset": offset,
                        "changed_mask": f"0x{changed_mask:016x}",
                    }
                ),
                flush=True,
            )

    elapsed = time.monotonic() - started_all
    print(
        json.dumps(
            {
                "rounds": args.rounds,
                "all_passed": True,
                "samples": args.rounds * DEPTH,
                "bytes_written": args.rounds * DEPTH * 8,
                "elapsed_seconds": round(elapsed, 3),
            }
        )
    )


if __name__ == "__main__":
    main()
