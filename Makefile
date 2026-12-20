# Cotton Trade Data Quality: shortcuts
# Usage: make install | make run | make test | make results | make clean

PYTHON ?= python3.12
VENV   := .venv
BIN    := $(VENV)/bin
export DBT_PROFILES_DIR := .

.PHONY: help install build test run results real clean

help:  ## List available commands
	@grep -E '^[a-z]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-8s %s\n", $$1, $$2}'

install:  ## Create the virtual env and install dependencies
	$(PYTHON) -m venv $(VENV)
	$(BIN)/pip install -r requirements.txt

build:  ## dbt build on the synthetic sample data (models + data tests)
	$(BIN)/dbt build

test:  ## Unit tests of the merged-cell rebuild
	$(BIN)/python -m pytest tests_py -v

run: build test  ## Full pipeline + all tests

results:  ## Print batch scores, top issues and internal reconciliation
	$(BIN)/python -c "import duckdb; c = duckdb.connect('dqm_cotfield.duckdb', read_only=True); \
	print(c.sql('select * from fct_dq_batch_score order by port, period').df().to_string()); \
	print(c.sql('select * from dq_issues limit 15').df().to_string()); \
	print(c.sql('select * from rec_internal_vs_port order by period').df().to_string())"

real:  ## dbt build on real data in data/raw/ (never committed). COMPANY="MY COMPANY" INTERNAL=path.csv
	$(BIN)/dbt build --vars '{raw_glob: "data/raw/*.csv", internal_shipments_path: "$(INTERNAL)", company_name: "$(COMPANY)"}'

clean:  ## Remove generated files (database, dbt target, logs, caches)
	rm -rf target logs dbt_packages *.duckdb *.duckdb.wal .pytest_cache
	find . -name __pycache__ -type d -prune -exec rm -rf {} +
