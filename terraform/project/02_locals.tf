# locals.tf

locals {
  # ###############################
  # Project
  # ###############################
  project     = "aws-bedrock-note"
  name_prefix = "${local.project}-${var.env}"

  common_tags = {
    Project     = local.project
    Environment = var.env
    ManagedBy   = "Terraform"
  }

}
