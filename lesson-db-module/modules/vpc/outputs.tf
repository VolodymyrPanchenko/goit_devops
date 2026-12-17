output "vpc_id" {
  description = "ID of the dedicated VPC."
  value       = aws_vpc.this.id
}

output "private_subnet_ids" {
  description = "Two private subnet IDs in availability_zones order."
  value       = [for zone in var.availability_zones : aws_subnet.private[zone].id]
}

output "private_subnet_cidrs" {
  description = "Private subnet CIDRs in availability_zones order."
  value       = [for zone in var.availability_zones : aws_subnet.private[zone].cidr_block]
}

output "public_subnet_ids" {
  description = "Public subnet IDs in availability_zones order."
  value       = [for zone in var.availability_zones : aws_subnet.public[zone].id]
}
