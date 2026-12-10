{{ config(materialized='table') }}

WITH supplier_grid as (
    SELECT
        supplier_poi_id,
        supplier,
        name,
        name_normalized,
        FLOOR(TRY_TO_DOUBLE(latitude_txt) * 1000) as grid_lat,
        FLOOR(TRY_TO_DOUBLE(longitude_txt) * 1000) as grid_lon
    /* -- Hexagon pattern mgrid in prod
       -- assign cell IDs to each POI (res 9 ≈ 174m)
        --H3_POINT_TO_CELL(latitude, longitude, 9) AS h3_cell  -- res 9 ≈ 174m
        -- neighbor expansion (replaces your 9-row offsets CTE entirely)
        --H3_GRID_DISK(h3_cell, 1)  -- returns ARRAY of 7 neighbor cells
        -- then LATERAL FLATTEN to explode, JOIN on cell equality
        */
    FROM {{ ref('stg_poi_validation_results') }}
),

offsets as (
    select * from values
        (0, -1), (0, 0), (0, 1),
        (-1, -1), (-1, 0), (-1, 1),
        (1, -1), (1, 0), (1, 1)
            as t (dlat, dlon)
),

sup_expanded as (
    SELECT
        s.supplier_poi_id,
        s.supplier,
        s.name,
        s.name_normalized,
        s.grid_lat,
        s.grid_lon,
        s.grid_lat + o.dlat as search_lat,
        s.grid_lon + o.dlon as search_lon
    FROM supplier_grid s
    CROSS JOIN offsets o
),

prod_grid as (
    select
        production_poi_id,
        name,
        name_normalized,
        FLOOR(TRY_TO_DOUBLE(latitude_txt) * 1000) as prod_grid_lat,
        FLOOR(TRY_TO_DOUBLE(longitude_txt) * 1000) as prod_grid_lon
    from {{ ref('stg_production_poi')}}
)

SELECT
    s.supplier_poi_id,
    s.name as supplier_name,
    s.name_normalized as supplier_name_normalized,
    s.supplier,
    p.production_poi_id,
    p.name as production_name,
    p.name_normalized as production_name_normalized,
    s.grid_lat,
    s.grid_lon,
    p.prod_grid_lat,
    p.prod_grid_lon,
    JAROWINKLER_SIMILARITY(s.name_normalized, p.name_normalized) as jaro_score,
    IFF(jaro_score IS NULL, 'not_compared' ,IFF(jaro_score>=85,'confirmed',IFF(jaro_score >=70 AND jaro_score<85, 'review','no_match'))) AS match_status
FROM
    sup_expanded s
LEFT JOIN prod_grid p
    ON
        s.search_lat = p.prod_grid_lat
        AND s.search_lon = p.prod_grid_lon
QUALIFY ROW_NUMBER() OVER(
    PARTITION BY s.supplier_poi_id ORDER BY jaro_score DESC NULLS LAST
) = 1
