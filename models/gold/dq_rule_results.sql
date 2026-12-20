-- Une ligne par (ligne source x règle) : résultat + valeur observée + valeur attendue = EXPLICABILITÉ.
with g as (select * from {{ ref('slv_flux_b_grouped') }}),
countries as (select upper(country) as country from {{ ref('ref_countries') }}),
rules as (select * from {{ ref('ref_rules') }}),
eval as (
    select source_file, port, period, row_in_file, group_id, rule_id,
           passed, observed, expected
    from (
        select g.source_file, g.port, g.period, g.row_in_file, g.group_id, 'R01' as rule_id,
               g.exporter is not null as passed,
               coalesce(g.exporter, 'NULL') as observed, 'nom d''exportateur non vide' as expected
        from g
        union all
        select source_file, port, period, row_in_file, group_id, 'R02',
               product_origin is not null, coalesce(product_origin,'NULL'), 'origine non vide' from g
        union all
        select source_file, port, period, row_in_file, group_id, 'R03',
               qty_mts is not null, coalesce(cast(qty_mts as varchar),'NULL'), 'quantité non vide' from g
        union all
        select source_file, port, period, row_in_file, group_id, 'R04',
               grade is not null, coalesce(grade,'NULL'), 'grade non vide' from g
        union all
        select source_file, port, period, row_in_file, group_id, 'R05',
               qty_mts is not null and qty_mts > 0 and qty_mts < 50000,
               coalesce(cast(qty_mts as varchar),'NULL'), '0 < quantité < 50000 MT' from g
        union all
        select g.source_file, g.port, g.period, g.row_in_file, g.group_id, 'R06',
               g.product_origin is null or c.country is not null,   -- le vide est traité par R02
               coalesce(g.product_origin,'NULL'), 'pays présent dans ref_countries'
        from g left join countries c on c.country = g.product_origin
        union all
        -- R07 n'est évaluée que si le PDF publie des totaux par exportateur (cas de Chattogram, pas de Benapole)
        select source_file, port, period, row_in_file, group_id, 'R07',
               group_reconciled,
               'somme du groupe = ' || coalesce(cast(group_sum_qty as varchar),'NULL'),
               'total publié = ' || coalesce(cast(total_qty_group as varchar),'NULL')
        from g
        where source_file in (select source_file from g where total_qty_published is not null)
        union all
        select source_file, port, period, row_in_file, group_id, 'R08',
               period <= current_date, cast(period as varchar), 'période <= mois courant' from g
        union all
        -- R09 : évaluée uniquement sur les lignes de l'entreprise, quand un poids interne existe pour ce port/mois
        select g.source_file, g.port, g.period, g.row_in_file, g.group_id, 'R09',
               rec.rec_status = 'OK',
               'port = ' || cast(rec.port_qty_mt as varchar) || ' MT',
               'interne = ' || cast(rec.internal_qty_mt as varchar) || ' MT (±' || cast(100 * {{ var('tol_internal_pct') }} as integer) || ' %)'
        from g
        join {{ ref('rec_internal_vs_port') }} rec using (port, period)
        where upper(g.exporter) = upper('{{ var("company_name") }}')
          and rec.internal_qty_mt is not null
    )
)
select e.*, r.dimension, r.field, r.weight, r.description
from eval e join rules r using (rule_id)
