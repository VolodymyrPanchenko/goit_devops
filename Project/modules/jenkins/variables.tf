variable "cluster_name" {
  type = string
}

variable "oidc_provider_arn" {
  type = string
}

variable "oidc_issuer_url" {
  type = string
}

variable "ecr_repository_arn" {
  description = "Existing ECR repository to which the agent may push images."
  type        = string
}

variable "ecr_repository_url" {
  description = "ECR URL used by the configured Jenkins pipeline."
  type        = string
}

variable "aws_region" {
  type = string
}

variable "namespace" {
  type    = string
  default = "jenkins"
}

variable "chart_version" {
  type    = string
  default = "5.15.9"
}
