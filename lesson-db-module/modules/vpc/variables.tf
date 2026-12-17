variable "name" {
  description = "Project name used in network resource tags."
  type        = string
}

variable "cidr_block" {
  description = "IPv4 VPC CIDR, /16 through /20; public and private subnets use eight additional prefix bits."
  type        = string
  default     = "10.20.0.0/16"
}

variable "availability_zones" {
  description = "Exactly two different availability zones in the provider's region."
  type        = list(string)
}
