{{ config(materialized='table') }}

select 
     {{ dbt_utils.generate_surrogate_key(['supplier_id', 'dbt_valid_from']) }} as supplier_key,
     supplier_id,
     supplier_name,
     dbt_valid_to as valid_to,
     iff(dbt_valid_to IS NULL, TRUE, FALSE)  AS is_current,
     IFF(
       ROW_NUMBER() OVER (PARTITION BY supplier_id ORDER BY dbt_valid_from) = 1,
       '1900-01-01'::TIMESTAMP_NTZ,
       dbt_valid_from
     ) as valid_from,
from {{ ref('snap_supplier') }}
