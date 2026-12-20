-- ============================================================================
-- TEST 1 (Step 16): MySQL Setup & BATCH 1 — FULL LOAD (Day 1)
-- 10 clean records, first-time load
-- ============================================================================

-- Use the current database
USE dea;

-- Create the product table
CREATE TABLE dea.product (
    product_id    INT PRIMARY KEY,
    product_name  VARCHAR(255) NOT NULL,
    category      VARCHAR(100) NOT NULL,
    unit_price    DECIMAL(10,2) NOT NULL,
    quantity      INT NOT NULL,
    supplier_name VARCHAR(255),
    updated_at    DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

-- Insert Batch 1: Full Load (10 clean records)
INSERT INTO dea.product (product_id, product_name, category, unit_price, quantity, supplier_name) VALUES
-- Electronics
(1001, 'Laptop Pro 15',      'Electronics',     1299.99,   45, 'TechSupply Inc'),
(1002, 'Wireless Mouse',     'Electronics',       29.99,  150, 'Peripheral Corp'),
(1003, 'USB-C Cable',        'Electronics',       12.99,  500, 'CableWorks Ltd'),
(1004, '4K Monitor 27-inch', 'Electronics',      399.99,   30, 'TechSupply Inc'),
-- Furniture
(2001, 'Office Desk Oak',    'Furniture',        299.99,   20, 'Furniture Plus'),
(2002, 'Ergonomic Chair',    'Furniture',        249.99,   35, 'Comfort Seating'),
-- Office Supplies
(3001, 'A4 Paper Ream',      'Office Supplies',    5.99, 1000, 'PaperCo Wholesale'),
(3002, 'Ballpoint Pen Set',  'Office Supplies',    8.99,  500, 'Stationery World'),
(3003, 'Sticky Notes Pack',  'Office Supplies',    3.99,  800, 'PaperCo Wholesale'),
(3004, 'Desk Lamp LED',      'Office Supplies',   34.99,   60, 'Lighting Hub');

-- Select data from the table
SELECT * FROM dea.product;
