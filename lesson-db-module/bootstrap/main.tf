terraform {
  required_version = ">= 1.5.0, < 2.0.0"

  backend "local" {}

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_caller_identity" "current" {}

module "s3_backend" {
  source = "../modules/s3-backend"

  bucket_name = var.bucket_name != null ? var.bucket_name : "lesson-db-module-state-${data.aws_caller_identity.current.account_id}"
  table_name  = var.table_name
}

variable "aws_region" {
  description = "Region for the state bucket and lock table."
  type        = string
  default     = "us-west-2"
}

variable "bucket_name" {
  description = "Unique new state bucket name; null uses a project-specific name with the AWS account ID."
  type        = string
  default     = null
}

variable "table_name" {
  description = "New DynamoDB table for Terraform state locking."
  type        = string
  default     = "lesson-db-module-locks"
}

output "bucket_name" {
  value = module.s3_backend.bucket_name
}

output "dynamodb_table_name" {
  value = module.s3_backend.dynamodb_table_name
}
