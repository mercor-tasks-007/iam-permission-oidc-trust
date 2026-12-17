variable "github_repository" {
  type        = string
  description = "GitHub repository in owner/repo format"
}

variable "allowed_branch_ref" {
  type        = string
  description = "Git ref allowed in OIDC sub claim, e.g. refs/heads/main"
}