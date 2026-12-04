{{ config(materialized='view') }}
SELECT
    delivery_id::string AS delivery_id,
    supplier_id::string AS supplier_id,
    supplier_name::string AS supplier_name,
    market_code::string AS market_code,
    TRY_TO_DATE(received_date) AS received_date,
    source_file_name::string AS source_file_name,
    load_batch_id::string AS load_batch_id,
    load_ts::TIMESTAMP_NTZ AS load_ts
FROM {{ source('bronze','delivery_metadata') }}