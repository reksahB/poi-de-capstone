{{ config(materialized='table') }}

WITH pairs AS (
    SELECT
        m.supplier_poi_id,
        m.production_poi_id,
        m.match_status,
        s.phone      AS sup_phone,
        p.phone      AS prod_phone,
        s.hours_str  AS sup_hours,
        p.hours_str  AS prod_hours,
        s.rating     AS sup_rating,
        p.rating     AS prod_rating
    FROM {{ ref('int_poi_match') }}        m
    JOIN {{ ref('stg_supplier_dedup') }}   s ON m.supplier_poi_id   = s.supplier_poi_id
    JOIN {{ ref('stg_production_poi') }}   p ON m.production_poi_id = p.production_poi_id
    WHERE m.match_status IN ('confirmed', 'review') -- unchanged from Step 1
),
clean AS (
    SELECT
        supplier_poi_id,
        production_poi_id,
        match_status,
        NULLIF(RIGHT(REGEXP_REPLACE(sup_phone,  '[^0-9]', ''), 10), '') AS sup_phone_clean,
        NULLIF(RIGHT(REGEXP_REPLACE(prod_phone, '[^0-9]', ''), 10), '') AS prod_phone_clean,
         NULLIF(LOWER(TRIM(sup_hours)),  '') AS sup_hours_clean,
        NULLIF(LOWER(TRIM(prod_hours)), '') AS prod_hours_clean,
         TRY_TO_NUMBER(sup_rating,10,2) AS sup_rating_clean,
         TRY_TO_NUMBER(prod_rating,10,2) AS prod_rating_clean
    FROM pairs
),
comparison as (
SELECT
    supplier_poi_id,
    production_poi_id,
    match_status,
    sup_phone_clean,  prod_phone_clean,
    sup_hours_clean,  prod_hours_clean,
    sup_rating_clean, prod_rating_clean,
    CASE
        WHEN sup_phone_clean IS NULL AND prod_phone_clean IS NULL THEN 'both_null'
        WHEN sup_phone_clean IS NULL THEN 'supplier_null'
        WHEN prod_phone_clean IS NULL THEN 'production_null'
        WHEN sup_phone_clean = prod_phone_clean   THEN 'match'
        ELSE 'mismatch'
    END AS phone_cmp,
    CASE
    WHEN sup_hours_clean IS NULL AND prod_hours_clean IS NULL THEN 'both_null'
    WHEN sup_hours_clean IS NULL THEN 'supplier_null'
    WHEN prod_hours_clean IS NULL THEN 'production_null'
    WHEN prod_hours_clean = sup_hours_clean THEN 'match'
    ELSE 'mismatch'
END AS hours_cmp,
CASE
     WHEN sup_rating_clean IS NULL AND prod_rating_clean IS NULL THEN 'both_null'
    WHEN sup_rating_clean IS NULL THEN 'supplier_null'
    WHEN prod_rating_clean IS NULL THEN 'production_null'
    WHEN prod_rating_clean = sup_rating_clean THEN 'match'
    ELSE 'mismatch' 
END AS rating_cmp
FROM clean)
SELECT supplier_poi_id, production_poi_id, match_status,
       'phone' AS attribute_name,
       TO_VARCHAR(sup_phone_clean)  AS supplier_value,
       TO_VARCHAR(prod_phone_clean) AS production_value,
       phone_cmp        AS compare_status
FROM comparison
 UNION ALL
SELECT  supplier_poi_id, production_poi_id, match_status,
       'hours' AS attribute_name,
       TO_VARCHAR(sup_hours_clean)  AS supplier_value,
       TO_VARCHAR(prod_hours_clean) AS production_value,
       hours_cmp        AS compare_status FROM comparison
UNION ALL
SELECT   supplier_poi_id, production_poi_id, match_status,
         'rating' AS attribute_name,
       TO_VARCHAR(sup_rating_clean)  AS supplier_value,
       TO_VARCHAR(prod_rating_clean) AS production_value,
       rating_cmp        AS compare_status FROM comparison