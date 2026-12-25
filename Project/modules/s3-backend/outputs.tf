output "s3_bucket_url" {
  description = "S3 URI of the Terraform state bucket."
  value       = "s3://${aws_s3_bucket.terraform_state.id}"
}

output "bucket_name" {
  description = "State bucket name for backend configuration."
  value       = aws_s3_bucket.terraform_state.id
}

output "dynamodb_table_name" {
  description = "Name of the DynamoDB table used for Terraform state locking."
  value       = aws_dynamodb_table.terraform_locks.name
}
