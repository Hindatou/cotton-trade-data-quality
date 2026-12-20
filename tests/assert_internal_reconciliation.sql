{{ config(severity='warn') }}
-- Alerte si les poids internes et les quantités déclarées au port divergent de plus de ±3 %,
-- ou si une expédition n'apparaît que d'un côté.
select * from {{ ref('rec_internal_vs_port') }}
where rec_status <> 'OK'
