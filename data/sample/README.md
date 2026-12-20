# Synthetic sample data

These CSVs are **fictional**: exporter names and volumes are invented. They mimic the raw
output of `scripts/extract_pdf.py` on monthly port-arrival PDF reports, including the
extraction artifacts the pipeline has to handle:

| Artifact | Where |
|---|---|
| Multi-origin exporter in a merged cell (name on the first line only) | `chattogram_2025-06` – BALTIC, EASTWIND |
| Exporter name in the **middle** of its block | `chattogram_2025-06` – DELTA GINNING GROUP |
| Rounding in the published total (951 vs 950 MT) | `chattogram_2025-06` – FALCON |
| Missing line + empty "ghost" row: the block does not reconcile | `chattogram_2025-06` – GOLDLEAF |
| Misspelled country (not in the reference list) | `chattogram_2025-06` – ISTRA |
| Missing grade | several lines |
| Port without per-exporter totals | `benapole_2025-06` |
| Spaces injected in numbers (`"1 ,450"`) | all Chattogram files |

`chattogram_2025-05` is a clean month (expected status: GREEN).

`internal/internal_shipments.csv` plays the role of the company's internal shipping system:
the fictional exporter **GOLDLEAF COTTON SARL** is "our company". Its weights reconcile with
the port report in May (668 vs 660 MT, within ±3 %) but not in June (893 shipped vs 743 MT
found in the extracted lines: one line was lost in the PDF), which raises rule R09.

File naming convention: `<port>_<YYYY-MM>.csv`. Real extracted files go to `data/raw/`,
which is git-ignored.
