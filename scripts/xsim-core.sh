#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
BUILD="$ROOT/hw/core/build/xsim";mkdir -p "$BUILD";cd "$BUILD"
source /opt/Xilinx/2026.1/Vivado/settings64.sh
export LD_LIBRARY_PATH="/opt/Xilinx/2026.1/Vivado/lib/lnx64.o/Ubuntu/24:${LD_LIBRARY_PATH:-}"
xvlog ../../rtl/*.v ../../tb/*.v
for top in core_tb rle_tb; do
 xelab "$top" -s "${top}_sim"
 xsim "${top}_sim" -runall | tee "../${top}-output.txt"
 grep -q 'A7LA_.*_TB_OK' "../${top}-output.txt"
done
