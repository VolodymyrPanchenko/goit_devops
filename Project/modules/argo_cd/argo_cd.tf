locals {
  gitops_values = {
    applications = [{
      name    = "django-app"
      project = "default"
      source = {
        repoURL        = "https://github.com/VolodymyrPanchenko/goit_devops.git"
        path           = "lesson-db-module/charts/django-app"
        targetRevision = "lesson-db-module"
        helm = {
          releaseName = "django-app"
          parameters = [
            { name = "image.repository", value = var.ecr_repository_url },
            { name = "config.POSTGRES_HOST", value = var.db_host },
            { name = "config.POSTGRES_PORT", value = tostring(var.db_port), forceString = true },
            { name = "config.POSTGRES_DB", value = var.db_name },
            { name = "config.POSTGRES_USER", value = var.db_username },
            { name = "postgresSecret.name", value = "django-db" },
            { name = "postgresSecret.passwordKey", value = "password" },
          ]
        }
      }
      destination = { server = "https://kubernetes.default.svc", namespace = "default" }
      syncPolicy = {
        automated   = { prune = true, selfHeal = true }
        syncOptions = ["CreateNamespace=true"]
      }
    }]
    repositories = [{
      name = "django-app"
      url  = "https://github.com/VolodymyrPanchenko/goit_devops.git"
    }]
    repoConfig = { insecure = "false", enableLfs = "false" }
  }
}

resource "helm_release" "argo_cd" {
  name             = var.name
  namespace        = var.namespace
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.chart_version
  create_namespace = true
  wait             = true
  timeout          = 600

  values = [file("${path.module}/values.yaml")]
}

resource "helm_release" "argo_apps" {
  name             = "${var.name}-apps"
  namespace        = var.namespace
  chart            = "${path.module}/charts"
  create_namespace = false
  wait             = true
  timeout          = 300

  values = [yamlencode(local.gitops_values)]

  depends_on = [helm_release.argo_cd]
}
