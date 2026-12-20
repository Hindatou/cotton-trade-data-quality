-- Score de fiabilité de chaque ligne (0-100) = poids des règles respectées / poids des règles évaluées.
select
    source_file, port, period, row_in_file, group_id,
    round(100.0 * sum(case when passed then weight else 0 end) / sum(weight), 1) as row_score,
    count(*) filter (where not passed)                                           as rules_failed,
    string_agg(case when not passed then rule_id end, ', ' order by rule_id)     as failed_rules
from {{ ref('dq_rule_results') }}
group by 1,2,3,4,5
