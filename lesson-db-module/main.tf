module "vpc" {
  source = "./modules/vpc"

  name               = var.project_name
  cidr_block         = var.vpc_cidr
  availability_zones = var.availability_zones
}

module "rds" {
  source = "./modules/rds"

  name                   = var.project_name
  vpc_id                 = module.vpc.vpc_id
  subnet_ids             = module.vpc.private_subnet_ids
  use_aurora             = var.use_aurora
  engine                 = var.engine
  parameter_group_family = var.parameter_group_family
  allowed_security_group_ids = merge(
    { for id in var.allowed_security_group_ids : id => id },
    { eks = module.eks.cluster_security_group_id }
  )
  db_parameters      = var.db_parameters
  cluster_parameters = var.cluster_parameters

  engine_version            = var.engine_version
  instance_class            = var.instance_class
  allocated_storage         = var.allocated_storage
  db_name                   = var.db_name
  username                  = var.username
  multi_az                  = var.multi_az
  backup_retention_period   = var.backup_retention_period
  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.final_snapshot_identifier
}

module "ecr" {
  source = "./modules/ecr"

  ecr_name     = "${var.project_name}-ecr"
  scan_on_push = true
}

module "eks" {
  source = "./modules/eks"

  cluster_name = "${var.project_name}-eks"
  subnet_ids   = module.vpc.private_subnet_ids
  eks_version  = var.eks_version

  depends_on = [module.vpc]
}

# Enable only after the AWS infrastructure and the EKS API are available.
module "jenkins" {
  count  = var.enable_ci_cd ? 1 : 0
  source = "./modules/jenkins"

  providers = {
    aws        = aws
    helm       = helm
    kubernetes = kubernetes
  }

  cluster_name       = module.eks.cluster_name
  oidc_provider_arn  = module.eks.oidc_provider_arn
  oidc_issuer_url    = module.eks.oidc_issuer_url
  ecr_repository_arn = module.ecr.repository_arn
  ecr_repository_url = module.ecr.repository_url
  aws_region         = var.aws_region

  depends_on = [module.eks]
}

module "argo_cd" {
  count  = var.enable_ci_cd ? 1 : 0
  source = "./modules/argo_cd"

  providers = {
    aws        = aws
    helm       = helm
    kubernetes = kubernetes
  }

  db_host            = module.rds.address
  db_port            = module.rds.port
  db_name            = var.db_name
  db_username        = var.username
  ecr_repository_url = module.ecr.repository_url

  depends_on = [module.eks]
}
