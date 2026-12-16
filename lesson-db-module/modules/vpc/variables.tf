variable "name" {
  description = "Project name used in network resource tags."
  type        = string
}

variable "cidr_block" {
  description = "IPv4 VPC CIDR, /16 through /20; private subnets use eight additional prefix bits."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrnetmask(var.cidr_block)) && can(regex("/(16|17|18|19|20)$", var.cidr_block))
    error_message = "Use an IPv4 network CIDR with prefix /16 through /20."
  }
}

variable "availability_zones" {
  description = "Exactly two different availability zones in the provider's region."
  type        = list(string)

  validation {
    condition     = length(var.availability_zones) == 2 && length(distinct(var.availability_zones)) == 2
    error_message = "Provide exactly two distinct availability zones."
  }
}
