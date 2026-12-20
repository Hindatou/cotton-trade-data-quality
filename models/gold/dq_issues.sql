-- Vue d'explicabilité : champ, règle, valeur observée vs attendue, pour chaque anomalie.
select source_file, port, period, row_in_file, group_id,
       field, rule_id, dimension, description, observed, expected, weight
from {{ ref('dq_rule_results') }}
where not passed
order by weight desc, port, period, row_in_file
