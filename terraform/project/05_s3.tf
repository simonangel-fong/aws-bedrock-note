# 05_s3.tf

# ###############################
# Project-level S3 bucket
# ###############################


resource "aws_s3_bucket" "project" {
  region        = var.aws_region                           # pin explicitly: otherwise the region stays whatever state recorded
  bucket        = "${local.name_prefix}-${var.aws_region}" # region in the name: bucket names are global
  force_destroy = true                                     # demo project: allow destroy even when the bucket has objects
}

resource "aws_s3_bucket_ownership_controls" "project" {
  region = var.aws_region
  bucket = aws_s3_bucket.project.id

  rule {
    object_ownership = "BucketOwnerEnforced" # disables ACLs
  }
}

resource "aws_s3_bucket_public_access_block" "project" {
  region = var.aws_region
  bucket = aws_s3_bucket.project.id

  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "project" {
  region = var.aws_region
  bucket = aws_s3_bucket.project.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "project" {
  region = var.aws_region
  bucket = aws_s3_bucket.project.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}
