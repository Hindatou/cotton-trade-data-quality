-- Totaux publiés par le PDF pour chaque port/mois (MT et balles) : base du test de cohérence global.
select
    port, cast(period_raw || '-01' as date) as period,
    max(case when upper(exporter_raw) like '%MTS%'   then try_cast(regexp_replace(qty_mts_raw,'[ ,]','','g') as double) end) as total_mt_published,
    max(case when upper(exporter_raw) like '%BALES%' then try_cast(regexp_replace(qty_mts_raw,'[ ,]','','g') as double) end) as total_bales_published
from {{ ref('brz_flux_b_raw') }}
where upper(coalesce(exporter_raw,'')) like 'TOTAL QUANTITY%'
group by 1, 2
