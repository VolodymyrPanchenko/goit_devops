terraform {
  backend "s3" {
    bucket         = "goit-lesson-5-tfstate-vp"
    key            = "lesson-5/terraform.tfstate"
    region         = "us-west-2"
    dynamodb_table = "terraform-locks"
    encrypt        = true
  }
}