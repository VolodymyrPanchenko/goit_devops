resource "aws_db_instance" "this" {
  count = var.use_aurora ? 0 : 1

  identifier     = var.name
  engine         = var.engine
  engine_version = var.engine_version
  instance_class = var.instance_class

  allocated_storage = var.allocated_storage
  storage_type      = "gp3"
  storage_encrypted = true

  db_name                     = var.db_name
  username                    = var.username
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.this.id]
  parameter_group_name   = aws_db_parameter_group.this.name
  port                   = local.port
  publicly_accessible    = false
  multi_az               = var.multi_az

  backup_retention_period = var.backup_retention_period
  copy_tags_to_snapshot   = true
  deletion_protection     = var.deletion_protection
  skip_final_snapshot     = var.skip_final_snapshot
  final_snapshot_identifier = (
    var.skip_final_snapshot ? null : var.final_snapshot_identifier
  )

  auto_minor_version_upgrade = true
  apply_immediately          = false

  lifecycle {
    precondition {
      condition = (
        var.engine_version == trimprefix(var.parameter_group_family, var.engine) ||
        startswith(var.engine_version, "${trimprefix(var.parameter_group_family, var.engine)}.")
      )
      error_message = "engine_version must match parameter_group_family (for example 16 with postgres16, or 8.0 with mysql8.0)."
    }

    precondition {
      condition     = var.skip_final_snapshot || var.final_snapshot_identifier != null
      error_message = "Set final_snapshot_identifier when skip_final_snapshot is false."
    }
  }

  tags = { Name = var.name }
}
