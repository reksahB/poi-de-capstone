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

```
Bronze (raw)          Silver (staging)              Gold (marts)
─────────────         ──────────────────             ─────────────
supplier_a_raw   ──►   stg_supplier_a   ─┐
supplier_b_raw   ──►   stg_supplier_b   ─┼─► stg_supplier_base ─► stg_supplier_rich
production_poi   ──►   stg_production_poi│      (UNION ALL)         (+ category_id)
delivery_metadata──►   stg_delivery_metadata            │
                                                          ▼
                                              stg_supplier_dedup
                                          (QUALIFY, within-supplier dedup)
                                                          │
                                                          ▼
                                          stg_poi_validation_results
                                              (8 quality flags)
                                                          │
                                                          ▼
                                              int_poi_match
                                 (grid-blocking + Jaro-Winkler + match_status)
                                                          │
                                                          ▼
                              int_poi_attribute_compare
                                                          │
                                 ┌────────────────────────┼────────────────────────┐
                                 ▼                        ▼                        ▼
                  FACT_DATASET_ATTRIBUTE_QUALITY  FACT_SUPPLIER_ENRICHMENT  FACT_INGESTION_DECISION
                          (delivery×attribute×date)    (delivery×date, incr.)   (delivery×date)
                                 ▲                        ▲                        ▲
                                 └──────────── DIM_SUPPLIER (SCD2), DIM_QUALITY_THRESHOLD (SCD2),
                                               DIM_MARKET, DIM_ATTRIBUTE, DIM_DATE, DIM_DELIVERY
```

Interactive version: [pipeline diagram](https://claude.ai/artifact/54agagfJ7VzCpPMCfTd5He)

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
| `FACT_DATASET_ATTRIBUTE_QUALITY` | delivery × attribute × date |
| `FACT_SUPPLIER_ENRICHMENT` | delivery × date (incremental) |
| `FACT_INGESTION_DECISION` | delivery × date |

| Dimension | Type |
|---|---|
| `DIM_SUPPLIER` | SCD Type 2 |
| `DIM_QUALITY_THRESHOLD` | SCD Type 2 |
| `DIM_MARKET` | Seed-based |
| `DIM_ATTRIBUTE` | Seed-based |
| `DIM_DATE` | Generated |
| `DIM_DELIVERY` | Seed/snapshot-based |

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
Static reference data (`category_map`, `country_state_ref`) is version-controlled as CSV seed files
rather than hardcoded in SQL or loaded as a mutable table, so lookup values are reviewable in a pull
request like any other code change.

### dbt snapshots (SCD Type 2)
Slowly changing dimensions (`DIM_SUPPLIER`, `DIM_QUALITY_THRESHOLD`) are tracked with dbt snapshots,
preserving history of attribute changes over time rather than overwriting in place.

### Materialization strategy
Models are deliberately mixed: `view` for cheap/small models, `table` for expensive or heavily-reused
models (safe to rerun — a table materialization drops and recreates, so it's naturally idempotent), and
`incremental` reserved only for the one model where full-refresh cost is actually prohibitive
(`FACT_SUPPLIER_ENRICHMENT`) — incremental models carry real risk (partial state, late-arriving data)
that isn't worth taking on by default.

### Geographic grid-blocking + Jaro-Winkler matching
`int_poi_match` pre-filters ~25M possible supplier-to-production pairs down to a few thousand
geographically-plausible candidates using cheap integer grid-cell equality, before running the more
expensive `JAROWINKLER_SIMILARITY` name-scoring function — the standard blocking pattern in entity
resolution, applied here to deduplicate POIs across supplier catalogs.

## Repository structure

```
poi-de-capstone/
├── models/
│   ├── staging/        # silver layer: stg_supplier_a, stg_supplier_b, stg_supplier_base, ...
│   ├── intermediate/   # int_poi_match, int_poi_attribute_compare
│   └── marts/          # gold layer: dimensions and fact tables
├── seeds/               # category_map.csv, country_state_ref.csv
├── snapshots/            # SCD Type 2 snapshots
├── tests/                # dbt generic + singular tests
├── dbt_project.yml
└── profiles.yml          # gitignored — local Snowflake connection
```

## Setup

```powershell
git clone https://github.com/reksahB/poi-de-capstone
cd poi-de-capstone
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install dbt-snowflake
dbt deps
dbt seed --profiles-dir .
dbt run --profiles-dir .
dbt test --profiles-dir .
```

## Author

[Ganpa Bhasker] — Showcasing the responsibilties and 4 years of POI data engineering.