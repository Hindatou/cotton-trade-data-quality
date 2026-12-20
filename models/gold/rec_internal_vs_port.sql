-- RÉCONCILIATION INTERNE (F3) : poids expédiés par l'entreprise (logiciel interne)
-- vs quantités déclarées par le port pour ce même exportateur (blocs reconstruits en Silver).
-- Tolérance : var('tol_internal_pct') (±3 %). Une ligne par port x mois présent dans l'une des deux sources.
with internal as (
    select upper(trim(company)) as company, lower(trim(port)) as port,
           cast(period || '-01' as date) as period, qty_mt_shipped
    from read_csv('{{ var("internal_shipments_path") }}', header = true, all_varchar = false,
                  columns = {'company':'varchar','port':'varchar','period':'varchar','qty_mt_shipped':'double'})
    where upper(trim(company)) = upper('{{ var("company_name") }}')
),
port_side as (
    select port, period,
           sum(qty_mts)                     as port_qty_mt,
           count(*)                         as n_port_rows,
           bool_and(coalesce(group_reconciled, true)) as port_blocks_reconciled
    from {{ ref('slv_flux_b_grouped') }}
    where upper(exporter) = upper('{{ var("company_name") }}')
    group by 1, 2
)
select
    coalesce(i.port, p.port)     as port,
    coalesce(i.period, p.period) as period,
    '{{ var("company_name") }}'  as company,
    i.qty_mt_shipped             as internal_qty_mt,
    p.port_qty_mt,
    p.port_blocks_reconciled,
    round(p.port_qty_mt - i.qty_mt_shipped, 1)                                  as gap_mt,
    round((p.port_qty_mt - i.qty_mt_shipped) / nullif(i.qty_mt_shipped, 0), 4) as gap_pct,
    case
        when i.qty_mt_shipped is null then 'ABSENT_INTERNE'   -- vu au port, aucune expédition enregistrée
        when p.port_qty_mt   is null then 'ABSENT_PORT'      -- expédié, rien déclaré au port ce mois-ci
        when abs(p.port_qty_mt - i.qty_mt_shipped) <= {{ var('tol_internal_pct') }} * i.qty_mt_shipped then 'OK'
        else 'ECART'
    end as rec_status
from internal i
full outer join port_side p on p.port = i.port and p.period = i.period
