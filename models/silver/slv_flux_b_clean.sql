-- SILVER 1/2 : nettoyage de format (types, espaces parasites, majuscules).
-- Les lignes TOTAL QUANTITY (MTS / BALES) sont écartées ici et conservées dans slv_port_totals.
with src as (select * from {{ ref('brz_flux_b_raw') }})
select
    source_file, port, period_raw,
    cast(period_raw || '-01' as date)                         as period,
    row_in_file,
    nullif(trim(exporter_raw), '')                            as exporter_src,
    nullif(upper(trim(exporter_origin_raw)), '')              as exporter_origin,
    nullif(upper(trim(product_origin_raw)), '')               as product_origin,
    nullif(upper(trim(grade_raw)), '')                        as grade,
    try_cast(nullif(regexp_replace(qty_mts_raw,   '[ ,]', '', 'g'), '') as double) as qty_mts,
    try_cast(nullif(regexp_replace(total_qty_raw, '[ ,]', '', 'g'), '') as double) as total_qty_published,
    ingested_at
from src
where upper(coalesce(exporter_raw,'')) not like 'TOTAL QUANTITY%'
