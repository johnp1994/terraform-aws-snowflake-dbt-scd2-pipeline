-- Stage 2.3 (Course Step 17): BATCH 2 — Incremental Load & SCD Type 2 Test
USE dea;

-- Update an existing product price/stock -> triggers SCD Type 2 versioning in PRODUCT_SNAPSHOT
UPDATE dea.product
SET unit_price = 34.99, quantity = 120
WHERE product_id = 1002;

-- Insert a new clean product -> proves incremental watermark extraction from S3 checkpoint
INSERT INTO dea.product (product_id, product_name, category, unit_price, quantity, supplier_name)
VALUES (1005, 'Mechanical Keyboard', 'Electronics', 119.99, 75, 'Peripheral Corp');

SELECT * FROM dea.product ORDER BY product_id;
