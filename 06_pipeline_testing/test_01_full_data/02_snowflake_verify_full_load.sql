-- ###############################################
-- TEST 1 (Step 16): Verify Full Load in Snowflake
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

-- Check the data in the product SNAPSHOT table for a particular ID
SELECT * FROM DEA_BATCH_SCD2.SNAPSHOT.PRODUCT_SNAPSHOT
WHERE PRODUCT_ID = 1002 AND DBT_VALID_TO IS NULL;
