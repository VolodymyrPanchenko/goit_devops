mock_provider "aws" {}

run "private_network" {
  command = plan

  module {
    source = "./modules/vpc"
  }

  variables {
    name               = "test-db"
    availability_zones = ["us-west-2a", "us-west-2b"]
  }

  assert {
    condition = (
      length(aws_subnet.private) == 2 &&
      aws_subnet.private["us-west-2a"].cidr_block == "10.20.0.0/24" &&
      aws_subnet.private["us-west-2b"].cidr_block == "10.20.1.0/24" &&
      alltrue([for s in aws_subnet.private : !s.map_public_ip_on_launch]) &&
      length(aws_route_table_association.private) == 2
    )
    error_message = "Expected two distinct private subnets, both associated with the private route table."
  }
}

run "reject_duplicate_zones" {
  command = plan

  module {
    source = "./modules/vpc"
  }

  variables {
    name               = "test-db"
    availability_zones = ["us-west-2a", "us-west-2a"]
  }

  expect_failures = [var.availability_zones]
}
