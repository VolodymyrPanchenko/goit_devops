output "db_subnet_group_name" {
  description = "Subnet group name for a DB instance or Aurora cluster."
  value       = aws_db_subnet_group.this.name
}

output "security_group_id" {
  description = "Security group ID for the database."
  value       = aws_security_group.this.id
}

output "db_parameter_group_name" {
  description = "Parameter group name for database instances."
  value       = aws_db_parameter_group.this.name
}

output "cluster_parameter_group_name" {
  description = "Aurora cluster parameter group name, or null for RDS."
  value       = one(aws_rds_cluster_parameter_group.this[*].name)
}

output "port" {
  description = "Database port for the selected engine."
  value       = local.port
}

output "db_identifier" {
  description = "RDS instance identifier or Aurora cluster identifier."
  value       = var.use_aurora ? aws_rds_cluster.this[0].cluster_identifier : aws_db_instance.this[0].identifier
}

output "address" {
  description = "Database DNS name without port; Aurora uses the cluster writer endpoint."
  value       = var.use_aurora ? aws_rds_cluster.this[0].endpoint : aws_db_instance.this[0].address
}

output "endpoint" {
  description = "Database DNS name with port; Aurora uses the cluster writer endpoint."
  value       = var.use_aurora ? "${aws_rds_cluster.this[0].endpoint}:${local.port}" : aws_db_instance.this[0].endpoint
}

output "db_name" {
  description = "Initial database name for the selected mode."
  value       = var.use_aurora ? aws_rds_cluster.this[0].database_name : aws_db_instance.this[0].db_name
}

output "master_user_secret_arn" {
  description = "ARN of the RDS-managed password secret. Does not expose the password."
  value = var.use_aurora ? (
    try(aws_rds_cluster.this[0].master_user_secret[0].secret_arn, null)
  ) : try(aws_db_instance.this[0].master_user_secret[0].secret_arn, null)
}

output "writer_identifier" {
  description = "Aurora writer instance identifier; null for ordinary RDS."
  value       = one(aws_rds_cluster_instance.writer[*].identifier)
}
