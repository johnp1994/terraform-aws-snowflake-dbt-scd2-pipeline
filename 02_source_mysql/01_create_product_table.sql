-- Stage 2.1: Create operational source table in MySQL RDS (`dea`)
USE dea;

CREATE TABLE IF NOT EXISTS dea.product (
    product_id    INT PRIMARY KEY,
    product_name  VARCHAR(255) NOT NULL,
    category      VARCHAR(100) NOT NULL,
    unit_price    DECIMAL(10,2) NOT NULL,
    quantity      INT NOT NULL,
    supplier_name VARCHAR(255),
    updated_at    DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);
