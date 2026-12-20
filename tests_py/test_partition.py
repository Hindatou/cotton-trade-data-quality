"""Tests unitaires de la reconstruction des groupes (cas observés dans les PDF, données anonymisées).
Lancer : python -m pytest tests_py   (ligne = (quantité, total publié, nom présent))"""
import importlib.util, pathlib
spec = importlib.util.spec_from_file_location("g", pathlib.Path(__file__).parent.parent / "models/silver/slv_flux_b_grouped.py")
g = importlib.util.module_from_spec(spec); spec.loader.exec_module(g)
P = lambda rows: [(k, i, ok) for k, i, ok in g._partition(rows, 0.5, 0.002)]

def test_lignes_simples():
    assert P([(553, 553, True), (719, 719, True)]) == [(0, 1, True), (1, 2, True)]

def test_nom_au_milieu_du_bloc():
    # Exportateur A 195 seul ; puis Turquie 1411 (total 1622) + Azerbaïdjan 211 (nom de l'exportateur B sur la dernière ligne)
    rows = [(195, 195, True), (1411, 1622, False), (211, None, True)]
    assert P(rows) == [(0, 1, True), (1, 3, True)]

def test_ligne_fantome_ne_ouvre_pas_un_bloc():
    # Exportateur 743 (total 893) puis ligne vide : non réconcilié, et la ligne vide ne s'accroche pas au bloc suivant
    rows = [(743, 893, True), (None, None, False), (246, 246, True)]
    assert P(rows) == [(0, 1, False), (1, 2, False), (2, 3, True)]

def test_arrondi_tolere():
    rows = [(184, 950, True), (194, None, False), (25, None, False), (548, None, False)]  # somme 951 vs 950
    assert P(rows) == [(0, 4, True)]
