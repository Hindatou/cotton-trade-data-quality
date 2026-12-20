# Cotton Trade Data Quality

**A dbt + DuckDB pipeline that turns messy monthly port-arrival PDF reports into a scored, explainable and reconciled dataset for a cotton trading business.**

[![CI](https://github.com/Hindatou/cotton-trade-data-quality/actions/workflows/ci.yml/badge.svg)](https://github.com/Hindatou/cotton-trade-data-quality/actions/workflows/ci.yml)
![dbt](https://img.shields.io/badge/dbt-1.12-FF694B?logo=dbt&logoColor=white)
![DuckDB](https://img.shields.io/badge/DuckDB-1.x-FFF000?logo=duckdb&logoColor=black)
![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![Tests](https://img.shields.io/badge/tests-13%20dbt%20%2B%204%20pytest-brightgreen)

> 🇫🇷 Résumé en français [en bas de page](#-résumé-en-français).

---

## The business problem

A raw-cotton trader ships African cotton to spinning mills in Bangladesh. Every month, a market-intelligence provider publishes a **PDF report of cotton arrivals** at the Bangladeshi ports (Chattogram, Benapole): exporter, origin, grade, quantity in metric tons.

This is valuable market data (who ships what, from where, in which volumes), but it was not used because it could not be trusted as-is:

- **Merged cells**: a multi-origin exporter spans several lines, and once extracted, its name sits on *one* of them (sometimes in the middle) while the total appears only once.
- **Broken numbers**: spaces injected by the PDF (`"1 ,450"`), thousands separators, rounding.
- **Missing or invalid values**: empty grades, misspelled countries, "ghost" rows.
- **No link with internal data**: nothing checked that the volumes reported at the port matched what the company had actually shipped.

**Goal:** make this data usable for commercial BI (volumes, buyers, origins, grades), with a quality score that tells users *how much* they can trust each month, and *why*.

## Architecture

```mermaid
flowchart LR
    PDF["Monthly PDF report<br/>(port arrivals)"] -->|"pdfplumber<br/>scripts/extract_pdf.py"| CSV["CSV per port & month<br/>port_YYYY-MM.csv"]
    INT["Internal shipments<br/>(company system export)"]

    subgraph dbt["dbt on DuckDB"]
        direction LR
        B["🥉 Bronze<br/>brz_flux_b_raw<br/>raw, untouched"]
        S["🥈 Silver<br/>slv_flux_b_clean (types, formats)<br/>slv_flux_b_grouped (merged-cell rebuild, Python)<br/>slv_port_totals"]
        G["🥇 Gold<br/>dq_rule_results · fct_dq_row_score<br/>fct_dq_batch_score · dq_issues<br/>rec_internal_vs_port<br/>fct_arrivals · dim_exporter"]
        B --> S --> G
    end

    CSV --> B
    INT --> G
    R["seeds/ref_rules.csv<br/>seeds/ref_countries.csv"] --> G
    G --> OUT["Scored, explainable,<br/>reconciled data<br/>→ BI / dashboard"]
```

| Layer | Model | Role |
|---|---|---|
| Bronze | `brz_flux_b_raw` | CSVs loaded as-is (all `varchar`), port and period parsed from the file name. Nothing is corrected here, for traceability. |
| Silver | `slv_flux_b_clean` | Types, trimming, upper case, number cleaning; total lines set aside. |
| Silver | `slv_flux_b_grouped` *(Python model)* | Rebuilds merged-cell blocks (see below). |
| Silver | `slv_port_totals` | Totals published in the PDF (MT and bales) per port and month. |
| Gold | `dq_rule_results` | One row per *(source line × rule)*: passed or not, observed vs expected value. |
| Gold | `fct_dq_row_score`, `fct_dq_batch_score` | Quality score (0–100) per line and per batch (port × month), by dimension, with a 🟢🟠🔴 status. |
| Gold | `dq_issues` | Explainability view: every failing check, ranked by weight. |
| Gold | `rec_internal_vs_port` | Reconciliation of internal shipped weights with the port report (±3 %). |
| Gold | `fct_arrivals`, `dim_exporter` | Star schema for market analysis, each fact carrying its row score. |

## Key technical choices

### 1. Rebuilding merged cells with dynamic programming
A naive *forward-fill* assigns lines to the wrong exporter when the name is not on the first line of its block. Instead, `slv_flux_b_grouped` splits each file into contiguous blocks such that **each block contains exactly one published total and its lines sum to that total** (tolerance: 0.5 MT or 0.2 %). A dynamic-programming pass maximises the number of reconciled blocks. The exporter is the single non-empty name found in the block.

Lines that cannot be reconciled are **never dropped or guessed**: they are kept and flagged `group_reconciled = false`, so the issue shows up in the score instead of silently disappearing. The partitioning logic is unit-tested on real-world patterns (`tests_py/test_partition.py`).

### 2. Rule-based, weighted and explainable quality score
Rules live in a seed (`seeds/ref_rules.csv`), not in code: a business user can read and re-weight them.

| Rule | Dimension | Check | Weight |
|---|---|---|---|
| R01–R04 | Completeness | Exporter, origin, quantity, grade present | 2 / 2 / 3 / 1 |
| R05 | Validity | 0 < quantity < 50,000 MT | 3 |
| R06 | Validity | Origin exists in the country reference list | 2 |
| R07 | Consistency | Block sum = total published in the PDF | 3 |
| R08 | Timeliness | Period not in the future | 1 |
| R09 | Consistency | Port quantity = internal shipped weight (±3 %) | 3 |

**Score = weight of passed rules / weight of evaluated rules.** Batch status takes the most severe of the score (🟢 ≥ 90, 🟠 ≥ 70) and the gap between the sum of lines and the total published by the PDF (🟠 > 1 %, 🔴 > 5 %). Every failure in `dq_issues` states *which field, which rule, observed vs expected*.

### 3. Reconciliation with internal data
`rec_internal_vs_port` compares, for the company's own exporter name, what was shipped (internal system) with what the port report declares. Statuses: `OK`, `ECART` (gap > 3 %), `ABSENT_PORT`, `ABSENT_INTERNE`. Rule R09 feeds this result back into the line score.

### 4. Tests at every layer
- **13 dbt data tests**: uniqueness and nulls on seeds, accepted values, score bounds, bales/MT ratio stability (~4.593 bales per MT), sum of lines vs published total, internal reconciliation. Business alerts are `severity: warn`, so they report without breaking the build.
- **4 pytest unit tests** on the block-partitioning algorithm.

## Demo results (synthetic data)

The repository ships with **fictional** sample data that reproduces every extraction artifact met on the real reports (see [`data/sample/README.md`](data/sample/README.md)). Running the pipeline gives:

| Port | Month | Lines | Score | Status | Gap vs published total |
|---|---|---|---|---|---|
| Benapole | 2025-06 | 5 | 92.9 | 🟢 GREEN | 0 MT |
| Chattogram | 2025-05 | 11 | 100.0 | 🟢 GREEN | 0 MT |
| Chattogram | 2025-06 | 22 | 92.8 | 🟠 ORANGE | −150 MT |

What happened in June at Chattogram: one line of GOLDLEAF COTTON SARL (the "company" in the demo) was lost in the PDF. The pipeline catches it **twice, from two independent sources**:

- **R07**: the block does not add up (743 MT of lines vs 893 MT published total);
- **R09**: internal shipped weight (893 MT) vs port quantity (743 MT): −16.8 %, status `ECART`.

Meanwhile, the blocks of DELTA GINNING GROUP (name in the middle of its block) and FALCON TRADE HOUSE (rounding 951 vs 950) are correctly rebuilt.

## Quickstart

```bash
git clone https://github.com/Hindatou/cotton-trade-data-quality.git
cd cotton-trade-data-quality

make install   # Python 3.12 virtual env + dependencies (dbt does not support 3.14 yet)
make run       # dbt build (seeds → Bronze → Silver → Gold + 13 data tests, 2 expected WARN) + 4 pytest
make results   # batch scores, top issues, internal reconciliation
make help      # all commands
```

The same pipeline runs in **GitHub Actions** on every push ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)).

<details>
<summary>Without <code>make</code></summary>

```bash
python3.12 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
export DBT_PROFILES_DIR=.
dbt build
python -m pytest tests_py
```
</details>

### Running on real data
Real files stay in `data/raw/`, which is **git-ignored** (the reports are confidential commercial data).

```bash
python scripts/extract_pdf.py path/to/REPORT_JULY_2025.pdf 2025-07   # → data/raw/chattogram_2025-07.csv, ...
make real COMPANY="MY COMPANY" INTERNAL=data/raw/internal/shipments.csv
```

## Project structure

```
cotton-trade-data-quality/
├── scripts/extract_pdf.py      # PDF → CSV (pdfplumber), no correction at this stage
├── data/sample/                # synthetic data (committed)
├── data/raw/                   # real data (git-ignored)
├── models/
│   ├── bronze/                 # raw
│   ├── silver/                 # cleaning + merged-cell rebuild (Python model)
│   └── gold/                   # rules, scores, issues, reconciliation, star schema
├── seeds/                      # rules & weights, country reference list
├── tests/                      # singular dbt tests
├── tests_py/                   # pytest unit tests
├── .github/workflows/ci.yml    # CI: dbt build + pytest on every push
├── Makefile                    # make install / run / results / real / clean
├── dbt_project.yml             # thresholds & tolerances as dbt vars
└── profiles.yml                # local DuckDB target
```

## Tech stack
**Python** (pdfplumber, pandas, pytest) · **dbt-core** with SQL and Python models · **DuckDB** · Medallion architecture · data quality dimensions (completeness, validity, consistency, timeliness)

## Context & limits
Built during my MBA in Big Data & AI, as part of a work-study year as a Data Analyst in an international raw-cotton trading company. The pipeline has processed **14 monthly reports** of real data (May 2025 – June 2026); the real data and company figures are not published here.

Current limits and next steps:
- Extraction relies on the current PDF layout; a layout change would require adapting `extract_pdf.py`.
- Year-over-year comparisons need at least two years of history; month-over-month is used meanwhile.
- Next: a dashboard on top of the Gold layer, and scheduled runs when a new report lands.

## Author
**Hindatou KARAMBIRI**: Data Analyst / Junior Data Engineer, Paris
[LinkedIn](https://www.linkedin.com/in/hindatou-karambiri-74646217a/) · [GitHub](https://github.com/Hindatou)

---

## 🇫🇷 Résumé en français

Pipeline **dbt + DuckDB** (architecture Medallion Bronze / Silver / Gold) qui fiabilise les rapports PDF mensuels d'arrivées de coton dans les ports du Bangladesh, pour un négociant de coton brut africain.

- **Extraction** des tableaux PDF avec `pdfplumber`, sans correction à ce stade (traçabilité).
- **Reconstruction des cellules fusionnées** par programmation dynamique : chaque bloc doit réconcilier ses lignes avec le total publié ; ce qui ne se réconcilie pas est signalé, jamais supprimé ni deviné.
- **Score de qualité explicable** (0 à 100) par ligne et par lot, sur 4 dimensions (complétude, validité, cohérence, fraîcheur), avec des règles pondérées éditables dans un seed et un feu tricolore.
- **Réconciliation** des poids expédiés (système interne) avec les quantités déclarées au port, à ±3 %.
- **13 tests dbt + 4 tests unitaires**. Les données du dépôt sont **fictives** ; les données réelles restent confidentielles.

Projet réalisé pendant mon MBA Big Data & IA, en alternance comme Data Analyst chez un négociant international de coton ; **14 rapports mensuels réels** traités (mai 2025 – juin 2026).
