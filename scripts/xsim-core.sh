#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
BUILD="$ROOT/hw/core/build/xsim"
mkdir -p "$BUILD"
cd "$BUILD"
# shellcheck disable=SC1091
source /opt/Xilinx/2026.1/Vivado/settings64.sh
export LD_LIBRARY_PATH="/opt/Xilinx/2026.1/Vivado/lib/lnx64.o/Ubuntu/24:${LD_LIBRARY_PATH:-}"
xvlog ../../rtl/pwm_bank.v ../../rtl/bram_capture.v ../../tb/core_tb.v
xelab core_tb -s core_tb_sim
xsim core_tb_sim -runall | tee ../sim-output.txt
grep -q A7LA_CORE_TB_OK ../sim-output.txt
