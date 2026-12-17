variable "project_name" {
  type        = string
  description = "Prefix used for AWS Config and SSM resources"
}

variable "account_id" {
  type        = string
  description = "AWS account ID"
}

variable "config_bucket_name" {
  type        = string
  description = "S3 bucket name for AWS Config delivery channel"
}

variable "max_access_key_age_days" {
  type        = number
  description = "Maximum allowed age in days for active IAM user access keys"
}

variable "enable_remediation" {
  type        = bool
  description = "Enables SSM remediation IAM role, runbook, and Config remediation configuration"
  default     = false
}

variable "enable_auto_remediation" {
  type        = bool
  description = "Whether AWS Config automatically runs remediation without manual trigger"
  default     = false
}