module "vpc" {
  source = "./modules/vpc"

  name               = var.project_name
  cidr_block         = var.vpc_cidr
  availability_zones = var.availability_zones
}

module "rds" {
  source = "./modules/rds"

  name                       = var.project_name
  vpc_id                     = module.vpc.vpc_id
  subnet_ids                 = module.vpc.private_subnet_ids
  use_aurora                 = var.use_aurora
  engine                     = var.engine
  parameter_group_family     = var.parameter_group_family
  allowed_security_group_ids = var.allowed_security_group_ids
  db_parameters              = var.db_parameters
  cluster_parameters         = var.cluster_parameters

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
