{{ config(materialized='view') }}

WITH before_dedup AS (
    SELECT
        delivery_id,
        supplier,
        COUNT(*) AS total_rows
    FROM {{ ref('stg_supplier_rich') }}
    GROUP BY delivery_id, supplier
),

after_dedup AS (
    SELECT
        delivery_id,
        supplier,
        COUNT(*) AS dedup_rows
    FROM {{ ref('stg_supplier_dedup') }}
    GROUP BY delivery_id, supplier
)

SELECT
    b.delivery_id,
    b.supplier,
    b.total_rows,
    COALESCE(a.dedup_rows, 0) AS dedup_rows,
    (b.total_rows - COALESCE(a.dedup_rows, 0)) AS duplicates_removed,
    ROUND(COALESCE(a.dedup_rows, 0) * 100.0 / b.total_rows, 2) AS dedup_pct
FROM before_dedup AS b
LEFT JOIN after_dedup AS a
    ON
        b.delivery_id = a.delivery_id
        AND b.supplier = a.supplier
