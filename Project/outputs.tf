output "vpc_id" {
  description = "ID of the dedicated VPC."
  value       = module.vpc.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnets for the database subnet group."
  value       = module.vpc.private_subnet_ids
}

output "public_subnet_ids" {
  description = "Public subnets with an internet gateway route."
  value       = module.vpc.public_subnet_ids
}

output "db_subnet_group_name" {
  description = "Subnet group for the database."
  value       = module.rds.db_subnet_group_name
}

output "db_security_group_id" {
  description = "Security group for the database."
  value       = module.rds.security_group_id
}

output "db_parameter_group_name" {
  description = "Instance parameter group for the selected engine."
  value       = module.rds.db_parameter_group_name
}

output "cluster_parameter_group_name" {
  description = "Aurora cluster parameter group, or null for regular RDS."
  value       = module.rds.cluster_parameter_group_name
}

output "db_identifier" {
  description = "RDS instance identifier or Aurora cluster identifier."
  value       = module.rds.db_identifier
}

output "db_address" {
  description = "Private database DNS name without port."
  value       = module.rds.address
}

output "db_endpoint" {
  description = "Private database DNS name with port."
  value       = module.rds.endpoint
}

output "db_port" {
  description = "Database port."
  value       = module.rds.port
}

output "db_name" {
  description = "Initial database name."
  value       = module.rds.db_name
}

output "master_user_secret_arn" {
  description = "ARN of the managed password secret; not the password itself."
  value       = module.rds.master_user_secret_arn
}

output "writer_identifier" {
  description = "Aurora writer instance identifier; null for ordinary RDS."
  value       = module.rds.writer_identifier
}

output "ecr_repository_url" {
  description = "Repository for images built by Jenkins."
  value       = module.ecr.repository_url
}

output "eks_cluster_name" {
  value = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "eks_security_group_id" {
  value = module.eks.cluster_security_group_id
}

output "jenkins_port_forward_command" {
  value = var.enable_ci_cd ? module.jenkins[0].port_forward_command : null
}

output "argo_cd_server_service" {
  value = var.enable_ci_cd ? module.argo_cd[0].argo_cd_server_service : null
}
