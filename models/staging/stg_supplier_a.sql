WITH names AS (
    SELECT
        r.raw:poi_id::string     AS poi_id,
        r.source_file,
        r.raw:updated_at::string AS updated_at_txt,
        MAX(IFF(n.value:locale::string = 'en', n.value:value::string, NULL)) AS name_en,
        MAX(n.value:value::string) AS name_any
    FROM {{ source('bronze', 'supplier_a_raw') }} r,
         LATERAL FLATTEN(input => r.raw:names) n
    GROUP BY 1, 2, 3
)

SELECT
    'A'                                                  AS supplier,
    r.raw:poi_id::string                                 AS supplier_poi_id,
    CASE
        WHEN r.source_file ILIKE '%delivery_1%' THEN 'D1'
        WHEN r.source_file ILIKE '%delivery_2%' THEN 'D2'
    END                                                  AS delivery_id,
    COALESCE(nm.name_en, nm.name_any)                    AS name,
    LOWER(TRIM(COALESCE(nm.name_en, nm.name_any)))       AS name_normalized,
    r.raw:category::string                               AS category,
    r.raw:locale::string                                 AS locale,
    r.raw:address.street::string                         AS street,
    r.raw:address.city::string                           AS city,
    r.raw:address.state::string                          AS state,
    r.raw:address.postcode::string                       AS postal_code,
    r.raw:address.country_code::string                   AS country_code,
    r.raw:location.lat::string                           AS latitude_txt,
    r.raw:location.lon::string                           AS longitude_txt,
    r.raw:phone::string                                  AS phone,
    r.raw:business_status::string                        AS business_status,
    TO_TIMESTAMP(r.raw:closed_epoch::number)             AS closed_at,
    TO_TIMESTAMP(r.raw:reopen_epoch::number)             AS reopen_at,
    r.raw:hours_str::string                              AS hours_str,
    r.raw:rating::string                                 AS rating,
    r.raw:review_count::string                           AS review_count,
    r.raw:photo_count::string                            AS photo_count,
    r.raw:updated_at::date                               AS updated_at,
    r.source_file,
    r.load_ts
FROM {{ source('bronze', 'supplier_a_raw') }} r
LEFT JOIN names nm
    ON  nm.poi_id         = r.raw:poi_id::string
    AND nm.source_file    = r.source_file
    AND nm.updated_at_txt = r.raw:updated_at::string