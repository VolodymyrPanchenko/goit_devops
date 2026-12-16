mock_provider "aws" {}

variables {
  name                   = "test-db"
  vpc_id                 = "vpc-0123456789abcdef0"
  subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  use_aurora             = true
  engine_version         = "16.13"
  parameter_group_family = "aurora-postgresql16"
  instance_class         = "db.t4g.medium"
}

run "private_postgres_cluster_and_writer" {
  command = plan

  module {
    source = "./modules/rds"
  }

  assert {
    condition = (
      length(aws_db_instance.this) == 0 &&
      length(aws_rds_cluster.this) == 1 &&
      length(aws_rds_cluster_instance.writer) == 1 &&
      aws_rds_cluster.this[0].engine == "aurora-postgresql" &&
      aws_rds_cluster.this[0].engine_version == "16.13" &&
      aws_rds_cluster.this[0].engine_mode == "provisioned" &&
      aws_rds_cluster.this[0].storage_encrypted &&
      aws_rds_cluster.this[0].manage_master_user_password &&
      aws_rds_cluster.this[0].master_password == null &&
      aws_rds_cluster_instance.writer[0].engine == "aurora-postgresql" &&
      aws_rds_cluster_instance.writer[0].instance_class == "db.t4g.medium" &&
      !aws_rds_cluster_instance.writer[0].publicly_accessible &&
      aws_rds_cluster.this[0].port == 5432 &&
      output.db_name == "appdb"
    )
    error_message = "Aurora must create one encrypted cluster and one private writer with RDS-managed credentials, and no regular RDS."
  }
}

run "mysql_aurora_version_format" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    engine                 = "mysql"
    engine_version         = "8.0.mysql_aurora.3.10.2"
    parameter_group_family = "aurora-mysql8.0"
  }

  assert {
    condition = (
      aws_rds_cluster.this[0].engine == "aurora-mysql" &&
      aws_rds_cluster.this[0].port == 3306 &&
      aws_rds_cluster_instance.writer[0].engine == "aurora-mysql" &&
      aws_rds_cluster_parameter_group.this[0].family == "aurora-mysql8.0"
    )
    error_message = "Aurora MySQL must accept AWS version strings and use MySQL engine, family and port."
  }
}

run "reject_disabled_aurora_backups" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    backup_retention_period = 0
  }

  expect_failures = [aws_rds_cluster.this]
}

run "reject_aurora_version_mismatch" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    engine_version = "17.5"
  }

  expect_failures = [aws_rds_cluster.this]
}

run "require_aurora_final_snapshot_name" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    skip_final_snapshot = false
  }

  expect_failures = [aws_rds_cluster.this]
}

run "reject_rds_micro_class_for_aurora" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    instance_class = "db.t3.micro"
  }

  expect_failures = [aws_rds_cluster_instance.writer]
}
