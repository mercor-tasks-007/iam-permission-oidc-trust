output "cicd_role_arn" {
  value = aws_iam_role.cicd_oidc_role.arn
}

output "cicd_role_name" {
  value = aws_iam_role.cicd_oidc_role.name
}

output "permission_boundary_arn" {
  value = aws_iam_policy.pipeline_permission_boundary.arn
}