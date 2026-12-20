-- #############################################
-- Code to Setup the snowflake product_cp table
-- #############################################

-- Setup the Role as ACCOUNTADMIN
USE ROLE ACCOUNTADMIN;

-- Setup the Warehouse as COMPUTE_WH
USE WAREHOUSE COMPUTE_WH;

-- Create a COPY table in RAW schema to stage the data from the S3 Bucket
CREATE OR REPLACE TABLE DEA_BATCH_SCD2.RAW.PRODUCT_CP
(
    SOURCE_DATA     VARIANT,
    SOURCE_FILENAME STRING,
    INSERT_DTS      TIMESTAMP(6)
);
