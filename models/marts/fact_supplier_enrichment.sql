{{ config(
    materialized = 'incremental',
    unique_key = 'delivery_key'
) }}

WITH gaps AS (
     SELECT
    d.delivery_id,
    COUNT_IF(attribute_name ='hours' AND compare_status = 'production_null') AS hours_gaps,
    COUNT_IF( attribute_name ='rating' AND compare_status = 'production_null' ) AS rating_gaps,
    COUNT_IF( attribute_name ='phone' AND compare_status = 'production_null' ) AS phone_gaps,
    COUNT(DISTINCT CASE WHEN c.compare_status='production_null' THEN c.supplier_poi_id END) AS gap_filler_pois
FROM  {{ ref('int_poi_attribute_compare')}} c
JOIN {{ ref('stg_supplier_dedup')}} d
    ON c.supplier_poi_id = d.supplier_poi_id
WHERE c.match_status = 'confirmed'
GROUP BY d.delivery_id
),
places AS (
    SELECT
    d.delivery_id,
    COUNT(*) AS total_pois,
    COUNT_IF(m.match_status IN ('no_match','not_compared')) AS new_places
FROM  {{ref('int_poi_match')}} m
JOIN {{ref('stg_supplier_dedup')}}  d
    ON m.supplier_poi_id = d.supplier_poi_id
GROUP BY 1 
)
SELECT
    dd.delivery_id,
    mk.market_key,
    dt.date_key,
    s.supplier_key,
    dd.delivery_key,
    p.total_pois,
    p.new_places,
    g.gap_filler_pois,
    g.hours_gaps,
    g.rating_gaps,
    g.phone_gaps
FROM  {{ref('dim_delivery')}} dd
LEFT JOIN places p ON dd.delivery_id = p.delivery_id
left JOIN gaps g ON dd.delivery_id = g.delivery_id
LEFT JOIN  {{ref('dim_market')}} mk ON mk.market_code = dd.market_code
LEFT JOIN  {{ref('dim_date')}} dt ON dt.calendar_date = dd.received_date
LEFT JOIN  {{ref('dim_supplier')}} s ON dd.supplier_id=s.supplier_id 
AND dd.received_date >= s.valid_from 
AND (dd.received_date < s.valid_to OR s.valid_to IS NULL)

{% if is_incremental() %}
WHERE NOT EXISTS (
  SELECT 1 FROM {{ this }} e
 WHERE e.delivery_id = dd.delivery_id
)
{% endif %}