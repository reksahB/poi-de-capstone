{{ config (materialized='table') }}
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
    )
    , deduped AS (
    SELECT
        *
    FROM scored
    QUALIFY ROW_NUMBER() OVER (PARTITION BY supplier,supplier_poi_id,delivery_id ORDER BY updated_at DESC, filled_count DESC) = 1
),
 validated AS (
    SELECT
        *,
        IFF(NAME IS NOT NULL AND NAME <> '', TRUE, FALSE) AS Name_ok,
        IFF((
            latitude_txt IS NOT NULL
            AND (TRY_TO_DOUBLE(latitude_txt) BETWEEN -90 AND 90)
            AND longitude_txt IS NOT NULL AND
             (TRY_TO_DOUBLE(longitude_txt) BETWEEN -180 AND 180)
            ), TRUE, FALSE) AS coordinates_ok,
        IFF(
            Business_status IS NOT NULL
            AND Business_status IN ('open', 'closed', 'temporarily_closed'),
            TRUE,
            FALSE
        ) AS business_status_ok,
        IFF(locale IS NOT NULL, TRUE, FALSE) AS locale_ok,
        IFF(STREET IS NOT NULL AND STREET <> '', TRUE, FALSE) AS street_ok,
        IFF(hours_str IS NOT NULL AND hours_str <> '', TRUE, FALSE) AS hours_ok,
        IFF(
            rating_num IS NOT NULL AND rating_num >= 0 AND rating_num <= 5,
            TRUE,
            FALSE
        ) AS rating_ok,
        IFF(photo_count_num IS NOT NULL AND photo_count_num > 0, TRUE, FALSE)
            AS photo_ok
    FROM deduped
         
),
flags_cte AS (
    SELECT
        *,
        IFF(name_ok, 1, 0)
        + IFF(coordinates_ok, 1, 0)
        + IFF(business_status_ok, 1, 0)
        + IFF(locale_ok, 1, 0)
        + IFF(street_ok, 1, 0)
        + IFF(hours_ok, 1, 0)
        + IFF(rating_ok, 1, 0)
        + IFF(photo_ok, 1, 0) AS flags_passed
    FROM validated
)

SELECT * FROM flags_cte
