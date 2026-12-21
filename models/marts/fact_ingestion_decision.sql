{{ config(materialized='table') }}

WITH deliveries AS (
    SELECT delivery_key, delivery_id, supplier_id, market_code, received_date
    FROM {{ ref('dim_delivery') }}
),

mandatory AS (
    SELECT delivery_id,
           ROUND(COUNT_IF(name_ok AND coordinates_ok) * 100.0 / COUNT(*), 2) AS mandatory_pct
    FROM {{ ref('int_poi_validation_by_delivery') }}
    GROUP BY delivery_id
),

quality AS (
    SELECT delivery_key,
           COUNT_IF(quality_status = 'FAIL')                            AS failed_attributes,
           IFF(COUNT_IF(quality_status = 'FAIL') = 0, 'PASS', 'FAIL')   AS quality_gate
    FROM {{ ref('fact_dataset_attribute_quality') }}
    GROUP BY delivery_key
),

gap_list AS (
    SELECT DISTINCT supplier_poi_id, production_poi_id
    FROM {{ ref('int_poi_attribute_compare') }}
    WHERE match_status = 'confirmed' AND compare_status = 'production_null'
),

matching AS (
    SELECT d.delivery_id,
           COUNT(*)                                                     AS total_pois,
           COUNT_IF(m.match_status = 'review')                          AS review_matches,
           COUNT_IF(m.match_status IN ('no_match','not_compared')
                    OR g.supplier_poi_id IS NOT NULL)                   AS new_value_pois
    FROM {{ ref('int_poi_match') }} m
    JOIN {{ ref('stg_supplier_dedup') }} d
      ON m.supplier_poi_id = d.supplier_poi_id AND m.supplier = d.supplier
    LEFT JOIN gap_list g
      ON m.supplier_poi_id = g.supplier_poi_id AND m.production_poi_id = g.production_poi_id
    GROUP BY d.delivery_id
),

combined AS (
    SELECT dl.*,
           mn.mandatory_pct,
           q.failed_attributes,
           q.quality_gate,
           mt.total_pois,
           ROUND(mt.review_matches * 100.0 / NULLIF(mt.total_pois, 0), 2)  AS unsure_match_pct,
           ROUND(mt.new_value_pois * 100.0 / NULLIF(mt.total_pois, 0), 2)  AS new_value_pct
    FROM deliveries dl
    LEFT JOIN mandatory mn ON dl.delivery_id  = mn.delivery_id
    LEFT JOIN quality   q  ON dl.delivery_key = q.delivery_key
    LEFT JOIN matching  mt ON dl.delivery_id  = mt.delivery_id
),

decided AS (
    SELECT c.*,
           CASE
               WHEN mandatory_pct < 95        THEN 'REJECT'
               WHEN quality_gate = 'FAIL'     THEN 'REJECT'
               WHEN new_value_pct IS NULL     THEN 'REVIEW'
               WHEN new_value_pct < 5         THEN 'REJECT'
               WHEN unsure_match_pct > 10     THEN 'REVIEW'
               WHEN new_value_pct < 20        THEN 'REVIEW'
               ELSE 'ACCEPT'
           END AS final_decision,
           CASE
               WHEN mandatory_pct < 95        THEN 'Mandatory % below 95'
               WHEN quality_gate = 'FAIL'     THEN 'At least one attribute below its pass mark'
               WHEN new_value_pct IS NULL     THEN 'No match data: POIs superseded by a newer delivery'
               WHEN new_value_pct < 5         THEN 'New value below 5%'
               WHEN unsure_match_pct > 10     THEN 'Unsure matches above 10%'
               WHEN new_value_pct < 20        THEN 'New value below 20%'
               ELSE 'Passed all checks'
           END AS decision_reason
    FROM combined c
)

SELECT dec.delivery_key,
       s.supplier_key,
       mk.market_key,
       dt.date_key,
       dec.mandatory_pct,
       dec.failed_attributes,
       dec.quality_gate,
       dec.total_pois,
       dec.unsure_match_pct,
       dec.new_value_pct,
       dec.final_decision,
       dec.decision_reason
FROM decided dec
LEFT JOIN {{ ref('dim_supplier') }} s
  ON  dec.supplier_id    =  s.supplier_id
  AND dec.received_date  >= s.valid_from
  AND (dec.received_date <  s.valid_to OR s.valid_to IS NULL)
LEFT JOIN {{ ref('dim_market') }} mk ON dec.market_code   = mk.market_code
LEFT JOIN {{ ref('dim_date') }}   dt ON dt.calendar_date  = dec.received_date