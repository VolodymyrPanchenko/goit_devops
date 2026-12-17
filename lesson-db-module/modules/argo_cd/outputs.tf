output "argo_cd_server_service" {
  description = "Внутрішня DNS-адреса сервісу Argo CD."
  value       = "${helm_release.argo_cd.name}-argocd-server.${var.namespace}.svc.cluster.local"
}

output "load_balancer_hostname_command" {
  description = "Команда отримання зовнішнього імені LoadBalancer після розгортання."
  value       = "kubectl -n ${var.namespace} get svc ${helm_release.argo_cd.name}-argocd-server -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'"
}

output "admin_password_command" {
  description = "PowerShell-команда декодування початкового пароля з Secret після розгортання."
  value       = "[System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String((kubectl -n ${var.namespace} get secret argocd-initial-admin-secret -o jsonpath='{.data.password}')))"
}
