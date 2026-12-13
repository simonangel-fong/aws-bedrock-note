# 04_outputs.tf

# ###############################
# Output
# ###############################
output "project_bucket_name" {
  description = "Project-level S3 bucket name"
  value       = aws_s3_bucket.project.id
}

output "project_bucket_arn" {
  description = "Project-level S3 bucket ARN"
  value       = aws_s3_bucket.project.arn
}
