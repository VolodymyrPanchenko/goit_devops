mock_provider "aws" {}

variables {
  name       = "test-db"
  vpc_id     = "vpc-0123456789abcdef0"
  subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
}

run "private_encrypted_postgres" {
  command = plan

  module {
    source = "./modules/rds"
  }

  assert {
    condition = (
      length(aws_db_instance.this) == 1 &&
      aws_db_instance.this[0].engine == "postgres" &&
      aws_db_instance.this[0].engine_version == "16" &&
      aws_db_instance.this[0].instance_class == "db.t3.micro" &&
      aws_db_instance.this[0].allocated_storage == 20 &&
      aws_db_instance.this[0].storage_type == "gp3" &&
      aws_db_instance.this[0].storage_encrypted &&
      !aws_db_instance.this[0].publicly_accessible &&
      !aws_db_instance.this[0].multi_az &&
      aws_db_instance.this[0].port == 5432
    )
    error_message = "Default RDS must be one private, encrypted PostgreSQL instance with the requested disk and port."
  }

  assert {
    condition = (
      aws_db_instance.this[0].manage_master_user_password &&
      aws_db_instance.this[0].password == null &&
      aws_db_instance.this[0].username == "dbadmin" &&
      output.db_name == "appdb" &&
      output.db_identifier == "test-db" &&
      aws_db_instance.this[0].backup_retention_period == 1 &&
      aws_db_instance.this[0].skip_final_snapshot
    )
    error_message = "RDS must manage the master password without a plaintext password in Terraform and expose the correct database identifiers."
  }
}

run "custom_rds_settings" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    engine_version            = "16.6"
    instance_class            = "db.t3.small"
    allocated_storage         = 30
    multi_az                  = true
    backup_retention_period   = 7
    deletion_protection       = true
    skip_final_snapshot       = false
    final_snapshot_identifier = "test-db-final-unique"
  }

  assert {
    condition = (
      aws_db_instance.this[0].engine_version == "16.6" &&
      aws_db_instance.this[0].instance_class == "db.t3.small" &&
      aws_db_instance.this[0].allocated_storage == 30 &&
      aws_db_instance.this[0].multi_az &&
      aws_db_instance.this[0].backup_retention_period == 7 &&
      aws_db_instance.this[0].deletion_protection &&
      !aws_db_instance.this[0].skip_final_snapshot &&
      aws_db_instance.this[0].final_snapshot_identifier == "test-db-final-unique"
    )
    error_message = "Explicit instance, backup, availability and snapshot settings must reach the database resource."
  }
}

run "aurora_disables_regular_rds" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    use_aurora             = true
    engine_version         = "16.13"
    instance_class         = "db.t4g.medium"
    parameter_group_family = "aurora-postgresql16"
  }

  assert {
    condition = (
      length(aws_db_instance.this) == 0 &&
      output.db_identifier == "test-db-aurora" &&
      output.writer_identifier == "test-db-aurora-writer"
    )
    error_message = "Aurora mode must disable regular RDS and expose Aurora identifiers."
  }
}

run "reject_version_family_mismatch" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    engine_version = "17"
  }

  expect_failures = [aws_db_instance.this]
}

run "require_final_snapshot_name" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    skip_final_snapshot = false
  }

  expect_failures = [aws_db_instance.this]
}

run "reject_undersized_disk" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    allocated_storage = 10
  }

  expect_failures = [var.allocated_storage]
}
