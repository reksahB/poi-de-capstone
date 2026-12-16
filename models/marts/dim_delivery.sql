{{ config(materialized='table') }}

select 
   {{ dbt_utils.generate_surrogate_key(['delivery_id']) }} as delivery_key,
     delivery_id,
     supplier_id,
     market_code,
     received_date,
     source_file_name,
     load_batch_id
from {{ ref('stg_delivery_metadata') }}
