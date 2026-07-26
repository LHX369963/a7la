#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
BUILD="$ROOT/hw/core/build/xsim";mkdir -p "$BUILD";cd "$BUILD"
source /opt/Xilinx/2026.1/Vivado/settings64.sh
export LD_LIBRARY_PATH="/opt/Xilinx/2026.1/Vivado/lib/lnx64.o/Ubuntu/24:${LD_LIBRARY_PATH:-}"
rm -rf xsim.dir .Xil
xvlog ../../rtl/*.v ../../../ddr3/axi_memtest.v \
 ../../../ethernet/rtl/mdio_scanner.v \
 ../../../../third_party/verilog-ethernet/lib/axis/rtl/axis_async_fifo.v
for top in core_tb rle_tb axi_memtest_tb sample_tick_tb mdio_scanner_tb \
	           a7la_control_tb ddr_capture_frontend_tb ddr_capture_dma_tb \
	           ddr_capture_frontend64_tb ddr_capture_dma64_tb \
	           ddr_capture_engine_tb stream_sampler_tb; do
 xvlog "../../tb/${top}.v"
 xelab "$top" -s "${top}_sim"
 xsim "${top}_sim" -runall | tee "../${top}-output.txt"
 grep -q 'A7LA_.*_TB_OK' "../${top}-output.txt"
done
