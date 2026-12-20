-- #####################################################
-- Stage 4.3: Assign RSA Public Key for dbt Key-Pair Auth
-- #####################################################
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE COMPUTE_WH;

ALTER USER <YOUR_USER_NAME> SET RSA_PUBLIC_KEY='<YOUR_RSA_PUBLIC_KEY>';
