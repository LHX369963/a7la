SHELL := /usr/bin/env bash

.PHONY: validation-bit validation-program validation-analyze test clean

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
	python3 -m compileall -q hw

clean:
	@echo "Generated Vivado directories are ignored; remove them manually when needed."

