{{ config(severity='warn') }}
-- Cohérence du total publié : le ratio balles / MT du port doit rester proche de la valeur observée (~4,593).
select port, period, total_bales_published / total_mt_published as ratio
from {{ ref('slv_port_totals') }}
where abs(total_bales_published / total_mt_published - {{ var('ratio_balles_mt') }}) > 0.01 * {{ var('ratio_balles_mt') }}
