# Stage 06: End-to-End Pipeline Testing

Progressive validation suite verifying full ingestion, incremental watermarking + SCD Type 2 history, and Data Quality quarantine:

| Test | Folder | What It Validates |
| :--- | :--- | :--- |
| **Test 1** | [`test_01_full_data/`](test_01_full_data/) | Initial full load of 10 clean records from MySQL (`dea.product`) through AWS Glue → S3 Parquet → Snowflake (`PRODUCT_CP`, `PRODUCT_RAW`, `PRODUCT_TRANSFORMED`, `PRODUCT_SNAPSHOT`). |
| **Test 2** | [`test_02_incremental_data/`](test_02_incremental_data/) | Incremental checkpoint extraction (4 updates: `1001`, `1004`, `2002`, `3001` + 2 inserts: `1005`, `2003`) and SCD Type 2 versioning in `PRODUCT_SNAPSHOT`. |
| **Test 3** | [`test_03_invalid_data/`](test_03_invalid_data/) | Data Quality quarantine of 3 invalid records (`4001` negative price, `4003` negative quantity, `4007` NULL supplier) to S3 Error Bucket while loading 4 valid changes (`1002`, `3001`, `3005`, `3006`). |

## How to Run Test 1 (Full Data)
1. Run `test_01_full_data/01_mysql_setup_and_full_load.sql` in MySQL Workbench.
2. Trigger the AWS Glue extraction job (`dea-batch-scd2-mysql-data-extract-glue-job`).
3. Run the dbt Cloud job (`dea-batch-scd2-snowflake-dbt-job`).
4. Run `test_01_full_data/02_snowflake_verify_full_load.sql` in Snowflake and confirm 10 rows across `PRODUCT_CP`, `PRODUCT_RAW`, `PRODUCT_TRANSFORMED`, and `PRODUCT_SNAPSHOT` (all active with `DBT_VALID_TO IS NULL`).

## How to Run Test 2 (Incremental Data + SCD2)
1. Run `test_02_incremental_data/01_mysql_incremental_load.sql` in MySQL Workbench (updates `1001`, `1004`, `2002`, `3001` and inserts `1005`, `2003`).
2. Re-run AWS Glue (`dea-batch-scd2-mysql-data-extract-glue-job`) — only the 6 changed/new rows are extracted via the S3 checkpoint.
3. Re-run the dbt Cloud job (`dea-batch-scd2-snowflake-dbt-job`).
4. Run `test_02_incremental_data/02_snowflake_verify_incremental_scd2.sql` in Snowflake and confirm 12 active rows in `PRODUCT_TRANSFORMED` and 16 total rows in `PRODUCT_SNAPSHOT` (e.g., 2 rows for `PRODUCT_ID = 1001`: original closed with `DBT_VALID_TO`, new `'LAPTOP PRO 15 GEN2'` active with `DBT_VALID_TO IS NULL`).

## How to Run Test 3 (Invalid Data / DQ Quarantine + 3-Version SCD2)
1. Run `test_03_invalid_data/01_mysql_invalid_and_incremental_load.sql` in MySQL Workbench (2 clean updates `1002`/`3001`, 2 clean inserts `3005`/`3006`, and 3 bad rows `4001`/`4003`/`4007`).
2. Re-run AWS Glue (`dea-batch-scd2-mysql-data-extract-glue-job`) — 4 valid rows land in `s3://<data-bucket>/data/product/` and 3 rejected rows land in `s3://<error-bucket>/dq_errors/product/` tagged with `dq_failure_reasons`.
3. Re-run the dbt Cloud job (`dea-batch-scd2-snowflake-dbt-job`).
4. Run `test_03_invalid_data/02_snowflake_verify_dq_and_scd2.sql` in Snowflake and confirm:
   - `PRODUCT_TRANSFORMED` has 14 clean products (`0` rows for `4001`, `4003`, `4007`).
   - `PRODUCT_SNAPSHOT` shows all **3** historical versions of `PRODUCT_ID = 3001` across Day 1 (`5.99`), Day 2 (`6.49`), and Day 3 (`6.99`, `DBT_VALID_TO IS NULL`).
