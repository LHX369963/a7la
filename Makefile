SHELL := /usr/bin/env bash

.PHONY: validation-bit validation-program validation-analyze test core-test clean \
	ethernet-bit ethernet-program ddr3-test-bit ddr3-test-program \
	ddr3-full-test-bit ddr3-full-test-program \
	ethernet-debug-bit system-bit system-program litedram-memtest-bit \
	litedram-memtest-program system64-1066-bit system64-1066-program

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

system-program: system-bit
	./scripts/vivado.sh -mode batch -nojournal -nolog -notrace \
		-source scripts/program-bit.tcl -tclargs hw/system/build/system.bit

system64-1066-bit:
	@echo "system64-1066-bit is now the default system-bit target"
	$(MAKE) system-bit

system64-1066-program:
	@echo "system64-1066-program now uses the default system image"
	$(MAKE) system-program

ddr3-test-bit:
	./scripts/vivado.sh -mode batch -source hw/ddr3/build_test.tcl -notrace

ddr3-test-program: ddr3-test-bit
	./scripts/vivado.sh -mode batch -source hw/ddr3/program_capture.tcl -notrace
	python3 hw/ddr3/analyze_capture.py hw/ddr3/build/test/ddr3_capture.csv

ddr3-full-test-bit:
	./scripts/vivado.sh -mode batch -nojournal -nolog -notrace \
		-source hw/ddr3/rebuild_test.tcl -tclargs 0 33554432

ddr3-full-test-program: ddr3-full-test-bit
	./scripts/vivado.sh -mode batch -nojournal -nolog -notrace \
		-source scripts/program-bit.tcl -tclargs \
		hw/ddr3/build/test/ddr3_test_full.bit \
		hw/ddr3/build/test/ddr3_test_full.ltx
	sleep 60
	./scripts/vivado.sh -mode batch -nojournal -nolog -notrace \
		-source scripts/capture-ila-now.tcl -tclargs \
		hw/ddr3/build/test/ddr3_test_full.ltx \
		hw/ddr3/build/test/ddr3_test_full-result.csv
	python3 hw/ddr3/analyze_capture.py \
		hw/ddr3/build/test/ddr3_test_full-result.csv 0x01ffffff

litedram-memtest-bit:
	./scripts/vivado.sh -mode batch -source hw/litedram/build_memtest.tcl -notrace

litedram-memtest-program: litedram-memtest-bit
	./scripts/vivado.sh -mode batch -source hw/litedram/program_memtest.tcl -notrace
