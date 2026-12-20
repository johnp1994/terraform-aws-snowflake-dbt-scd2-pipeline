# dbt Project — Batch Processing with SCD Type 2 (`DEA_BATCH_SCD2`)

Medallion transformation and SCD Type 2 historization layer running on Snowflake (`DEA_BATCH_SCD2`):

- **RAW (Bronze):** `models/batch_scd2/product_raw.sql` — stages Parquet files from `@DEA_BATCH_SCD2.RAW.DEA_BATCH_SCD2_STAGE/data/product` via `copy_into_snowflake` pre-hook, guards against empty target tables with `COALESCE(MAX(INSERT_DTS), '1900-01-01'::TIMESTAMP_NTZ(6))`, and appends audit records.
- **TRANSFORMED (Silver):** `models/batch_scd2/product_transformed.sql` — filters incrementally against `COALESCE(MAX(UPDATE_DTS), '1900-01-01'::TIMESTAMP_NTZ(6))`, deduplicates multiple updates per `PRODUCT_ID` within a batch via `QUALIFY ROW_NUMBER() OVER (PARTITION BY SOURCE_DATA:product_id ORDER BY INSERT_DTS DESC) = 1` (preventing Snowflake `MERGE` duplicate-row DML errors), standardizes strings, casts types, merges on `PRODUCT_ID`, and runs automated dbt quality tests (`schema.yml`).
- **SNAPSHOT (Gold / SCD2):** `snapshots/product_snapshot.sql` — uses explicit column selection (`target_schema = "SNAPSHOT"`, `strategy = "check"`) to track attribute changes and maintain `DBT_VALID_FROM` / `DBT_VALID_TO`.

## Production Job Commands
```bash
dbt run -m product_raw
dbt run -m product_transformed
dbt test
dbt snapshot
```
