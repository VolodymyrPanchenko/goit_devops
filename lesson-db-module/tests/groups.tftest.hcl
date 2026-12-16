mock_provider "aws" {}

variables {
  name       = "test-db"
  vpc_id     = "vpc-0123456789abcdef0"
  subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
}

run "postgres_groups_closed_by_default" {
  command = plan

  module {
    source = "./modules/rds"
  }

  assert {
    condition = (
      length(aws_vpc_security_group_ingress_rule.clients) == 0 &&
      length(aws_rds_cluster_parameter_group.this) == 0 &&
      aws_db_parameter_group.this.family == "postgres16" &&
      output.port == 5432 &&
      output.cluster_parameter_group_name == null &&
      length(aws_db_subnet_group.this.subnet_ids) == 2
    )
    error_message = "Regular PostgreSQL should have no cluster group and no inbound access by default."
  }

  assert {
    condition = alltrue([
      for name in ["max_connections", "log_statement", "work_mem"] :
      contains([for p in aws_db_parameter_group.this.parameter : p.name], name)
    ])
    error_message = "PostgreSQL parameter group must contain the required basic parameters."
  }
}

run "aurora_groups_and_client_rule" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    use_aurora                 = true
    engine_version             = "16.13"
    instance_class             = "db.t4g.medium"
    parameter_group_family     = "aurora-postgresql16"
    allowed_security_group_ids = ["sg-0123456789abcdef0"]
    db_parameters = {
      max_connections = { value = "150" }
    }
  }

  assert {
    condition = (
      length(aws_rds_cluster_parameter_group.this) == 1 &&
      aws_rds_cluster_parameter_group.this[0].family == "aurora-postgresql16" &&
      aws_db_parameter_group.this.family == "aurora-postgresql16" &&
      aws_vpc_security_group_ingress_rule.clients["sg-0123456789abcdef0"].from_port == 5432 &&
      aws_vpc_security_group_ingress_rule.clients["sg-0123456789abcdef0"].to_port == 5432 &&
      aws_vpc_security_group_ingress_rule.clients["sg-0123456789abcdef0"].referenced_security_group_id == "sg-0123456789abcdef0"
    )
    error_message = "Aurora requires both parameter groups and must allow only the requested client on the database port."
  }

  assert {
    condition     = one([for p in aws_db_parameter_group.this.parameter : p.value if p.name == "max_connections"]) == "150"
    error_message = "Explicit parameter overrides must take precedence over defaults."
  }
}

run "mysql_parameters" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    engine                 = "mysql"
    engine_version         = "8.0"
    parameter_group_family = "mysql8.0"
  }

  assert {
    condition = (
      output.port == 3306 &&
      !contains([for p in aws_db_parameter_group.this.parameter : p.name], "work_mem") &&
      contains([for p in aws_db_parameter_group.this.parameter : p.name], "slow_query_log")
    )
    error_message = "MySQL must use its own port and engine-specific parameters."
  }
}

run "reject_incompatible_family" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    use_aurora             = true
    engine_version         = "16.13"
    instance_class         = "db.t4g.medium"
    parameter_group_family = "postgres16"
  }

  expect_failures = [aws_db_parameter_group.this]
}

run "reject_single_subnet" {
  command = plan

  module {
    source = "./modules/rds"
  }

  variables {
    subnet_ids = ["subnet-0123456789abcdef0"]
  }

  expect_failures = [var.subnet_ids]
}
