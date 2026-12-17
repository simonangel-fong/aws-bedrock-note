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

output "eval_role_arn" {
  description = "IAM service role ARN for Bedrock evaluation jobs"
  value       = aws_iam_role.eval.arn
}

output "kb_role_arn" {
  description = "IAM service role ARN for Bedrock Knowledge Bases"
  value       = aws_iam_role.mngd_kb.arn
}

output "s3_vectors_kb_role_arn" {
  description = "IAM service role ARN for Bedrock self-managed Knowledge Bases with S3 Vectors"
  value       = aws_iam_role.s3_vectors_kb.arn
}

output "vector_bucket_name" {
  description = "S3 vector bucket name used by the lab (created with the AWS CLI)"
  value       = local.vector_bucket_name
}

output "vector_index_name" {
  description = "S3 vector index name used by the lab (created with the AWS CLI)"
  value       = local.vector_index_name
}

output "aoss_kb_role_arn" {
  description = "IAM service role ARN for Bedrock self-managed Knowledge Bases with OpenSearch Serverless"
  value       = aws_iam_role.aoss_kb.arn
}

output "aoss_collection_name" {
  description = "OpenSearch Serverless collection name used by the lab (created with the AWS CLI)"
  value       = local.aoss_collection_name
}

output "aoss_index_name" {
  description = "OpenSearch Serverless vector index name used by the lab (created with the AWS CLI)"
  value       = local.aoss_index_name
}

output "bedrock_invocation_log_group" {
  description = "CloudWatch log group for Bedrock model invocation logs"
  value       = aws_cloudwatch_log_group.bedrock_invocation.name
}
