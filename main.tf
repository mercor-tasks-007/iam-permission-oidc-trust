data "aws_caller_identity" "current" {}

provider "aws" {
  region = var.aws_region
}

module "oidc" {
  source = "./modules/oidc"

  github_repository  = var.github_repository
  allowed_branch_ref = var.allowed_branch_ref
}

module "iam" {
  source = "./modules/iam"

  project_name                        = var.project_name
  aws_region                          = var.aws_region
  account_id                          = module.oidc.account_id
  artifact_bucket_name                = var.artifact_bucket_name
  github_oidc_assume_role_policy_json = module.oidc.assume_role_policy_json
}

module "config" {
  source = "./modules/config"

  project_name            = var.project_name
  account_id              = module.oidc.account_id
  config_bucket_name      = var.config_bucket_name
  max_access_key_age_days = var.max_access_key_age_days
  enable_auto_remediation = false
  enable_remediation      = false
}