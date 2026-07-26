#!/usr/bin/env python3
import csv
import sys

if len(sys.argv) not in (2, 3):
    raise SystemExit("usage: analyze_capture.py CAPTURE_CSV [EXPECTED_INDEX]")

with open(sys.argv[1], newline="") as capture_file:
    reader = csv.DictReader(capture_file)
    next(reader)  # Vivado radix declaration
    rows = list(reader)

if not rows:
    raise SystemExit("capture contains no samples")

expected_index = int(sys.argv[2], 0) if len(sys.argv) == 3 else None
for row in rows:
    calibrated = int(row["calib"], 16)
    ui_reset = int(row["ui_rst"], 16)
    done = int(row["done"], 16)
    failed = int(row["failed"], 16)
    locked = int(row["lock"], 16)
    errors = int(row["errors[31:0]"], 16)
    index = int(row["index[31:0]"], 16)
    if (not calibrated or ui_reset or not done or failed or not locked or
            errors or (expected_index is not None and index != expected_index)):
        raise SystemExit(
            "DDR test failed: "
            f"calibrated={calibrated} ui_reset={ui_reset} done={done} "
            f"failed={failed} locked={locked} errors={errors} index={index:#x}"
        )

print(
    f"samples={len(rows)} calibrated={calibrated} ui_reset={ui_reset} "
    f"done={done} failed={failed} locked={locked} errors={errors} "
    f"index={index:#x}"
)
