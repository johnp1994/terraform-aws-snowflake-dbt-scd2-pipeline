terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
  # PRODUCTION NOTE: In team/client engagements, store state remotely in S3 with locking:
  # backend "s3" {
  #   bucket       = "my-org-terraform-state"
  #   key          = "dea-batch-scd2/terraform.tfstate"
  #   region       = "us-east-1"
  #   use_lockfile = true
  #   encrypt      = true
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "dea-batch-scd2"
      Environment = "prod"
      ManagedBy   = "Terraform"
    }
  }
}

# Built-in data sources read live AWS metadata (account ID & AZs) with zero hardcoding
data "aws_caller_identity" "current" {}
data "aws_availability_zones" "available" {
  state = "available"
}


resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "dea-batch-scd2-vpc" }
}


resource "aws_subnet" "subnet_01" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true
  tags = {
    Name = "dea-batch-scd2-subnet-01"
  }
}

resource "aws_subnet" "subnet_02" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.2.0/24"
  availability_zone       = data.aws_availability_zones.available.names[1]
  map_public_ip_on_launch = true
  tags = {
    Name = "dea-batch-scd2-subnet-02"
  }
}


resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "dea-batch-scd2-igw" }
}

resource "aws_route_table" "main" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
  tags = { Name = "dea-batch-scd2-route-table" }
}

resource "aws_route_table_association" "sub1" {
  subnet_id      = aws_subnet.subnet_01.id
  route_table_id = aws_route_table.main.id
}

resource "aws_route_table_association" "sub2" {
  subnet_id      = aws_subnet.subnet_02.id
  route_table_id = aws_route_table.main.id
}

resource "aws_security_group" "main" {
  name        = "dea-batch-scd2-sg"
  description = "Least-privilege SG for RDS MySQL and AWS Glue ENIs"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "MySQL 3306 from admin workstation only"
    from_port   = 3306
    to_port     = 3306
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  # Required by AWS Glue: self-referencing inbound rule for Glue ENIs
  ingress {
    description = "AWS Glue self-referencing ENI traffic"
    from_port   = 0
    to_port     = 65535
    protocol    = "tcp"
    self        = true
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "dea-batch-scd2-sg" }
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.main.id]
  tags              = { Name = "dea-batch-scd2-endpoint" }
}


locals {
  s3_buckets = {
    data  = "dea-batch-scd2-data-bucket${var.bucket_suffix}"
    error = "dea-batch-scd2-error-bucket${var.bucket_suffix}"
  }
}


resource "aws_s3_bucket" "buckets" {
  for_each      = local.s3_buckets
  bucket        = each.value
  force_destroy = true
}


resource "aws_s3_bucket_public_access_block" "buckets" {
  for_each                = aws_s3_bucket.buckets
  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "buckets" {
  for_each = aws_s3_bucket.buckets
  bucket   = each.value.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_versioning" "buckets" {
  for_each = aws_s3_bucket.buckets
  bucket   = each.value.id
  versioning_configuration { status = "Enabled" }
}

# ── IAM ROLES (LEAST PRIVILEGE) ────────────────────────────────────────────
resource "aws_iam_role" "glue_role" {
  name = "dea-batch-scd2-aws-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "glue.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

data "aws_iam_policy_document" "snowflake_s3_read" {
  statement {
    sid       = "ListDataBucket"
    actions   = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = [aws_s3_bucket.buckets["data"].arn]
  }
  statement {
    sid       = "ReadParquetObjects"
    actions   = ["s3:GetObject", "s3:GetObjectVersion"]
    resources = ["${aws_s3_bucket.buckets["data"].arn}/*"]
  }
}


resource "aws_iam_role_policy_attachment" "glue_service" {
  role       = aws_iam_role.glue_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

data "aws_iam_policy_document" "glue_s3_rw" {
  statement {
    actions   = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = [aws_s3_bucket.buckets["data"].arn, aws_s3_bucket.buckets["error"].arn]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.buckets["data"].arn}/*", "${aws_s3_bucket.buckets["error"].arn}/*"]
  }
}

resource "aws_iam_role_policy" "glue_s3_inline" {
  name   = "dea-batch-scd2-glue-s3-scoped"
  role   = aws_iam_role.glue_role.id
  policy = data.aws_iam_policy_document.glue_s3_rw.json
}

resource "aws_iam_role" "snowflake_role" {
  name = "dea-batch-scd2-snowflake-role"
  assume_role_policy = var.snowflake_iam_user_arn != null ? jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = var.snowflake_iam_user_arn }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "sts:ExternalId" = var.snowflake_external_id } }
    }]
    }) : jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "snowflake_s3_inline" {
  name   = "dea-batch-scd2-snowflake-s3-readonly"
  role   = aws_iam_role.snowflake_role.id
  policy = data.aws_iam_policy_document.snowflake_s3_read.json
}
# ── RDS MYSQL ──────────────────────────────────────────────────────────────
# ── RDS MYSQL ──────────────────────────────────────────────────────────────
resource "aws_db_subnet_group" "main" {
  name       = "dea-batch-scd2-db-subnet-group"
  subnet_ids = [aws_subnet.subnet_01.id, aws_subnet.subnet_02.id]
}

resource "aws_db_instance" "mysql" {
  identifier             = "dea-batch-scd2"
  db_name                = "dea"
  engine                 = "mysql"
  engine_version         = "8.0"
  instance_class         = "db.t3.micro"
  allocated_storage      = 20
  storage_encrypted      = true
  username               = var.db_username
  password               = var.db_password
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.main.id]
  publicly_accessible    = true
  skip_final_snapshot    = true
}

# ── AWS GLUE (CONNECTION, SCRIPTS, JOBS, WORKFLOW & TRIGGER) ───────────────
resource "aws_s3_object" "glue_test_script" {
  bucket = aws_s3_bucket.buckets["data"].id
  key    = "scripts/glue_test_job.py"
  source = "${path.module}/../03_ingestion_glue/glue_test_job.py"
  etag   = filemd5("${path.module}/../03_ingestion_glue/glue_test_job.py")
}

resource "aws_s3_object" "glue_extract_script" {
  bucket = aws_s3_bucket.buckets["data"].id
  key    = "scripts/glue_extract_job.py"
  source = "${path.module}/../03_ingestion_glue/glue_extract_job.py"
  etag   = filemd5("${path.module}/../03_ingestion_glue/glue_extract_job.py")
}

resource "aws_glue_connection" "rds" {
  name = "dea-batch-scd2-rds-connection"

  connection_properties = {
    JDBC_CONNECTION_URL = "jdbc:mysql://${aws_db_instance.mysql.endpoint}/${aws_db_instance.mysql.db_name}"
    USERNAME            = var.db_username
    PASSWORD            = var.db_password
  }

  physical_connection_requirements {
    availability_zone      = aws_subnet.subnet_01.availability_zone
    security_group_id_list = [aws_security_group.main.id]
    subnet_id              = aws_subnet.subnet_01.id
  }
}

resource "aws_glue_job" "test_job" {
  name         = "dea-batch-scd2-mysql-glue-test-job"
  role_arn     = aws_iam_role.glue_role.arn
  max_capacity = 0.0625
  connections  = [aws_glue_connection.rds.name]

  command {
    name            = "pythonshell"
    python_version  = "3.9"
    script_location = "s3://${aws_s3_bucket.buckets["data"].bucket}/${aws_s3_object.glue_test_script.key}"
  }

  default_arguments = {
    "--additional-python-modules" = "pymysql"
    "--AWS_REGION"                = var.aws_region
    "--GLUE_CONNECTION_NAME"      = aws_glue_connection.rds.name
  }
}

resource "aws_glue_job" "extract_job" {
  name         = "dea-batch-scd2-mysql-data-extract-glue-job"
  role_arn     = aws_iam_role.glue_role.arn
  max_capacity = 0.0625
  connections  = [aws_glue_connection.rds.name]

  command {
    name            = "pythonshell"
    python_version  = "3.9"
    script_location = "s3://${aws_s3_bucket.buckets["data"].bucket}/${aws_s3_object.glue_extract_script.key}"
  }

  default_arguments = {
    "library-set"                 = "analytics"
    "--additional-python-modules" = "pymysql"
    "--AWS_REGION"                = var.aws_region
    "--GLUE_CONNECTION_NAME"      = aws_glue_connection.rds.name
    "--S3_DATA_BUCKET"            = aws_s3_bucket.buckets["data"].bucket
    "--S3_ERROR_BUCKET"           = aws_s3_bucket.buckets["error"].bucket
  }
}

resource "aws_glue_workflow" "extract_workflow" {
  name = "dea-batch-scd2-mysql-data-extract-glue-workflow"
}

resource "aws_glue_trigger" "extract_trigger" {
  name          = "dea-batch-scd2-mysql-data-extract-glue-workflow-trigger"
  type          = "SCHEDULED"
  schedule      = "cron(0 2 * * ? *)"
  workflow_name = aws_glue_workflow.extract_workflow.name
  enabled       = false

  actions {
    job_name = aws_glue_job.extract_job.name
  }
}

# ── OUTPUTS ────────────────────────────────────────────────────────────────
output "rds_hostname" {
  value = aws_db_instance.mysql.address
}

output "snowflake_role_arn" {
  value = aws_iam_role.snowflake_role.arn
}

output "s3_data_bucket" {
  value = aws_s3_bucket.buckets["data"].bucket
}

output "s3_error_bucket" {
  value = aws_s3_bucket.buckets["error"].bucket
}



