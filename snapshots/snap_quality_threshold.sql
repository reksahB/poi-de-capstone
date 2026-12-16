{% snapshot snap_quality_threshold %}

{{
  config(
    target_schema='silver',
    strategy='check',
       unique_key='threshold_id',
    check_cols=['min_pass_pct']
  )
}}

SELECT
  supplier_id || '-' || attribute_name AS threshold_id,
  supplier_id,
  attribute_name,
  min_pass_pct
FROM {{ ref('quality_threshold') }}

{% endsnapshot %}