variable "name" {
  description = "Назва Helm-релізу Argo CD."
  type        = string
  default     = "argo-cd"
}

variable "namespace" {
  description = "Простір імен Argo CD."
  type        = string
  default     = "argocd"
}

variable "chart_version" {
  description = "Версія чарта з навчального матеріалу GoIT."
  type        = string
  default     = "5.46.4"
}

variable "db_host" {
  description = "Private RDS or Aurora endpoint."
  type        = string
}

variable "db_port" {
  type = number
}

variable "db_name" {
  type = string
}

variable "db_username" {
  type = string
}

variable "ecr_repository_url" {
  type = string
}
