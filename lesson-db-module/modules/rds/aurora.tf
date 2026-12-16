locals {
  aurora_engine = var.engine == "postgres" ? "aurora-postgresql" : "aurora-mysql"
}

resource "aws_rds_cluster" "this" {
  count = var.use_aurora ? 1 : 0

  cluster_identifier = "${var.name}-aurora"
  engine             = local.aurora_engine
  engine_mode        = "provisioned"
  engine_version     = var.engine_version
  storage_encrypted  = true

  database_name               = var.db_name
  master_username             = var.username
  manage_master_user_password = true

  db_subnet_group_name            = aws_db_subnet_group.this.name
  vpc_security_group_ids          = [aws_security_group.this.id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.this[0].name
  port                            = local.port

  backup_retention_period = var.backup_retention_period
  copy_tags_to_snapshot   = true
  deletion_protection     = var.deletion_protection
  skip_final_snapshot     = var.skip_final_snapshot
  final_snapshot_identifier = (
    var.skip_final_snapshot ? null : var.final_snapshot_identifier
  )
  apply_immediately = false

  lifecycle {
    precondition {
      condition = (
        !can(regex("^${local.aurora_engine}[0-9]+(\\.[0-9]+)*$", var.parameter_group_family)) ||
        var.engine_version == trimprefix(var.parameter_group_family, local.aurora_engine) ||
        startswith(var.engine_version, "${trimprefix(var.parameter_group_family, local.aurora_engine)}.")
      )
      error_message = "Aurora engine_version must match parameter_group_family (for example 16.13 with aurora-postgresql16)."
    }

    precondition {
      condition     = var.backup_retention_period >= 1
      error_message = "Aurora requires backup_retention_period from 1 to 35 days."
    }

    precondition {
      condition     = var.skip_final_snapshot || var.final_snapshot_identifier != null
      error_message = "Set final_snapshot_identifier when skip_final_snapshot is false."
    }
  }

  tags = { Name = "${var.name}-aurora" }
}

# With exactly one instance Aurora assigns it the writer role automatically.
resource "aws_rds_cluster_instance" "writer" {
  count = var.use_aurora ? 1 : 0

  identifier         = "${var.name}-aurora-writer"
  cluster_identifier = aws_rds_cluster.this[0].id
  instance_class     = var.instance_class
  engine             = aws_rds_cluster.this[0].engine
  engine_version     = aws_rds_cluster.this[0].engine_version

  db_subnet_group_name       = aws_db_subnet_group.this.name
  db_parameter_group_name    = aws_db_parameter_group.this.name
  publicly_accessible        = false
  auto_minor_version_upgrade = true
  apply_immediately          = false
  promotion_tier             = 0

  lifecycle {
    precondition {
      condition = !contains([
        "db.t3.micro", "db.t4g.micro", "db.serverless"
      ], var.instance_class)
      error_message = "Select a provisioned Aurora-supported class, such as db.t4g.medium; micro and db.serverless are not configured here."
    }
  }

  tags = { Name = "${var.name}-aurora-writer" }
}
