# 09_iam_kb_s3_vectors.tf

# ###############################
# IAM role: Bedrock self-managed Knowledge Bases with S3 Vectors
# ###############################
# The vector bucket and index are created with the AWS CLI in the lab (kb/kb_s3_vector.md).
# Terraform only fixes the names, so the role can be scoped to them.
locals {
  vector_bucket_name = "${local.name_prefix}-vectors-${var.aws_region}"
  vector_index_name  = "kb-runbooks"
}

# identity-based policy: embedding model + S3 data source (read) + S3 vector index (read/write)
data "aws_iam_policy_document" "bedrock_s3_vectors_kb_policy" {
  statement {
    sid       = "InvokeEmbeddingModel"
    effect    = "Allow"
    actions   = ["bedrock:InvokeModel"]
    resources = ["arn:aws:bedrock:${var.aws_region}::foundation-model/amazon.titan-embed-text-v2:0"]
  }

  statement {
    sid       = "S3ListBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.project.arn]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }

  statement {
    sid       = "S3GetObject"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.project.arn}/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }

  statement {
    sid    = "S3VectorsReadWrite"
    effect = "Allow"
    actions = [
      "s3vectors:PutVectors",
      "s3vectors:GetVectors",
      "s3vectors:DeleteVectors",
      "s3vectors:QueryVectors",
      "s3vectors:GetIndex",
    ]
    resources = [
      "arn:aws:s3vectors:${var.aws_region}:${data.aws_caller_identity.current.account_id}:bucket/${local.vector_bucket_name}/index/${local.vector_index_name}",
    ]
  }
}

# reuse the trust policy
resource "aws_iam_role" "s3_vectors_kb" {
  name               = "${local.name_prefix}-bedrock-kb-s3-vectors"
  assume_role_policy = data.aws_iam_policy_document.bedrock_kb_trust_policy.json
  tags               = local.common_tags
}

resource "aws_iam_role_policy" "s3_vectors_kb" {
  name   = "kb-s3-vectors-access"
  role   = aws_iam_role.s3_vectors_kb.id
  policy = data.aws_iam_policy_document.bedrock_s3_vectors_kb_policy.json
}
