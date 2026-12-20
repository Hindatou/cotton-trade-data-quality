-- BRONZE : données brutes telles qu'extraites par pdfplumber, aucune correction.
-- Le port et la période viennent du nom de fichier : <port>_<AAAA-MM>.csv
select
    -- l'ordre des lignes du PDF est conservé (lecture séquentielle, parallel=false)
    row_number() over (partition by filename) as row_in_file,
    filename                                                           as source_file,
    split_part(split_part(filename, '/', -1), '_', 1)                  as port,
    replace(split_part(split_part(filename, '/', -1), '_', 2), '.csv', '') as period_raw,
    c1 as exporter_raw,
    c2 as exporter_origin_raw,
    c3 as product_origin_raw,
    c4 as grade_raw,
    c5 as qty_mts_raw,
    c6 as total_qty_raw,
    current_timestamp as ingested_at
from read_csv(
    '{{ var("raw_glob") }}',
    header = false, all_varchar = true, filename = true, parallel = false,
    delim = ',', quote = '"', escape = '"', strict_mode = false,
    columns = {'c1':'varchar','c2':'varchar','c3':'varchar','c4':'varchar','c5':'varchar','c6':'varchar'}
)
