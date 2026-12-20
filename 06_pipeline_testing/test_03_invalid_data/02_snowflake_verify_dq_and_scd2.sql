-- ###############################################
-- TEST 3 (Step 18): Verify DQ Quarantine & 3-Version SCD2 in Snowflake
-- ###############################################

-- Setup the Role as ACCOUNTADMIN
USE ROLE ACCOUNTADMIN;

-- Setup the Warehouse as COMPUTE_WH
USE WAREHOUSE COMPUTE_WH;

-- Check the data in the product CP table (expected: only the 4 valid rows from Batch 3)
SELECT * FROM DEA_BATCH_SCD2.RAW.PRODUCT_CP;

-- Check the data in the product RAW table
SELECT * FROM DEA_BATCH_SCD2.RAW.PRODUCT_RAW ORDER BY PRODUCT_ID;

-- Check the data in the product TRANSFORMED table (expected: 14 valid products; NO 4001/4003/4007)
SELECT * FROM DEA_BATCH_SCD2.TRANSFORMED.PRODUCT_TRANSFORMED ORDER BY PRODUCT_ID, UPDATE_DTS DESC;

-- Check the data in the product SNAPSHOT table
SELECT * FROM DEA_BATCH_SCD2.SNAPSHOT.PRODUCT_SNAPSHOT ORDER BY PRODUCT_ID, DBT_VALID_TO DESC;

-- Check full 3-version SCD2 history for PRODUCT_ID = 3001 (Day 1 -> Day 2 -> Day 3)
SELECT * FROM DEA_BATCH_SCD2.SNAPSHOT.PRODUCT_SNAPSHOT WHERE PRODUCT_ID = 3001;

-- Check current active record for PRODUCT_ID = 3001 (expected: unit_price = 6.99, quantity = 800)
SELECT * FROM DEA_BATCH_SCD2.SNAPSHOT.PRODUCT_SNAPSHOT
WHERE PRODUCT_ID = 3001 AND DBT_VALID_TO IS NULL;

-- Confirm quarantined bad records (4001, 4003, 4007) never entered Snowflake (expected: 0 rows)
SELECT * FROM DEA_BATCH_SCD2.TRANSFORMED.PRODUCT_TRANSFORMED
WHERE PRODUCT_ID IN (4001, 4003, 4007);
