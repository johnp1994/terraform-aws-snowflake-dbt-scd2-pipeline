# Stage 07: Infrastructure Teardown & Cost Cleanup (Course Step 19)

Tearing down the AWS environment cleanly stops all hourly RDS MySQL charges while keeping your complete IaC (`01_infrastructure_terraform/main.tf`), SQL, Glue scripts, and dbt models intact so you can rebuild the entire stack anytime in ~5 minutes.

---

## Option A: Standard Terraform Teardown (When Deployed via `terraform apply`)
Now that `01_infrastructure_terraform/main.tf` includes **all** AWS resources (VPC, S3, IAM, RDS, **and** AWS Glue Connection/Jobs/Workflow/Trigger), a full Terraform deployment tears down with one command:

```powershell
cd 01_infrastructure_terraform
aws sts get-caller-identity   # Confirm active AWS account
terraform plan -destroy       # Dry-run preview
terraform destroy             # Type 'yes' to remove VPC, S3, IAM, RDS & Glue
terraform state list          # Confirm empty state
```

---

## Option B: Audit & Destroy Live Resources Created Outside Terraform State
If your `terraform.tfstate` is empty (e.g., resources were created manually in the AWS Console), `terraform destroy` will report `0 destroyed`. Use the two helper scripts in this folder instead:

1. **First, refresh your AWS CLI credentials** (if `aws sts get-caller-identity` shows `InvalidClientTokenId`):
   ```powershell
   aws configure   # Enter an active Access Key ID / Secret for your AWS account, region us-east-2
   ```
2. **Audit every live `dea-batch-scd2` resource in your account:**
   ```powershell
   .\07_teardown_cleanup\01_audit_live_aws_resources.ps1 -Region us-east-2
   ```
3. **Destroy all untracked `dea-batch-scd2` resources in clean dependency order (Glue → RDS → S3 → IAM → VPC):**
   ```powershell
   .\07_teardown_cleanup\02_destroy_untracked_aws_resources.ps1 -Region us-east-2
   ```
4. **Re-run the audit script** to confirm every table comes back empty.

---

## Optional: Clean Up Snowflake & dbt Cloud
- **Snowflake:**
  ```sql
  USE ROLE ACCOUNTADMIN;
  ALTER WAREHOUSE COMPUTE_WH SUSPEND;
  -- Optional: DROP DATABASE DEA_BATCH_SCD2;
  -- Optional: DROP STORAGE INTEGRATION DEA_BATCH_SCD2_INT;
  ```
- **dbt Cloud:** Disable any scheduled triggers on `dea-batch-scd2-snowflake-dbt-job`.
