#!/usr/bin/env bash
set -euo pipefail

VIVADO_ROOT="${VIVADO_ROOT:-/opt/Xilinx/2026.1/Vivado}"

if [[ ! -x "${VIVADO_ROOT}/bin/vivado" ]]; then
    echo "error: Vivado not found at ${VIVADO_ROOT}" >&2
    exit 1
fi

# Vivado 2026.1 ships the ncurses/tinfo compatibility libraries required on
# this Ubuntu host.  Use them locally rather than modifying system libraries.
# shellcheck disable=SC1091
source "${VIVADO_ROOT}/settings64.sh"
export LD_LIBRARY_PATH="${VIVADO_ROOT}/lib/lnx64.o/Ubuntu/24:${VIVADO_ROOT}/lib/lnx64.o:${LD_LIBRARY_PATH:-}"

exec "${VIVADO_ROOT}/bin/vivado" "$@"

