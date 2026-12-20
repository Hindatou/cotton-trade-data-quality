-- Score par lot (port x mois) + feu tricolore + contrôle global vs total publié par le PDF.
with r as (
    select port, period,
           100.0 * sum(case when passed then weight else 0 end) / sum(weight) as batch_score,
           count(distinct row_in_file) as n_rows
    from {{ ref('dq_rule_results') }} group by 1,2
),
d as (
    select port, period, dimension,
           100.0 * sum(case when passed then weight else 0 end) / sum(weight) as dim_score
    from {{ ref('dq_rule_results') }} group by 1,2,3
),
dp as (
    select port, period,
           max(case when dimension='completeness' then dim_score end) as completeness,
           max(case when dimension='validity'     then dim_score end) as validity,
           max(case when dimension='consistency'  then dim_score end) as consistency,
           max(case when dimension='timeliness'   then dim_score end) as timeliness
    from d group by 1,2
),
s as (select port, period, sum(qty_mts) as sum_lines_mt from {{ ref('slv_flux_b_grouped') }} group by 1,2)
select r.port, r.period, r.n_rows,
       round(r.batch_score,1) as batch_score,
       -- statut = le plus sévère entre le score des lignes et l'écart de tonnage vs total publié
       case when t.total_mt_published is null then 'ORANGE'   -- total du PDF absent : lot non vérifiable
            when r.batch_score < {{ var('seuil_orange') }}
                 or abs(s.sum_lines_mt - t.total_mt_published) > {{ var('ecart_rouge_pct') }} * t.total_mt_published then 'ROUGE'
            when r.batch_score < {{ var('seuil_vert') }}
                 or abs(s.sum_lines_mt - t.total_mt_published) > {{ var('ecart_orange_pct') }} * t.total_mt_published then 'ORANGE'
            else 'VERT' end as status,
       round(dp.completeness,1) as completeness, round(dp.validity,1) as validity,
       round(coalesce(dp.consistency,   -- sans totaux par exportateur : cohérence = somme des lignes vs total du port
           case when abs(s.sum_lines_mt - t.total_mt_published) <= {{ var('ecart_orange_pct') }} * t.total_mt_published then 100 else 0 end),1) as consistency,  round(dp.timeliness,1) as timeliness,
       s.sum_lines_mt, t.total_mt_published,
       round(s.sum_lines_mt - t.total_mt_published, 1) as gap_vs_published_mt
from r
join dp using (port, period)
join s  using (port, period)
left join {{ ref('slv_port_totals') }} t using (port, period)
