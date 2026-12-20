"""
Extraction pdfplumber des tableaux exportateurs (Chattogram / Benapole) d'un PDF Cotfield.
Usage :  python scripts/extract_pdf.py  chemin/vers/JUNE_2025.pdf  2025-06
Sortie :  data/raw/chattogram_2025-06.csv  et  data/raw/benapole_2025-06.csv  (6 colonnes, sans en-tête)
Le script ne corrige rien : la correction se fait dans dbt (couche Silver), pour rester traçable.
"""
import sys, csv, pathlib
import pdfplumber

pdf_path, period = sys.argv[1], sys.argv[2]
out = pathlib.Path(__file__).resolve().parent.parent / "data" / "raw"
out.mkdir(parents=True, exist_ok=True)


def is_header(row):
    t = " ".join(row).upper()
    return t.strip() in ("", "TOTAL") or ("EXPORTER" in t and "QNTY" in t) or "EXPORTER ORIGIN" in t


rows_by_port, done, port = {}, set(), None
with pdfplumber.open(pdf_path) as pdf:
    for page in pdf.pages:
        text = (page.extract_text() or "").upper()
        if "BENAPOLE" in text:
            port = "benapole"
        elif "CHATTOGRAM" in text or "CHITTAGONG" in text:
            port = "chattogram"
        for table in page.extract_tables():
            for r in table:
                r = [(c or "").replace("\n", " ").strip() for c in r]
                r = (r + [""] * 6)[:6]
                if port is None or port in done or is_header(r):
                    continue
                rows_by_port.setdefault(port, []).append(r)
                if r[0].upper().startswith("TOTAL QUANTITY BALES"):
                    done.add(port)          # on s'arrête au total des balles : les tableaux suivants sont autres

for p, rows in rows_by_port.items():
    path = out / f"{p}_{period}.csv"
    with open(path, "w", newline="", encoding="utf-8") as f:
        csv.writer(f, lineterminator="\n").writerows(rows)
    print(path.name, len(rows), "lignes")
