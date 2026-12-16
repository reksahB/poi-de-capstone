{% snapshot snap_supplier %}

{{
  config(
    target_schema='silver',
    strategy='check',
       unique_key='supplier_id',
    check_cols=['supplier_name']
  )
}}

SELECT distinct
  supplier_id,
  supplier_name
FROM {{ ref('stg_delivery_metadata') }}

{% endsnapshot %}