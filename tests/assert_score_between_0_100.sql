select * from {{ ref('fct_dq_batch_score') }} where batch_score < 0 or batch_score > 100
