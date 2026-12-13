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
