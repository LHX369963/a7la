#!/usr/bin/env python3
"""Summarize active J10 logic-analyzer channels in a Vivado ILA CSV."""

from __future__ import annotations

import argparse
import csv
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("csv_file", type=Path)
    parser.add_argument("--clock-hz", type=float, default=50_000_000)
    args = parser.parse_args()

    with args.csv_file.open(newline="") as stream:
        reader = csv.reader(stream)
        header = next(reader)
        next(reader)  # radix row
        rows = list(reader)

    input_column = next(i for i, name in enumerate(header) if name.startswith("la_sync"))
    words = [int(row[input_column], 16) for row in rows]

    for bit in range(32):
        samples = [(word >> bit) & 1 for word in words]
        edges = [i for i in range(1, len(samples)) if samples[i] != samples[i - 1]]
        if not edges:
            continue
        rising = [i for i in edges if samples[i]]
        periods = [right - left for left, right in zip(rising, rising[1:])]
        frequency = 0.0
        if periods:
            frequency = args.clock_hz / (sum(periods) / len(periods))
        duty = 100.0 * sum(samples) / len(samples)
        print(
            f"CH{bit + 1:02d} frequency={frequency:.3f}Hz "
            f"duty={duty:.3f}% edges={len(edges)}"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
