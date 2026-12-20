"""
SILVER 2/2 : reconstruction des cellules fusionnées.

Problème (benchmark C5C.1) : dans le PDF, un exportateur multi-origines occupe une cellule fusionnée.
Après extraction, le nom est parfois sur la 1re ligne, parfois au milieu, et le total n'apparaît qu'une fois.
Un simple remplissage vers le bas affecte donc des lignes au mauvais exportateur.

Méthode : on découpe chaque fichier en blocs contigus tels que
  - le bloc contient exactement UN total publié,
  - la somme des quantités du bloc = ce total (tolérance fixée dans dbt_project.yml).
Programmation dynamique : on maximise le nombre de blocs réconciliés ; les lignes qui ne se
réconcilient pas sont conservées et marquées group_reconciled = false (jamais supprimées).
L'exportateur du bloc est le seul nom non vide du bloc.
"""
import pandas as pd


def _partition(rows, tol, tol_pct, max_group=12):
    n = len(rows)
    best = [None] * (n + 1)
    back = [None] * (n + 1)
    best[0] = (0, 0)
    for i in range(1, n + 1):
        cands = [((best[i - 1][0], best[i - 1][1] - 1), (i - 1, False))]
        for k in range(max(0, i - max_group), i):
            blk = rows[k:i]
            # une ligne fantôme (ni quantité, ni total, ni nom) ne peut pas ouvrir un bloc :
            # elle appartient au groupe précédent (ex. cellule vide d'une ligne fusionnée)
            if blk[0][0] is None and blk[0][1] is None and not blk[0][2]:
                continue
            tots = [r[1] for r in blk if r[1] is not None and r[1] == r[1]]
            if len(tots) == 1:
                s = sum(r[0] for r in blk if r[0] is not None and r[0] == r[0])
                if abs(s - tots[0]) <= max(tol, tol_pct * tots[0]):
                    cands.append(((best[k][0] + 1, best[k][1]), (k, True)))
        sc, bk = max(cands, key=lambda c: c[0])
        best[i], back[i] = sc, bk
    blocks, i = [], n
    while i > 0:
        k, ok = back[i]
        blocks.append((k, i, ok))
        i = k
    return blocks[::-1]


def model(dbt, session):
    tol = float(dbt.config.get("tol", 0.5))
    max_group = int(dbt.config.get("max_group_size", 12))
    tol_pct = float(dbt.config.get("tol_pct", 0.002))
    df = dbt.ref("slv_flux_b_clean").df()
    df = df.sort_values(["source_file", "row_in_file"]).reset_index(drop=True)
    df["group_id"] = None
    df["group_reconciled"] = pd.Series([False] * len(df), dtype="object")   # object : accepte NULL (ports sans totaux)
    df["group_sum_qty"] = None
    df["exporter"] = None
    df["total_qty_group"] = None

    for src, g in df.groupby("source_file", sort=False):
        idx = list(g.index)
        if g["total_qty_published"].isna().all():
            # port sans totaux par exportateur (ex. Benapole) : pas de reconstruction possible ni nécessaire
            for j in idx:
                df.at[j, "group_id"] = f"{g['port'].iloc[0]}_{g['period_raw'].iloc[0]}_{j:03d}"
                df.at[j, "group_reconciled"] = None
                df.at[j, "group_sum_qty"] = df.at[j, "qty_mts"]
                nm = df.at[j, "exporter_src"]
                df.at[j, "exporter"] = nm if isinstance(nm, str) else None
            continue
        rows = [(float(q) if pd.notna(q) else None, float(t) if pd.notna(t) else None, isinstance(e, str))
                for q, t, e in zip(g["qty_mts"], g["total_qty_published"], g["exporter_src"])]
        for b, (k, i, ok) in enumerate(_partition(rows, tol, tol_pct, max_group)):
            ids = idx[k:i]
            names = [x for x in df.loc[ids, "exporter_src"] if isinstance(x, str)]
            gid = f"{g['port'].iloc[0]}_{g['period_raw'].iloc[0]}_{k:03d}"
            tot = [t for t in df.loc[ids, "total_qty_published"] if pd.notna(t)]
            df.loc[ids, "group_id"] = gid
            df.loc[ids, "group_reconciled"] = ok
            df.loc[ids, "group_sum_qty"] = float(df.loc[ids, "qty_mts"].fillna(0).sum())
            df.loc[ids, "total_qty_group"] = tot[0] if len(tot) == 1 else None
            # exportateur : le nom du bloc s'il est unique ; sinon on ne devine pas (reste NULL -> règle R01)
            if ok and len(set(names)) == 1:
                df.loc[ids, "exporter"] = names[0]
            else:
                # non réconcilié : on ne devine pas, on garde seulement le nom réellement observé sur la ligne
                for j in ids:
                    nm = df.at[j, "exporter_src"]
                    df.at[j, "exporter"] = nm if isinstance(nm, str) else None

    df["group_reconciled"] = df["group_reconciled"].astype("boolean")
    df["group_sum_qty"] = pd.to_numeric(df["group_sum_qty"])
    df["total_qty_group"] = pd.to_numeric(df["total_qty_group"])
    return df
