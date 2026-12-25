resource "helm_release" "monitoring" {
  count = var.enable_ci_cd ? 1 : 0

  name             = "monitoring"
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "kube-prometheus-stack"
  version          = "96.9.5"
  namespace        = "monitoring"
  create_namespace = true

  wait    = true
  timeout = 900

  values = [
    file("${path.module}/monitoring-values.yaml")
  ]

  depends_on = [module.eks]
}