# 06_iam_eval.tf

# ###############################
# Project-level IAM service role for Bedrock model evaluation jobs
# ###############################
# trust policy: allow assume role
data "aws_iam_policy_document" "bedrock_eval_job_trust_policy" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["bedrock.amazonaws.com"]
    }

    # condition: when account = identity
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }

    # condition: when service arn = evaluation-job
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:bedrock:${var.aws_region}:${data.aws_caller_identity.current.account_id}:evaluation-job/*"]
    }
  }
}

# identity policy: allow assume role
data "aws_iam_policy_document" "bedrock_eval_job_roles_policy" {
  # allow invoke model, and the extra actions in the AWS-documented service role policy
  # https://docs.aws.amazon.com/bedrock/latest/userguide/automatic-service-roles.html
  statement {
    effect = "Allow"
    actions = [
      "bedrock:InvokeModel",
      "bedrock:InvokeModelWithResponseStream",
      "bedrock:CreateModelInvocationJob",
      "bedrock:StopModelInvocationJob",
      "bedrock:GetProvisionedModelThroughput",
      "bedrock:GetInferenceProfile",
      "bedrock:ListInferenceProfiles",
      "bedrock:GetImportedModel",
      "bedrock:GetPromptRouter",
    ]
    resources = [
      "arn:aws:bedrock:*::foundation-model/*",
      "arn:aws:bedrock:*:${data.aws_caller_identity.current.account_id}:inference-profile/*",
      "arn:aws:bedrock:*:${data.aws_caller_identity.current.account_id}:provisioned-model/*",
      "arn:aws:bedrock:*:${data.aws_caller_identity.current.account_id}:imported-model/*",
      "arn:aws:bedrock:*:${data.aws_caller_identity.current.account_id}:application-inference-profile/*",
      "arn:aws:bedrock:*:${data.aws_caller_identity.current.account_id}:default-prompt-router/*",
    ]
  }

  # allow RAG evaluation jobs to query knowledge bases in this account/region
  # https://docs.aws.amazon.com/bedrock/latest/userguide/rag-eval-service-roles.html
  statement {
    effect = "Allow"
    actions = [
      "bedrock:Retrieve",
      "bedrock:RetrieveAndGenerate",
    ]
    resources = ["arn:aws:bedrock:${var.aws_region}:${data.aws_caller_identity.current.account_id}:knowledge-base/*"]
  }

  # allow access bucket
  statement {
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:AbortMultipartUpload",
      "s3:ListBucket",
      "s3:ListBucketMultipartUploads",
      "s3:GetBucketLocation",
    ]
    resources = [
      aws_s3_bucket.project.arn,
      "${aws_s3_bucket.project.arn}/*",
    ]
  }
}

# assume role
resource "aws_iam_role" "eval" {
  name               = "${local.name_prefix}-bedrock-eval"
  assume_role_policy = data.aws_iam_policy_document.bedrock_eval_job_trust_policy.json
}

# policy
resource "aws_iam_role_policy" "eval" {
  name   = "eval-access"
  role   = aws_iam_role.eval.id
  policy = data.aws_iam_policy_document.bedrock_eval_job_roles_policy.json
}
