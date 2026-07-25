#!/usr/bin/env python3
import csv,sys
with open(sys.argv[1]) as f:
 r=csv.reader(f);header=next(r);next(r);rows=list(r)
row=rows[-1]; status=int(row[3],16); errors=int(row[4],16); index=int(row[5],16)
print(f"calibrated={status&1} ui_reset={(status>>1)&1} done={(status>>2)&1} failed={(status>>3)&1} errors={errors} index={index}")
if not(status&1) or status&2 or not(status&4) or status&8 or errors:raise SystemExit(1)
