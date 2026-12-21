{{ config(materialized='table') }}

WITH src AS (
    SELECT * FROM {{ ref('int_poi_validation_by_delivery') }}
),

unpivoted AS (
    SELECT delivery_id, 'name' AS attribute_name,
           COUNT(*) AS total_count, 
           COUNT_IF(name_ok) AS passed_count
    FROM src GROUP BY delivery_id
    UNION ALL
    SELECT delivery_id, 'coordinates', COUNT(*), COUNT_IF(coordinates_ok) FROM src GROUP BY delivery_id
    UNION ALL
    SELECT delivery_id, 'business_status', COUNT(*), COUNT_IF(business_status_ok) FROM src GROUP BY delivery_id
    UNION ALL
    SELECT delivery_id, 'locale', COUNT(*), COUNT_IF(locale_ok) FROM src GROUP BY delivery_id
    UNION ALL
    SELECT delivery_id, 'street', COUNT(*), COUNT_IF(street_ok) FROM src GROUP BY delivery_id
    UNION ALL
    SELECT delivery_id, 'hours', COUNT(*), COUNT_IF(hours_ok) FROM src GROUP BY delivery_id
    UNION ALL
    SELECT delivery_id, 'rating', COUNT(*), COUNT_IF(rating_ok) FROM src GROUP BY delivery_id
    UNION ALL
    SELECT delivery_id, 'photos', COUNT(*), COUNT_IF(photo_ok) FROM src GROUP BY delivery_id
),

measured AS (
    SELECT *,
           ROUND(passed_count * 100.0 / NULLIF(total_count, 0), 2) AS pass_pct
    FROM unpivoted
),
 with_delivery AS (
        SELECT m.*,
        DD.delivery_key,DD.supplier_id,DD.market_code,DD.received_date  FROM measured as m  
    LEFT JOIN {{ ref('dim_delivery') }} as DD ON m.delivery_id = DD.delivery_id
),
with_threshold AS (
       SELECT w.*, t.threshold_key, t.min_pass_pct
    FROM with_delivery w
    LEFT JOIN {{ ref('dim_quality_threshold') }} t
    ON  w.supplier_id = t.supplier_id
    AND  w.attribute_name = t.attribute_name
    AND  w.received_date >= t.valid_from
    AND ( w.received_date < t.valid_to OR t.valid_to IS NULL)    -- hadn't ended
)
 ,
 with_supplier AS (
    SELECT w.*, s.supplier_key
    FROM with_threshold w
    LEFT JOIN {{ ref('dim_supplier') }} s  ON  
      w.supplier_id = s.supplier_id
    AND  w.received_date >= s.valid_from
    AND ( w.received_date < s.valid_to OR s.valid_to IS NULL)
),
WITH_market as (
    SELECT s.*,dm.market_key
    FROM  with_supplier s LEFT JOIN {{ref('dim_market')}} as dm ON dm.market_code = s.market_code
),
with_attr_date AS (
    SELECT m.*,a.attribute_key,dt.date_key
    FROM with_market m
    LEFT JOIN {{ ref('dim_attribute') }} a ON  m.attribute_name = a.attribute_name
    LEFT JOIN {{ ref('dim_date') }}     dt ON  dt.calendar_date = m.received_date
)
SELECT  delivery_key,supplier_key, market_key,
         attribute_key, date_key, threshold_key,
        total_count, passed_count, pass_pct, min_pass_pct,
       IFF(pass_pct >= min_pass_pct, 'PASS', 'FAIL') AS quality_status
FROM with_attr_date
--   