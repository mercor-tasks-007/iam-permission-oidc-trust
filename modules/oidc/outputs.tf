output "account_id" {
  value = data.aws_caller_identity.current.account_id
}

output "oidc_provider_arn" {
  value = local.github_oidc_provider_arn
}

output "assume_role_policy_json" {
  value = data.aws_iam_policy_document.github_oidc_assume_role.json
}