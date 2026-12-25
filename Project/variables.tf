variable "aws_region" {
  description = "AWS region used for this project."
  type        = string
  default     = "us-west-2"
}

variable "project_name" {
  description = "Project name used for resource tags."
  type        = string
  default     = "lesson-db-module"
}

variable "use_aurora" {
  description = "Create an Aurora cluster with one writer when true, or one ordinary RDS instance when false."
  type        = bool
  default     = false
}

variable "vpc_cidr" {
  description = "IPv4 CIDR for the dedicated database VPC."
  type        = string
  default     = "10.20.0.0/16"
}

variable "availability_zones" {
  description = "Two distinct availability zones in aws_region. Change these together with the region."
  type        = list(string)
  default     = ["us-west-2a", "us-west-2b"]
}

variable "engine" {
  description = "Database engine: postgres or mysql. Select a compatible parameter_group_family as well."
  type        = string
  default     = "postgres"
}

variable "parameter_group_family" {
  description = "Engine/version family: postgres16, aurora-postgresql16, mysql8.0 or aurora-mysql8.0, for example."
  type        = string
  default     = "postgres16"
}

variable "allowed_security_group_ids" {
  description = "Additional known client security group IDs in the same VPC. EKS access is added automatically."
  type        = set(string)
  default     = []
}

variable "db_parameters" {
  description = "Overrides for instance parameter defaults. Values are strings; static parameters require pending-reboot."
  type = map(object({
    value        = string
    apply_method = optional(string, "pending-reboot")
  }))
  default = {}
}

variable "cluster_parameters" {
  description = "Aurora cluster parameters. Used only with use_aurora=true; empty preserves engine defaults."
  type = map(object({
    value        = string
    apply_method = optional(string, "pending-reboot")
  }))
  default = {}
}

variable "engine_version" {
  description = "Engine version: RDS accepts a prefix; use a full available version for Aurora. Keep consistent with parameter_group_family."
  type        = string
  default     = "16"
}

variable "instance_class" {
  description = "Instance class for the selected mode; Aurora requires a supported class such as db.t4g.medium."
  type        = string
  default     = "db.t3.micro"
}

variable "allocated_storage" {
  description = "Initial regular RDS gp3 disk size in GiB."
  type        = number
  default     = 20
}

variable "db_name" {
  description = "Initial database name."
  type        = string
  default     = "appdb"
}

variable "username" {
  description = "Master username; RDS generates and manages its password."
  type        = string
  default     = "dbadmin"
}

variable "multi_az" {
  description = "Enable an RDS standby in a second availability zone."
  type        = bool
  default     = false
}

variable "backup_retention_period" {
  description = "Automated backup retention in days."
  type        = number
  default     = 1
}

variable "deletion_protection" {
  description = "Protect the database from deletion. Disabled by default for study resources."
  type        = bool
  default     = false
}

variable "skip_final_snapshot" {
  description = "Skip the final snapshot on deletion. True is intended only for disposable study data."
  type        = bool
  default     = true
}

variable "final_snapshot_identifier" {
  description = "Unique final snapshot name if skip_final_snapshot is false."
  type        = string
  default     = null
}

variable "eks_version" {
  description = "Kubernetes version for the new EKS cluster."
  type        = string
  default     = "1.37"
}

variable "enable_ci_cd" {
  description = "Install Jenkins and Argo CD after the EKS cluster is available. Keep false for the initial AWS infrastructure plan."
  type        = bool
  default     = false
}
