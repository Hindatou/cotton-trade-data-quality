-- Faits d'arrivées (Flux B) : uniquement les lignes exploitables pour l'analyse de marché.
select g.port, g.period, d.exporter_key, g.product_origin, g.grade, g.qty_mts,
       s.row_score, g.group_reconciled
from {{ ref('slv_flux_b_grouped') }} g
left join {{ ref('dim_exporter') }} d on d.exporter_name = g.exporter
left join {{ ref('fct_dq_row_score') }} s using (source_file, row_in_file)
where g.qty_mts is not null
