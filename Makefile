SHELL := /usr/bin/env bash

.PHONY: validation-bit validation-program validation-analyze test core-test clean \
	ethernet-bit ethernet-program ddr3-test-bit ddr3-test-program \
	ethernet-debug-bit system-bit litedram-memtest-bit \
	litedram-memtest-program

validation-bit:
	./scripts/vivado.sh -mode batch -nojournal -nolog -notrace \
		-source hw/validation/build.tcl

validation-program:
	./scripts/vivado.sh -mode batch -nojournal -nolog -notrace \
		-source hw/validation/program_capture.tcl

validation-analyze:
	python3 hw/validation/analyze_capture.py \
		hw/validation/build/ila_capture.csv

test:
	PYTHONPATH=src python3 -m unittest discover -s tests -v
	python3 -m compileall -q src hw

core-test:
	./scripts/xsim-core.sh

clean:
	@echo "Generated Vivado directories are ignored; remove them manually when needed."


ethernet-bit:
	./scripts/vivado.sh -mode batch -source hw/ethernet/build.tcl -notrace

ethernet-program: ethernet-bit
	./scripts/vivado.sh -mode batch -source hw/ethernet/program.tcl -notrace

ethernet-debug-bit:
	./scripts/vivado.sh -mode batch -source hw/ethernet/build_debug.tcl -notrace

system-bit:
	./scripts/vivado.sh -mode batch -source hw/system/build.tcl -notrace

ddr3-test-bit:
	./scripts/vivado.sh -mode batch -source hw/ddr3/build_test.tcl -notrace

ddr3-test-program: ddr3-test-bit
	./scripts/vivado.sh -mode batch -source hw/ddr3/program_capture.tcl -notrace
	python3 hw/ddr3/analyze_capture.py hw/ddr3/build/test/ddr3_capture.csv

litedram-memtest-bit:
	./scripts/vivado.sh -mode batch -source hw/litedram/build_memtest.tcl -notrace

litedram-memtest-program: litedram-memtest-bit
	./scripts/vivado.sh -mode batch -source hw/litedram/program_memtest.tcl -notrace
