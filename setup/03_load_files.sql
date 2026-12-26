-- 03_load_files.sql
-- Loads the raw supplier files into the bronze tables.
-- Run after 01_database.sql and 02_bronze_tables.sql.

-- 1. Create the stage (the landing area for raw files)
CREATE STAGE IF NOT EXISTS poi_db.bronze.poi_stage;

-- 2. Upload these 5 files from setup/data/ to the stage in Snowsight:
--      supplier_a_delivery_1.jsonl
--      supplier_a_delivery_2.jsonl
--      supplier_b.csv
--      production_poi.csv
--      delivery_metadata.csv
--    If you use the PUT command instead, add AUTO_COMPRESS = FALSE.
--    Otherwise the files become .gz and the patterns below will not match.
LIST @poi_db.bronze.poi_stage;

-- 3. Supplier A: JSON, deliveries D1 and D2
COPY INTO poi_db.bronze.supplier_a_raw (raw, source_file, load_ts)
FROM (
  SELECT $1, METADATA$FILENAME, CURRENT_TIMESTAMP()
  FROM @poi_db.bronze.poi_stage
)
FILE_FORMAT = (FORMAT_NAME = 'poi_db.bronze.ff_json')
PATTERN = '.*supplier_a_delivery_.*[.]jsonl';

-- 4. Supplier B: CSV, delivery D3
COPY INTO poi_db.bronze.supplier_b_raw
FROM (
  SELECT $1, $2, $3, $4, $5, $6, $7, $8,
         $9, $10, $11, $12, $13, $14, $15, $16,
         METADATA$FILENAME, CURRENT_TIMESTAMP()
  FROM @poi_db.bronze.poi_stage
)
FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"')
PATTERN = '.*supplier_b[.]csv';

-- 5. Production baseline
COPY INTO poi_db.bronze.production_poi
FROM (
  SELECT $1, $2, $3, $4, $5, $6, $7, $8, $9, $10,
         METADATA$FILENAME, CURRENT_TIMESTAMP()
  FROM @poi_db.bronze.poi_stage
)
FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"')
PATTERN = '.*production_poi[.]csv';

-- 6. Delivery metadata: one row per delivery
COPY INTO poi_db.bronze.delivery_metadata
FROM (
  SELECT $1, $2, $3, $4, $5, $6, $7,
         METADATA$FILENAME, CURRENT_TIMESTAMP()
  FROM @poi_db.bronze.poi_stage
)
FILE_FORMAT = (FORMAT_NAME = 'poi_db.bronze.ff_csv')
PATTERN = '.*delivery_metadata[.]csv';

-- 7. Check the row counts
--    Expected: supplier_a_raw 10660, supplier_b_raw 3000,
--              production_poi 3000, delivery_metadata 3
SELECT 'supplier_a_raw' AS table_name, COUNT(*) AS row_count FROM poi_db.bronze.supplier_a_raw
UNION ALL
SELECT 'supplier_b_raw', COUNT(*) FROM poi_db.bronze.supplier_b_raw
UNION ALL
SELECT 'production_poi', COUNT(*) FROM poi_db.bronze.production_poi
UNION ALL
SELECT 'delivery_metadata', COUNT(*) FROM poi_db.bronze.delivery_metadata;
