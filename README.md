# End-to-End Batch Data Pipeline with SCD Type 2 (Terraform, AWS, Snowflake & dbt)

![Terraform](https://img.shields.io/badge/Terraform-IaC-7B42BC?logo=terraform&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-VPC%20%7C%20RDS%20%7C%20Glue%20%7C%20S3%20%7C%20IAM-FF9900?logo=amazonaws&logoColor=white)
![Snowflake](https://img.shields.io/badge/Snowflake-Medallion%20Warehouse-29B5E8?logo=snowflake&logoColor=white)
![dbt](https://img.shields.io/badge/dbt-SCD%20Type%202%20%26%20Tests-FF694B?logo=dbt&logoColor=white)
![Python](https://img.shields.io/badge/Python-PyArrow%20%7C%20Pandas%20%7C%20PyMySQL-3776AB?logo=python&logoColor=white)

An enterprise-grade, **Infrastructure-as-Code (IaC)** batch data engineering pipeline that incrementally extracts operational data from **Amazon RDS (MySQL)** via **AWS Glue**, enforces shift-left **Data Quality quarantine** into **Amazon S3 (Snappy Parquet)**, ingests via keyless **IAM Role authentication** into **Snowflake**, and maintains full **Slowly Changing Dimension Type 2 (SCD2)** historical tracking through a **Medallion Architecture (`RAW` → `TRANSFORMED` → `SNAPSHOT`)** in **dbt**.

---

## Architecture Overview

![End-to-End Pipeline Architecture](docs/architecture_diagram.png)

### Business & Engineering Problems Solved
1. **Eliminates Cloud Click-Ops Drift:** The entire AWS stack (VPC, Multi-AZ subnets, security groups, S3 Gateway endpoint, encrypted/versioned S3 data lake, least-privilege IAM roles, encrypted RDS MySQL, and Glue ETL/workflow) is reproducible from code in ~5 minutes and tears down with one command.
2. **Shift-Left Data Quality Gate:** Malformed records (`unit_price < 0`, `quantity < 0`, `supplier_name IS NULL/blank`) are intercepted in AWS Glue, tagged with explicit `dq_failure_reasons`, and quarantined to a dedicated **S3 Error Bucket**—preventing bad data from ever polluting Snowflake.
3. **Cost-Optimized Incremental Processing:** S3 watermark checkpointing (`checkpoint/product_checkpoint.json`) extracts only rows modified since the previous run (`updated_at > last_run_time`), compressing valid output as Snappy Parquet over a **free S3 Gateway VPC Endpoint** (avoiding ~$32/mo NAT Gateway costs).
4. **Auditable Temporal Analytics (SCD Type 2):** Every attribute change (`PRODUCT_NAME`, `PRODUCT_CATEGORY`, `PRODUCT_PRICE`, `PRODUCT_STOCK_QUANTITY`, `PRODUCT_SUPPLIER_NAME`) is versioned with `DBT_VALID_FROM` and `DBT_VALID_TO` for accurate point-in-time historical queries.

---

## Repository Structure (Ordered by Pipeline Stage)

| Stage | Directory | Contents & Responsibility |
| :--- | :--- | :--- |
| **01** | [`01_infrastructure_terraform/`](01_infrastructure_terraform/) | Complete Terraform IaC (`main.tf`, `variables.tf`, `terraform.tfvars.example`) provisioning VPC, subnets, IP-locked SG, S3 Gateway Endpoint, SSE-S3/versioned buckets, least-privilege IAM roles, encrypted RDS MySQL, and AWS Glue connection/jobs/workflow/trigger. |
| **02** | [`02_source_mysql/`](02_source_mysql/) | Operational MySQL DDL (`dea.product`) and progressive datasets for Full, Incremental, and Invalid DQ testing. |
| **03** | [`03_ingestion_glue/`](03_ingestion_glue/) | Parameterized AWS Glue Python Shell scripts (`glue_test_job.py`, `glue_extract_job.py`) using `getResolvedOptions`, S3 JSON checkpoints, 3 DQ rules, and PyArrow Snappy Parquet writes. |
| **04** | [`04_warehouse_snowflake/`](04_warehouse_snowflake/) | Snowflake database/schemas (`DEA_BATCH_SCD2`), keyless IAM Storage Integration (`DEA_BATCH_SCD2_INT`), External Stage, `PRODUCT_CP` staging table, RSA key-pair auth, and verification SQL. |
| **05** | [`05_transformation_dbt/`](05_transformation_dbt/) | dbt Medallion project: `generate_schema_name` & `copy_into_snowflake` macros, `product_raw` (Bronze append), `product_transformed` (Silver merge + deduplication + tests), and `product_snapshot` (Gold SCD2 check strategy). |
| **06** | [`06_pipeline_testing/`](06_pipeline_testing/) | End-to-end 3-batch test suite (**Test 1: Full Load**, **Test 2: Incremental + SCD2**, **Test 3: Invalid Data / DQ Quarantine**) with paired MySQL and Snowflake verification scripts. |
| **07** | [`07_teardown_cleanup/`](07_teardown_cleanup/) | `terraform destroy` runbook plus AWS CLI audit and cleanup PowerShell scripts (`01_audit_live_aws_resources.ps1`, `02_destroy_untracked_aws_resources.ps1`). |
| **Docs** | [`docs/`](docs/) | Architecture diagram plus step-by-step AWS Console and Terraform IaC walkthrough guides. |

---

## Architecture Decision Records (ADRs) & Production Hardening

| Decision | Chosen Design | Trade-Off & Rationale |
| :--- | :--- | :--- |
| **Glue → S3 Private Traffic** | **S3 Gateway VPC Endpoint (\$0)** | Avoids ~\$32/mo NAT Gateway + per-GB data processing charges while keeping Glue-to-S3 traffic strictly on the AWS private backbone. |
| **Cross-Cloud Auth (Snowflake ↔ S3)** | **Keyless IAM Role + `ExternalId` (Two-Phase Terraform Apply)** | Eliminates static AWS access keys and credential rotation risk; IAM policy is scoped read-only strictly to the Data Bucket ARN (never `AmazonS3FullAccess`). |
| **Snowflake ↔ dbt Auth** | **2048-bit RSA Key-Pair** | Replaces password-based authentication with cryptographic key-pair login. |
| **Glue Compute Engine** | **Python Shell (`0.0625` DPU) + PyArrow** | ~95% cheaper than provisioning multi-DPU Spark clusters for small-to-medium incremental batch workloads. |
| **Silver Merge Resilience** | **`TRUNCATE TABLE` + `COALESCE` + `QUALIFY ROW_NUMBER()`** | `TRUNCATE` clears `PRODUCT_CP` without row-level DML overhead; `COALESCE` guards empty-table watermarks against `NULL`; `QUALIFY ROW_NUMBER()` deduplicates multiple updates per `PRODUCT_ID` before `MERGE` to prevent Snowflake duplicate-row DML errors. |
| **Gold SCD2 Strategy** | **dbt `strategy = "check"` + Explicit Column List** | Detects silent source updates even when `updated_at` fails to refresh, and insulates `PRODUCT_SNAPSHOT` from upstream schema drift. |

---

## End-to-End Validation Results (3 Progressive Batches)

| Test Suite | Source Operation (MySQL `dea.product`) | Verified Pipeline Outcome (AWS S3 + Snowflake + dbt) |
| :--- | :--- | :--- |
| **Test 1 — Full Load** ([`test_01_full_data/`](06_pipeline_testing/test_01_full_data/)) | Initial insert of 10 clean products across 3 categories | 10 Parquet rows landed in S3; 10 rows across `PRODUCT_RAW`, `PRODUCT_TRANSFORMED`, and `PRODUCT_SNAPSHOT` (all `DBT_VALID_TO IS NULL`). |
| **Test 2 — Incremental + SCD2** ([`test_02_incremental_data/`](06_pipeline_testing/test_02_incremental_data/)) | 4 updates (`1001`, `1004`, `2002`, `3001`) + 2 new inserts (`1005`, `2003`) | S3 checkpoint extracted only the 6 changed/new rows; `PRODUCT_TRANSFORMED` merged to 12 current rows; `PRODUCT_SNAPSHOT` closed prior versions (`DBT_VALID_TO` populated) and inserted active versions (16 total rows). |
| **Test 3 — Invalid DQ Quarantine** ([`test_03_invalid_data/`](06_pipeline_testing/test_03_invalid_data/)) | 4 valid changes (`1002`, `3001`, `3005`, `3006`) + 3 corrupted rows (`4001` negative price, `4003` negative qty, `4007` NULL supplier) | 3 bad rows quarantined to `s3://<error-bucket>/dq_errors/product/` with `dq_failure_reasons`; `0` corrupted rows entered Snowflake; `PRODUCT_ID = 3001` verified with **3 full historical SCD2 versions** (`5.99` → `6.49` → `6.99`). |

---

## Quick Start (Deploy to Any AWS Account in ~6 Minutes)

### Prerequisites
- AWS CLI configured (`aws sts get-caller-identity`)
- Terraform `>= 1.6.0`
- Snowflake account (`ACCOUNTADMIN` role) & dbt Cloud (or dbt Core with `dbt-snowflake`)

### 1. Provision AWS Infrastructure (Phase 1)
```powershell
cd 01_infrastructure_terraform
Copy-Item terraform.tfvars.example terraform.tfvars   # Fill in your region, IPv4/32, and DB password
terraform init
terraform plan
terraform apply
terraform output   # Copy rds_hostname, snowflake_role_arn, s3_data_bucket
```

### 2. Wire Snowflake Keyless S3 Trust (Phase 2 In-Place Apply)
1. Run [`04_warehouse_snowflake/01_aws_snowflake_integration.sql`](04_warehouse_snowflake/01_aws_snowflake_integration.sql) through `DESC INTEGRATION DEA_BATCH_SCD2_INT;`.
2. Paste `STORAGE_AWS_IAM_USER_ARN` and `STORAGE_AWS_EXTERNAL_ID` into `01_infrastructure_terraform/terraform.tfvars`.
3. Re-run `terraform apply` (updates only `aws_iam_role.snowflake_role` in-place), then create and test the External Stage (`ls @DEA_BATCH_SCD2.RAW.DEA_BATCH_SCD2_STAGE;`).

### 3. Run the Medallion Pipeline & 3-Batch Test Suite
1. Configure dbt RSA key-pair auth ([`04_warehouse_snowflake/03_dbt_user_rsa_key.sql`](04_warehouse_snowflake/03_dbt_user_rsa_key.sql)) and create `PRODUCT_CP` ([`04_warehouse_snowflake/02_setup_product_cp.sql`](04_warehouse_snowflake/02_setup_product_cp.sql)).
2. Execute dbt job **`dea-batch-scd2-snowflake-dbt-job`** (`Production` / branch `main`):
   ```bash
   dbt run -m product_raw
   dbt run -m product_transformed
   dbt test
   dbt snapshot
   ```
3. Follow [`06_pipeline_testing/README.md`](06_pipeline_testing/README.md) to run Tests 1–3.

### 4. Tear Down All AWS Resources (Zero Ongoing Cost)
```powershell
cd 01_infrastructure_terraform
terraform destroy
```

---

## Security & Git Hygiene
- `.gitignore` excludes all local secrets and state files (`terraform.tfvars`, `*.tfstate*`, `*.bak`, `.terraform/`, `*.p8`, `**/logs/`, `**/target/`).
- RDS port `3306` is restricted strictly to `var.my_ip_cidr` (`/32`) and encrypted at rest (`storage_encrypted = true`); S3 buckets enforce public-access block, SSE-S3 encryption (`AES256`), and versioning.
