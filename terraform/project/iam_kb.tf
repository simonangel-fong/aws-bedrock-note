# 08_iam_kb.tf

# ###############################
# IAM role: Bedrock Managed Knowledge Bases
# ###############################
# trust policy: allow Bedrock knowledge bases in this account/region to assume the role
data "aws_iam_policy_document" "bedrock_kb_trust_policy" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["bedrock.amazonaws.com"]
    }

    # condition: caller account = this account
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }

    # condition: caller must be a knowledge base in this account/region
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:bedrock:${var.aws_region}:${data.aws_caller_identity.current.account_id}:knowledge-base/*"]
    }
  }
}

# identity-based policy: read-only access to the S3 data source
data "aws_iam_policy_document" "bedrock_mngd_kb_policy" {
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
}

# IAM role: managed kb
resource "aws_iam_role" "mngd_kb" {
  name               = "${local.name_prefix}-bedrock-kb"
  assume_role_policy = data.aws_iam_policy_document.bedrock_kb_trust_policy.json
  tags               = local.common_tags
}

resource "aws_iam_role_policy" "mngd_kb" {
  name   = "kb-access"
  role   = aws_iam_role.mngd_kb.id
  policy = data.aws_iam_policy_document.bedrock_mngd_kb_policy.json
}
