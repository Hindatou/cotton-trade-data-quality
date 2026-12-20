select row_number() over (order by exporter) as exporter_key, exporter as exporter_name
from (select distinct exporter from {{ ref('slv_flux_b_grouped') }} where exporter is not null)
