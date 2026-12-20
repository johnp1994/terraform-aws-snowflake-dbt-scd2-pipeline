-- ###############################################
-- TEST 2 (Step 17): Verify Incremental & SCD2 in Snowflake
-- ###############################################

-- Setup the Role as ACCOUNTADMIN
USE ROLE ACCOUNTADMIN;

-- Setup the Warehouse as COMPUTE_WH
USE WAREHOUSE COMPUTE_WH;

-- Check the data in the product CP table
SELECT * FROM DEA_BATCH_SCD2.RAW.PRODUCT_CP;

-- Check the data in the product RAW table
SELECT * FROM DEA_BATCH_SCD2.RAW.PRODUCT_RAW ORDER BY PRODUCT_ID;

-- Check the data in the product TRANSFORMED table
SELECT * FROM DEA_BATCH_SCD2.TRANSFORMED.PRODUCT_TRANSFORMED ORDER BY PRODUCT_ID, UPDATE_DTS DESC;

-- Check the data in the product SNAPSHOT table
SELECT * FROM DEA_BATCH_SCD2.SNAPSHOT.PRODUCT_SNAPSHOT ORDER BY PRODUCT_ID, DBT_VALID_TO DESC;

-- Check full SCD2 version history for PRODUCT_ID = 1001 (expected: 2 rows — old closed + new active)
SELECT * FROM DEA_BATCH_SCD2.SNAPSHOT.PRODUCT_SNAPSHOT WHERE PRODUCT_ID = 1001;

-- Check current active record for PRODUCT_ID = 1001 (expected: 1 row — 'LAPTOP PRO 15 GEN2')
SELECT * FROM DEA_BATCH_SCD2.SNAPSHOT.PRODUCT_SNAPSHOT
WHERE PRODUCT_ID = 1001 AND DBT_VALID_TO IS NULL;
