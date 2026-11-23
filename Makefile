
.DEFAULT_GOAL := help

VLOG    := vlog -sv
VSIM    := vsim -c
TOP     ?= tb_top
TEST    ?= counter_test
SEED    ?= 11
RANDOM_SEEDS ?= 11 29 47 73 101
DIRECTED_SEED ?= 11

# Compatibility with UVM projects using make run TESTNAME=counter_clear_test.
ifneq ($(strip $(TESTNAME)),)
TEST := $(TESTNAME)
endif

DIRECTED_TESTS := counter_reset_test counter_count_test counter_clear_test counter_overflow_test
COVERAGE_INPUTS := $(foreach t,$(DIRECTED_TESTS),coverage/$(t)_seed$(DIRECTED_SEED).ucdb) \
                   $(foreach s,$(RANDOM_SEEDS),coverage/counter_test_seed$(s).ucdb)
LOG  = logs/$(TEST)_seed$(SEED).log
UCDB = coverage/$(TEST)_seed$(SEED).ucdb

.PHONY: all help compile run simulate regress run-all coverage report clean waves
all: run

compile:
	@test -d work || vlib work
	vmap work work
	$(VLOG) -work work +cover=bcesft src/counter.sv
	$(VLOG) -work work tb/counter_if.sv
	$(VLOG) -work work tb/counter_sva.sv
	$(VLOG) -work work +incdir+tb tb/counter_pkg.sv
	$(VLOG) -work work +define+COUNTER_ASSERTIONS +incdir+tb tb/counter_tb.sv

# Run one test after compilation, recording both a simulation log and UCDB.
run: compile
	$(MAKE) --no-print-directory simulate TEST=$(TEST) SEED=$(SEED)

simulate:
	@mkdir -p logs coverage
	@rm -f "$(LOG)" "$(UCDB)"
	$(VSIM) -coverage -sv_seed $(SEED) -l "$(LOG)" work.$(TOP) \
	    +UVM_TESTNAME=$(TEST) \
	    -do 'onerror {quit -code 2 -f}; coverage save -onexit $(UCDB); run -all; quit -f'
	@set -e; \
	    grep -Eq 'UVM_ERROR[[:space:]]*:[[:space:]]*0([[:space:]]|$$)' "$(LOG)" || { echo 'FAIL $(TEST): UVM errors or missing summary'; exit 1; }; \
	    grep -Eq 'UVM_FATAL[[:space:]]*:[[:space:]]*0([[:space:]]|$$)' "$(LOG)" || { echo 'FAIL $(TEST): UVM fatals or missing summary'; exit 1; }; \
	    grep -Eq '\[COV_REPORT\].*samples=[1-9]' "$(LOG)" || { echo 'FAIL $(TEST): functional coverage was not reported'; exit 1; }; \
	    ! grep -Eq '^#? *\*\* (Error|Fatal):' "$(LOG)" || { echo 'FAIL $(TEST): simulator/assertion error'; exit 1; }; \
	    test -s "$(UCDB)" || { echo 'FAIL $(TEST): no UCDB coverage file'; exit 1; }; \
	    echo 'PASS $(TEST) (seed $(SEED))'

# Four directed tests plus several random seeds.
regress: compile
	@set -e; \
	    for t in $(DIRECTED_TESTS); do \
	        $(MAKE) --no-print-directory simulate TEST=$$t SEED=$(DIRECTED_SEED); \
	    done; \
	    for seed in $(RANDOM_SEEDS); do \
	        $(MAKE) --no-print-directory simulate TEST=counter_test SEED=$$seed; \
	    done
	@echo 'PASS: all directed and randomized runs completed'

run-all: regress

# Complete regression + report generation.
coverage: regress report

# Rebuild reports using existing test coverage databases (does not rerun tests).
report:
	@mkdir -p coverage
	@set -e; for f in $(COVERAGE_INPUTS); do \
	    test -s "$$f" || { echo "Missing $$f: run make coverage first"; exit 1; }; \
	 done
	vcover merge coverage/merged.ucdb $(COVERAGE_INPUTS)
	vcover report -summary -codeAll -output coverage/code_summary.txt coverage/merged.ucdb
	vcover report -summary -cvg -output coverage/functional_summary.txt coverage/merged.ucdb
	vcover report -details -codeAll -cvg -output coverage/coverage_details.txt coverage/merged.ucdb
	@echo 'Coverage results: coverage/merged.ucdb'
	@echo '  Code coverage:       coverage/code_summary.txt'
	@echo '  Functional coverage: coverage/functional_summary.txt'
	@echo '  Detailed bins:       coverage/coverage_details.txt'
	@echo 'Record measured percentages in docs/verification_report.md.'

# Optional GUI. Load a separately saved wave.do if one exists.
waves: compile
	vsim -gui -coverage -sv_seed $(SEED) work.$(TOP) +UVM_TESTNAME=$(TEST) \
	    -do 'onfinish stop; if {[file exists wave.do]} {do wave.do}; run -all; wave zoom full'

clean:
	rm -rf work transcript vsim.wlf

help:
	@printf '%s\n' \
	  'Counter UVM verification commands' \
	  '' \
	  '  make run                        Run randomized test (default seed 11)' \
	  '  make run TEST=counter_clear_test  Run one directed test' \
	  '  make run TESTNAME=counter_reset_test  Alternative test selector' \
	  '  make run TEST=counter_test SEED=29  Run one randomized seed' \
	  '  make regress                    Run four directed + five randomized tests' \
	  '  make coverage                   Run regression and merge code/functional coverage' \
	  '  make report                     Regenerate reports from saved coverage databases' \
	  '  make waves TEST=counter_test     Open Questa GUI (loads wave.do if present)' \
	  '  make clean                      Delete compiled work library' \
	  '  make help                       Show this text'

