output "namespace" {
  value = helm_release.jenkins.namespace
}

output "url" {
  description = "Local URL after running the port-forward command."
  value       = "http://localhost:8080"
}

output "port_forward_command" {
  value = "kubectl --context arn:aws:eks:${var.aws_region}:${split(":", var.oidc_provider_arn)[4]}:cluster/${var.cluster_name} -n ${var.namespace} port-forward svc/${helm_release.jenkins.name} 8080:8080"
}

output "admin_password_command" {
  description = "PowerShell command to decode the chart-generated password after deployment."
  value       = "[System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String((kubectl --context arn:aws:eks:${var.aws_region}:${split(":", var.oidc_provider_arn)[4]}:cluster/${var.cluster_name} -n ${var.namespace} get secret ${helm_release.jenkins.name} -o jsonpath='{.data.jenkins-admin-password}')))"
}

output "agent_role_arn" {
  value = aws_iam_role.agent.arn
}
