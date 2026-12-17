variable "project_name" {
  type        = string
  description = "Prefix used for IAM resources"
}

variable "aws_region" {
  type        = string
  description = "AWS region for scoped CloudWatch log resources"
}

variable "account_id" {
  type        = string
  description = "AWS account ID"
}

variable "artifact_bucket_name" {
  type        = string
  description = "S3 bucket name for CI/CD release artifacts"
}

variable "github_oidc_assume_role_policy_json" {
  type        = string
  description = "JSON assume role policy from the OIDC module"
}