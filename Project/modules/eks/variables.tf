variable "cluster_name" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}
variable "ebs_csi_addon_version" {
  description = "EBS CSI add-on version verified for the existing EKS 1.37 cluster."
  type        = string
  default     = "v1.69.0-eksbuild.1"
}
