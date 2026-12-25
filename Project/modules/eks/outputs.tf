output "cluster_name" {
  value = aws_eks_cluster.main.name
}

output "cluster_security_group_id" {
  description = "Default cluster security group also attached to managed node group network interfaces."
  value       = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id
}

output "cluster_endpoint" {
  value = aws_eks_cluster.main.endpoint
}

output "cluster_certificate_authority_data" {
  description = "Base64-encoded CA certificate used to verify the EKS API server."
  value       = aws_eks_cluster.main.certificate_authority[0].data
}

output "oidc_issuer_url" {
  description = "EKS OIDC issuer URL for configuring IAM roles for service accounts."
  value       = aws_eks_cluster.main.identity[0].oidc[0].issuer
}

output "oidc_provider_arn" {
  value = aws_iam_openid_connect_provider.eks.arn
}
