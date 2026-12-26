# Rebuild this project from zero

You need a Snowflake account and Python 3.12. The data is generated sample data with planted errors.

## 1. Create the database

In a Snowflake worksheet, run these two files in order:

1. `01_database.sql`: warehouse, database and the bronze, silver and gold schemas
2. `02_bronze_tables.sql`: bronze tables and file formats

## 2. Load the raw files

Open `03_load_files.sql`.

1. Run section 1 to create the stage.
2. In Snowsight, upload the 5 files from `setup/data/` to the stage `POI_DB.BRONZE.POI_STAGE`.
3. Run sections 3 to 7.

Section 7 should show:

| Table | Rows |
|---|---|
| supplier_a_raw | 10,660 |
| supplier_b_raw | 3,000 |
| production_poi | 3,000 |
| delivery_metadata | 3 |

`generate_poi_data.py` is the script that created these files. You don't need to run it.

## 3. Connect dbt

Install dbt:

```
pip install dbt-snowflake
```

Create a key pair and keep the private key outside this repo:

```
openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out rsa_key.p8 -nocrypt
openssl rsa -in rsa_key.p8 -pubout -out rsa_key.pub
```

Add the public key to your Snowflake user, using the last line of `01_database.sql`.

Create `profiles.yml` in the project folder. It is in `.gitignore`, so never commit it. The first line must match `profile:` in `dbt_project.yml`.

```yaml
<profile_name>:
  target: dev
  outputs:
    dev:
      type: snowflake
      account: <your_account>
      user: <your_user>
      role: <your_role>
      warehouse: poi_wh
      database: poi_db
      schema: silver
      private_key_path: <path_to>/rsa_key.p8
      threads: 4
```

## 4. Build everything

From the project folder:

```
dbt deps --profiles-dir .
dbt debug --profiles-dir .
dbt build --profiles-dir .
```

`dbt build` runs the seeds, models, snapshots and tests in the right order.

## 5. Check the result

| Table | Rows |
|---|---|
| silver.stg_supplier_base | 13,660 |
| silver.stg_supplier_dedup | 8,449 |
| silver.int_poi_match | 8,449 |
| silver.int_poi_attribute_compare | 14,409 |
| gold.fact_dataset_attribute_quality | 24 |
| gold.fact_supplier_enrichment | 3 |
| gold.fact_ingestion_decision | 3 |

## Known difference after a rebuild

Snapshots only record changes from the day they first run. In the original account, Supplier A's pass mark for hours changed from 85 to 80, so `dim_quality_threshold` has 17 rows. A fresh rebuild starts with the current value only, so it has 16.