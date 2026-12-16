{{ config(materialized='table') }}

SELECT
  {{ dbt_utils.generate_surrogate_key(['threshold_id', 'dbt_valid_from']) }} AS threshold_key,
  threshold_id,
  supplier_id,
  attribute_name,
  min_pass_pct,
    IFF(
    ROW_NUMBER() OVER (PARTITION BY threshold_id ORDER BY dbt_valid_from) = 1,
    '1900-01-01'::TIMESTAMP_NTZ,
    dbt_valid_from
  ) AS valid_from,
  dbt_valid_to    AS valid_to,
  iff(dbt_valid_to IS NULL, TRUE, FALSE)  AS is_current
FROM {{ ref('snap_quality_threshold') }}