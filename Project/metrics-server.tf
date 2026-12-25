resource "helm_release" "metrics_server" {
  count = var.enable_ci_cd ? 1 : 0

  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  version    = "3.13.0"
  namespace  = "kube-system"

  wait    = true
  timeout = 600

  depends_on = [module.eks]
}