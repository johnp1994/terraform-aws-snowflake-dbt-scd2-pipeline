-- Stage 2.4 (Course Step 18): BATCH 3 — Invalid Data (Data Quality Quarantine Test)
-- AWS Glue catches NEGATIVE_PRICE, NEGATIVE_QUANTITY, and NULL_SUPPLIER_NAME
-- and routes these rows to s3://<error-bucket>/dq_errors/product/ instead of Snowflake.
USE dea;

INSERT INTO dea.product (product_id, product_name, category, unit_price, quantity, supplier_name) VALUES
(9001, 'Corrupt Negative Price Item', 'Electronics', -15.00, 10, 'BadData Vendor'),
(9002, 'Missing Supplier Item',       'Furniture',   199.99, -5, NULL);

SELECT * FROM dea.product WHERE product_id IN (9001, 9002);
