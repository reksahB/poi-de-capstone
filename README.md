# POI Supplier Data Pipeline — Galaxy Schema on Snowflake + dbt

A data engineering pipeline that ingests raw supplier POI (Points of Interest) feeds, validates and
deduplicates them, matches them against a production POI catalog, and models the result as a galaxy
schema (6 dimensions, 3 fact tables) for quality and enrichment analytics.

Built to learn the engineering behind processes I previously reviewed through an internal automated
platform — this project rebuilds that workflow end-to-end in Snowflake, dbt, and Airflow.

## Overview

Two supplier feeds (Supplier A, Supplier B) deliver POI records in different shapes and with different
data quality characteristics. This pipeline:

1. Lands raw deliveries in a **bronze** layer, unmodified
2. Normalizes, deduplicates and validates them in a **silver** layer under a strict 25-column staging contract
3. Matches surviving supplier records against a production POI catalog using geographic grid-blocking +
   Jaro-Winkler name scoring
4. Models the result as a **gold** layer galaxy schema for data-quality and enrichment-decision analytics

## Architecture

![Pipeline architecture](docs/pipeline.png)

After staging, the pipeline splits into two branches. One checks whether each delivery is well-formed, and
the other matches supplier places against production. `FACT_INGESTION_DECISION` brings both together and
gives each delivery one verdict: **ACCEPT, REVIEW or REJECT**.

## Airflow run

The DAG has five tasks: staging, intermediate, snapshots, marts and tests. It is triggered by hand, and the
last task runs 39 dbt tests.

![Airflow DAG run](docs/airflow_run.png)

## dbt lineage

![dbt lineage graph](docs/dbt_lineage.png)

## Tech stack

| Layer | Tool |
|---|---|
| Warehouse | Snowflake |
| Transformation | dbt Core |
| Orchestration | Airflow |
| Language | SQL, Python |
| Version control | Git / GitHub |

## Data model

**Galaxy schema** — three fact tables at different grains, sharing six conformed dimensions, rather than
a single flat table or a classic single-fact star schema.

| Fact table | Grain |
|---|---|
| `FACT_DATASET_ATTRIBUTE_QUALITY` | one row per attribute per delivery |
| `FACT_SUPPLIER_ENRICHMENT` | one row per delivery |
| `FACT_INGESTION_DECISION` | one row per delivery |

| Dimension | Type |
|---|---|
| `DIM_SUPPLIER` | SCD Type 2 |
| `DIM_QUALITY_THRESHOLD` | SCD Type 2 |
| `DIM_MARKET` | Seed-based |
| `DIM_ATTRIBUTE` | Seed-based |
| `DIM_DATE` | Generated |
| `DIM_DELIVERY` | Built from delivery metadata, no history |

## Snowflake & dbt concepts demonstrated

### Stages & `COPY INTO`
Raw supplier and production POI files land in a Snowflake stage before being bulk-loaded into bronze
tables with `COPY INTO` — the standard Snowflake ingestion pattern, separating "file has arrived" from
"file is queryable."

### `VARIANT`
Supplier A's raw delivery (`supplier_a_raw`) is ingested as semi-structured JSON into a `VARIANT` column,
preserving the source structure exactly as delivered rather than forcing a schema at ingest time —
appropriate when the upstream shape can change between deliveries.

### `LATERAL FLATTEN`
`stg_supplier_a` uses `LATERAL FLATTEN` to explode nested arrays/objects inside the `VARIANT` payload
into relational rows and columns, which is how semi-structured JSON becomes a normal staging table with
a fixed column contract.

### `QUALIFY`
Used throughout the silver and intermediate layers (`stg_supplier_dedup`, `int_poi_match`) to filter
window-function output — keeping the best-ranked row per partition — in a single clause, instead of
wrapping a `ROW_NUMBER()` subquery in an outer `WHERE`.

### `TRY_TO_*` safe casting
`TRY_TO_DOUBLE`, `TRY_TO_NUMBER`, `TRY_TO_DATE` are used instead of `::` casts anywhere a source value
might be malformed — a bad cast returns `NULL` instead of failing the whole model, which matters when
you don't control the upstream data quality.

### `NOT EXISTS` vs. `NOT IN`
Subquery exclusions use `NOT EXISTS` rather than `NOT IN` — a `NOT IN` subquery that returns even one
`NULL` silently returns zero rows for the entire outer query, a correctness trap `NOT EXISTS` doesn't
have.

### dbt seeds
Static reference data (`category_map`, `country_state_ref`, `attribute_list`, `quality_threshold`) is version-controlled as CSV seed files
rather than hardcoded in SQL or loaded as a mutable table, so lookup values are reviewable in a pull
request like any other code change.

### dbt snapshots (SCD Type 2)
Slowly changing dimensions (`DIM_SUPPLIER`, `DIM_QUALITY_THRESHOLD`) are tracked with dbt snapshots,
preserving history of attribute changes over time rather than overwriting in place.

### Materialization strategy
Models are deliberately mixed: `view` for cheap/small models, `table` for expensive or heavily-reused
models. A table is dropped and recreated on every run, so a rerun never adds rows twice (idempotent). No model
is `incremental` yet: at this data size a full rebuild is cheap, and incremental models carry real risk
(partial state, late-arriving data). `FACT_SUPPLIER_ENRICHMENT` would be the first candidate as volume grows.

### Geographic grid-blocking + Jaro-Winkler matching
`int_poi_match` pre-filters ~25M possible supplier-to-production pairs down to about 10,000
geographically plausible candidates using cheap integer grid-cell equality, before running the more
expensive `JAROWINKLER_SIMILARITY` name-scoring function — the standard blocking pattern in entity
resolution, applied here to match supplier POIs to the production catalog.

## Repository structure

```
poi-de-capstone/
├── models/
│   ├── staging/        # silver layer: stg_supplier_a, stg_supplier_b, stg_supplier_base, ...
│   ├── intermediate/   # validation, matching and attribute comparison
│   └── marts/          # gold layer: 6 dimensions, 3 facts
├── seeds/               # 4 reference CSVs
├── snapshots/           # SCD Type 2 snapshots
├── macros/              # schema naming override
├── dags/                # Airflow DAG (poi_pipeline.py)
├── docs/                # diagram and screenshots
├── dbt_project.yml
└── profiles.yml          # gitignored — local Snowflake connection
```

## Setup

The bronze tables must already exist in Snowflake. The scripts that create and load them are not in this
repo yet.

```powershell
git clone https://github.com/reksahB/poi-de-capstone
cd poi-de-capstone
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install dbt-core dbt-snowflake
dbt deps
dbt build --profiles-dir .
```

`dbt build` runs seeds, models, snapshots and tests in dependency order.

## Known limits

- The data is generated sample data with planted errors, not real supplier data.
- The raw load and the seeds run outside the Airflow DAG.
- Snapshot history began after the first deliveries arrived, so the first version of each SCD2 record is dated
  1900-01-01. This assumes the earliest known value also applied to those deliveries.

## Author

Ganpa Bhasker. I spent 4 years evaluating supplier POI data quality, and built this project to learn the
engineering behind that work.