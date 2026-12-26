-- 01_database.sql
-- Creates the warehouse, database and schemas. Run this file first.

CREATE WAREHOUSE IF NOT EXISTS poi_wh
  WAREHOUSE_SIZE = 'XSMALL'
  AUTO_SUSPEND = 60
  AUTO_RESUME = TRUE;

CREATE DATABASE IF NOT EXISTS poi_db;

CREATE SCHEMA IF NOT EXISTS poi_db.bronze;   -- raw files, unchanged
CREATE SCHEMA IF NOT EXISTS poi_db.silver;   -- cleaned, deduplicated, matched
CREATE SCHEMA IF NOT EXISTS poi_db.gold;     -- dimensions and facts

USE WAREHOUSE poi_wh;

-- dbt logs in with a key pair, not a password.
-- Replace both placeholders, then uncomment and run:
-- ALTER USER <your_user> SET RSA_PUBLIC_KEY = '<your_public_key>';
