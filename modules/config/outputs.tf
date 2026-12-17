output "config_rule_name" {
  value = aws_config_config_rule.iam_access_key_age.name
}

output "ssm_document_name" {
  value = one(aws_ssm_document.disable_iam_user_access_keys[*].name)
}

output "remediation_role_arn" {
  value = one(aws_iam_role.ssm_config_remediation[*].arn)
}