mock_provider "aws" {}

run "root_module_wiring" {
  command = plan

  assert {
    condition     = length(output.private_subnet_ids) == 2
    error_message = "The root project must expose two private subnets."
  }
}
