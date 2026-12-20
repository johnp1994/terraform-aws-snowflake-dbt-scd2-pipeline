variable "aws_region" {
  type    = string
  default = "us-east-2"
}

variable "bucket_suffix" {
  type    = string
  default = "-johnp"
}

variable "my_ip_cidr" {
  description = "Your public IPv4 in CIDR notation (e.g., 203.0.113.10/32) — supplied via terraform.tfvars"
  type        = string
}

variable "db_username" {
  type    = string
  default = "admin"
}

variable "db_password" {
  type      = string
  sensitive = true
}


variable "snowflake_iam_user_arn" {
  type    = string
  default = null
}

variable "snowflake_external_id" {
  type    = string
  default = null
}
