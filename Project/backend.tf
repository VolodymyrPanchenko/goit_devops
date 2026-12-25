terraform {
  backend "s3" {
    key     = "lesson-db-module/terraform.tfstate"
    region  = "us-west-2"
    encrypt = true
    # bucket and dynamodb_table are supplied with -backend-config=backend.s3.hcl.
  }
}
