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

module "rds" {
  source = "../../modules/rds"

  name                       = var.name
  vpc_id                     = var.vpc_id
  subnet_ids                 = var.subnet_ids
  use_aurora                 = var.use_aurora
  engine                     = var.engine
  engine_version             = var.engine_version
  parameter_group_family     = var.parameter_group_family
  instance_class             = var.instance_class
  allowed_security_group_ids = var.allowed_security_group_ids
}

variable "aws_region" {
  description = "AWS region of the existing VPC."
  type        = string
  default     = "us-west-2"
}

variable "name" {
  description = "Unique database name, different from the existing integrated database."
  type        = string
  default     = "lesson-db-standalone"
}

variable "vpc_id" {
  description = "Existing VPC ID. This example does not manage the VPC."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnet IDs from at least two different availability zones."
  type        = list(string)
}

variable "use_aurora" {
  description = "false for RDS; true for Aurora."
  type        = bool
  default     = false
}

variable "engine" {
  description = "Database engine: postgres or mysql."
  type        = string
  default     = "postgres"
}

variable "engine_version" {
  description = "Version of the selected engine."
  type        = string
  default     = "16"
}

variable "parameter_group_family" {
  description = "Family matching the selected database mode and version."
  type        = string
  default     = "postgres16"
}

variable "instance_class" {
  description = "RDS or Aurora instance class."
  type        = string
  default     = "db.t3.micro"
}

variable "allowed_security_group_ids" {
  description = "Map of client names to their security group IDs in this VPC."
  type        = map(string)
  default     = {}
}

output "db_identifier" {
  value = module.rds.db_identifier
}

output "db_endpoint" {
  value = module.rds.endpoint
}

output "master_user_secret_arn" {
  value = module.rds.master_user_secret_arn
}
