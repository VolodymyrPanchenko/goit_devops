locals {
  port = var.engine == "postgres" ? 5432 : 3306
  family_prefix = var.use_aurora ? (
    var.engine == "postgres" ? "aurora-postgresql" : "aurora-mysql"
  ) : var.engine

  postgres_parameters = {
    max_connections = { value = "100", apply_method = "pending-reboot" }
    log_statement   = { value = "ddl", apply_method = "pending-reboot" }
    work_mem        = { value = "4096", apply_method = "pending-reboot" }
  }
  mysql_parameters = {
    max_connections = { value = "100", apply_method = "pending-reboot" }
    slow_query_log  = { value = "1", apply_method = "pending-reboot" }
  }
  parameters = merge(
    var.engine == "postgres" ? local.postgres_parameters : local.mysql_parameters,
    var.db_parameters
  )
}

resource "aws_db_subnet_group" "this" {
  name_prefix = "${var.name}-"
  description = "Private subnets for ${var.name}"
  subnet_ids  = var.subnet_ids

  tags = { Name = "${var.name}-db-subnets" }
}

resource "aws_security_group" "this" {
  name_prefix = "${var.name}-db-"
  description = "Database access from explicitly allowed client security groups"
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name}-db" }
}

# No CIDR-based internet access; no ingress rules when the set is empty.
resource "aws_vpc_security_group_ingress_rule" "clients" {
  for_each = var.allowed_security_group_ids

  security_group_id            = aws_security_group.this.id
  referenced_security_group_id = each.value
  ip_protocol                  = "tcp"
  from_port                    = local.port
  to_port                      = local.port
  description                  = "Database access from an allowed client security group"
}

# Response traffic is stateful; no general outbound rule is needed here.
resource "aws_db_parameter_group" "this" {
  name_prefix = "${var.name}-instance-"
  description = "Instance parameters for ${var.name}"
  family      = var.parameter_group_family

  dynamic "parameter" {
    for_each = local.parameters
    content {
      name         = parameter.key
      value        = parameter.value.value
      apply_method = parameter.value.apply_method
    }
  }

  lifecycle {
    create_before_destroy = true

    precondition {
      condition     = can(regex("^${local.family_prefix}[0-9]+(\\.[0-9]+)*$", var.parameter_group_family))
      error_message = "parameter_group_family must match engine and use_aurora (for example postgres16 or aurora-postgresql16)."
    }
  }

  tags = { Name = "${var.name}-instance-parameters" }
}

resource "aws_rds_cluster_parameter_group" "this" {
  count = var.use_aurora ? 1 : 0

  name_prefix = "${var.name}-cluster-"
  description = "Cluster parameters for ${var.name}"
  family      = var.parameter_group_family

  dynamic "parameter" {
    for_each = var.cluster_parameters
    content {
      name         = parameter.key
      value        = parameter.value.value
      apply_method = parameter.value.apply_method
    }
  }

  lifecycle {
    create_before_destroy = true
  }

  tags = { Name = "${var.name}-cluster-parameters" }
}
