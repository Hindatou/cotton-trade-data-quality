{{ config(severity='warn') }}
select * from {{ ref('fct_dq_batch_score') }}
where abs(gap_vs_published_mt) > 0.01 * total_mt_published
