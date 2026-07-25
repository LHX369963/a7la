SHELL := /usr/bin/env bash

.PHONY: validation-bit validation-program validation-analyze test core-test clean ethernet-bit ethernet-program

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
