output "s3_bucket_url" {
  value = module.s3_backend.s3_bucket_url
}

output "dynamodb_table_name" {
  value = module.s3_backend.dynamodb_table_name
}

output "ecr_repository_url" {
  value = module.ecr.repository_url
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "public_subnet_ids" {
  value = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  value = module.vpc.private_subnet_ids
}


output "eks_cluster_name" {
  value = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "eks_cluster_certificate_authority_data" {
  description = "Base64-encoded CA certificate of the EKS cluster."
  value       = module.eks.cluster_certificate_authority_data
}

output "eks_oidc_issuer_url" {
  description = "EKS OIDC issuer URL for configuring IAM roles for service accounts."
  value       = module.eks.oidc_issuer_url
}

output "jenkins_url" {
  value = module.jenkins.url
}

output "jenkins_port_forward_command" {
  value = module.jenkins.port_forward_command
}

output "jenkins_admin_password_command" {
  value = module.jenkins.admin_password_command
}

output "argo_cd_server_service" {
  value = module.argo_cd.argo_cd_server_service
}

output "argo_cd_load_balancer_hostname_command" {
  value = module.argo_cd.load_balancer_hostname_command
}

output "argo_cd_admin_password_command" {
  value = module.argo_cd.admin_password_command
}
