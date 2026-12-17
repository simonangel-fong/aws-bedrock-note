# 10_iam_kb_opensearch_serverless.tf

locals {
  aoss_collection_name = "kb-runbooks" # 3-32 chars, lowercase
  aoss_index_name      = "kb-runbooks-index"
}

# ###############################
# IAM role: Bedrock self-managed Knowledge Bases with OpenSearch Serverless
# ###############################
# identity-based policy: embedding model + S3 data source (read) + OpenSearch Serverless data-plane access
data "aws_iam_policy_document" "bedrock_aoss_kb_policy" {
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

  # the collection ID is only known after the CLI creates the collection, so scope to this account/region.
  # Index-level access is still limited by the collection's data access policy.
  statement {
    sid       = "OpenSearchServerlessApiAccess"
    effect    = "Allow"
    actions   = ["aoss:APIAccessAll"]
    resources = ["arn:aws:aoss:${var.aws_region}:${data.aws_caller_identity.current.account_id}:collection/*"]
  }
}

# reuse the trust policy
resource "aws_iam_role" "aoss_kb" {
  name               = "${local.name_prefix}-bedrock-kb-aoss"
  assume_role_policy = data.aws_iam_policy_document.bedrock_kb_trust_policy.json
  tags               = local.common_tags
}

resource "aws_iam_role_policy" "aoss_kb" {
  name   = "kb-aoss-access"
  role   = aws_iam_role.aoss_kb.id
  policy = data.aws_iam_policy_document.bedrock_aoss_kb_policy.json
}
