# POI Supplier Data Pipeline — Galaxy Schema on Snowflake + dbt

A production-style data engineering pipeline that ingests raw supplier POI (Points of Interest) feeds,
validates and deduplicates them, matches them against a production POI catalog, and models the result
as a galaxy schema (6 dimensions, 3 fact tables) for quality and enrichment analytics.

Built to learn the engineering behind processes I previously reviewed through an internal automated
platform — this project rebuilds that workflow in Snowflake, dbt, and (in progress) Airflow.

## Overview

Two supplier feeds (Supplier A, Supplier B) deliver POI records in different shapes and with different
data quality issues. This pipeline:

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
                              int_poi_attribute_compare  (next)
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
| Orchestration | Airflow|
| Language | SQL, Python |
| Version control | Git / GitHub |

## Data model

**Galaxy schema** — three fact tables at different grains, sharing six conformed dimensions, rather than
a single flat table or a classic single-fact star schema.

| Fact table | Grain | Status |
|---|---|---|
| `FACT_DATASET_ATTRIBUTE_QUALITY` | delivery × attribute × date | Not yet built |
| `FACT_SUPPLIER_ENRICHMENT` | delivery × date (incremental) | Not yet built |
| `FACT_INGESTION_DECISION` | delivery × date | Not yet built |

| Dimension | Type | Status |
|---|---|---|
| `DIM_SUPPLIER` | SCD Type 2 | Not yet built |
| `DIM_QUALITY_THRESHOLD` | SCD Type 2 | Not yet built |
| `DIM_MARKET` | Seed-based | Not yet built |
| `DIM_ATTRIBUTE` | Seed-based | Not yet built |
| `DIM_DATE` | Generated | Not yet built |
| `DIM_DELIVERY` | Seed/snapshot-based | Not yet built |

## Key engineering decisions

- **Coordinates stored as TEXT** (`latitude_txt`/`longitude_txt`), cast with `TRY_TO_DOUBLE` only when needed —
  casting to `FLOAT` at ingest silently drops trailing zeros.
- **`QUALIFY ROW_NUMBER()`** for all dedup and best-match selection, not correlated subqueries.
- **`NOT EXISTS` over `NOT IN`** for subquery exclusions — `NOT IN` against a subquery containing a single
  `NULL` silently returns zero rows for the entire query.
- **Grid-based geographic blocking** (`FLOOR(lat * 1000)` ≈ 111m cells) before running Jaro-Winkler name
  scoring, instead of a full cross join — keeps the expensive string comparison to a few thousand
  geographically-plausible candidate pairs instead of ~25 million.
- **`LEFT JOIN` (not `INNER`)** in the matching model, so supplier POIs with zero geographic candidates are
  preserved with an explicit `not_compared` status instead of silently disappearing.
- **Two independent match thresholds** (confirm ≥ 85, review 70–84): the upper threshold is a precision lever
  for auto-confirmed matches; the lower threshold is a recall lever for what even reaches human review.
  Moving one does not substitute for the other.
- **Explicit 25-column staging contract** enforced identically across both supplier feeds via `UNION ALL`
  with an explicit column list — never `SELECT *`, since a column reorder upstream would otherwise corrupt
  data silently.
- **Validation flags combined with `AND`, never `OR`** — `OR` logic produces false positives when checking
  for `NULL`s across multiple columns.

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
git clone <repo-url>
cd poi-de-capstone
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install dbt-snowflake
dbt deps
dbt seed --profiles-dir .
dbt run --profiles-dir .
dbt test --profiles-dir .
```

## Status

Actively in development. See commit history for daily progress.

## Author

[Ganpa Bhasker] — Showcasing the responsibilties and 4 years of POI data engineering.