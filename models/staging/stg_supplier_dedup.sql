{{ config(materialized='table') }}

WITH scored AS (
    SELECT
        *,
        (
            IFF(name IS NULL, 0, 1)
            + IFF(street IS NULL, 0, 1)
            + IFF(city IS NULL, 0, 1)
            + IFF(latitude_txt IS NULL, 0, 1)
            + IFF(longitude_txt IS NULL, 0, 1)
            + IFF(phone IS NULL, 0, 1)
            + IFF(hours_str IS NULL, 0, 1)
            + IFF(rating IS NULL, 0, 1)
        ) AS filled_count  -- 8 IFF expressions
    FROM {{ ref('stg_supplier_rich') }}
),

deduped AS (
    SELECT *
    FROM scored
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY supplier_poi_id, supplier
        ORDER BY updated_at DESC, filled_count DESC
    ) = 1
)

SELECT * FROM deduped
