SELECT
    poi_id::string        AS production_poi_id,
    name::string          AS name,
    LOWER(TRIM(name))     AS name_normalized,
    category::string      AS category,
    lat::string           AS latitude_txt,
    lon::string           AS longitude_txt,
    phone::string         AS phone,
    hours_str::string     AS hours_str,
    rating::string        AS rating,
    review_count::string  AS review_count,
    photo_count::string   AS photo_count,
    source_file,
    load_ts
FROM {{ source('bronze', 'production_poi') }}