# 07_observability.tf

# ###############################
# Model invocation logging -> CloudWatch Logs
# ###############################
# log group
resource "aws_cloudwatch_log_group" "bedrock_invocation" {
  name              = "/aws/bedrock/modelinvocations"
  retention_in_days = 7
}

# trust policy: allow Bedrock to assume the role
data "aws_iam_policy_document" "bedrock_logging_trust_policy" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["bedrock.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:bedrock:${var.aws_region}:${data.aws_caller_identity.current.account_id}:*"]
    }
  }
}

# identity policy: allow writing to the log stream
data "aws_iam_policy_document" "bedrock_logging_role_policy" {
  statement {
    effect    = "Allow"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.bedrock_invocation.arn}:log-stream:aws/bedrock/modelinvocations"]
  }
}

# IAM Role
resource "aws_iam_role" "bedrock_logging" {
  name               = "${local.name_prefix}-bedrock-invocation-logging"
  assume_role_policy = data.aws_iam_policy_document.bedrock_logging_trust_policy.json
}

resource "aws_iam_role_policy" "bedrock_logging" {
  name   = "invocation-logging-access"
  role   = aws_iam_role.bedrock_logging.id
  policy = data.aws_iam_policy_document.bedrock_logging_role_policy.json
}

# enable model invocation logging (one per account per region)
resource "aws_bedrock_model_invocation_logging_configuration" "this" {
  # the role policy must exist before Bedrock validates the destination
  depends_on = [aws_iam_role_policy.bedrock_logging]

  logging_config {
    text_data_delivery_enabled      = true
    image_data_delivery_enabled     = false
    embedding_data_delivery_enabled = false
    video_data_delivery_enabled     = false

    cloudwatch_config {
      log_group_name = aws_cloudwatch_log_group.bedrock_invocation.name
      role_arn       = aws_iam_role.bedrock_logging.arn
    }
  }
}
