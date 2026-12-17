locals {
  agent_service_account_name = "jenkins-agent"
  storage_class_name         = "jenkins-gp3"
}

resource "kubernetes_namespace_v1" "jenkins" {
  metadata {
    name = var.namespace
  }
}

resource "kubernetes_storage_class_v1" "jenkins" {
  metadata {
    name = local.storage_class_name
  }

  storage_provisioner    = "ebs.csi.aws.com"
  reclaim_policy         = "Delete"
  volume_binding_mode    = "WaitForFirstConsumer"
  allow_volume_expansion = true

  parameters = {
    type      = "gp3"
    encrypted = "true"
  }
}

resource "aws_iam_role" "agent" {
  name = "${var.cluster_name}-jenkins-agent-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = var.oidc_provider_arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${trimprefix(var.oidc_issuer_url, "https://")}:aud" = "sts.amazonaws.com"
          "${trimprefix(var.oidc_issuer_url, "https://")}:sub" = "system:serviceaccount:${var.namespace}:${local.agent_service_account_name}"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "agent_ecr" {
  name = "ecr-push"
  role = aws_iam_role.agent.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
        ]
        Resource = var.ecr_repository_arn
      },
    ]
  })
}

resource "kubernetes_config_map_v1" "kaniko" {
  metadata {
    name      = "jenkins-kaniko-docker"
    namespace = kubernetes_namespace_v1.jenkins.metadata[0].name
  }

  data = {
    "config.json" = jsonencode({ credsStore = "ecr-login" })
  }
}

resource "helm_release" "jenkins" {
  name       = "jenkins"
  repository = "https://charts.jenkins.io"
  chart      = "jenkins"
  version    = var.chart_version
  namespace  = kubernetes_namespace_v1.jenkins.metadata[0].name
  wait       = true
  timeout    = 900

  values = [templatefile("${path.module}/values.yaml", {
    namespace                  = var.namespace
    aws_region                 = var.aws_region
    agent_role_arn             = aws_iam_role.agent.arn
    agent_service_account_name = local.agent_service_account_name
    storage_class_name         = kubernetes_storage_class_v1.jenkins.metadata[0].name
    ecr_repository_url         = var.ecr_repository_url
  })]

  depends_on = [
    aws_iam_role_policy.agent_ecr,
    kubernetes_config_map_v1.kaniko,
  ]
}
