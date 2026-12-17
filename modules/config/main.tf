data "aws_iam_policy_document" "aws_config_assume_role" {
  statement {
    sid     = "AllowAWSConfigAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["config.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "aws_config_recorder_role" {
  name               = "${var.project_name}-config-role"
  assume_role_policy = data.aws_iam_policy_document.aws_config_assume_role.json
}

data "aws_iam_policy_document" "aws_config_recorder_policy" {
  statement {
    sid    = "AllowConfigBucketDelivery"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:GetBucketAcl"
    ]
    resources = [
      "arn:aws:s3:::${var.config_bucket_name}",
      "arn:aws:s3:::${var.config_bucket_name}/*"
    ]
  }

  statement {
    sid    = "AllowConfigIAMInspection"
    effect = "Allow"
    actions = [
      "iam:GetPolicy",
      "iam:GetPolicyVersion",
      "iam:GetRole",
      "iam:ListAttachedRolePolicies",
      "iam:ListRolePolicies",
      "iam:ListUsers"
    ]
    resources = [
      "arn:aws:iam::${var.account_id}:role/*",
      "arn:aws:iam::${var.account_id}:policy/*",
      "arn:aws:iam::${var.account_id}:user/*"
    ]
  }

  dynamic "statement" {
    for_each = var.enable_remediation ? [1] : []
    content {
      sid       = "AllowPassRemediationRole"
      effect    = "Allow"
      actions   = ["iam:PassRole"]
      resources = [aws_iam_role.ssm_config_remediation[0].arn]
    }
  }
}

resource "aws_iam_role_policy" "aws_config_recorder_inline" {
  name   = "${var.project_name}-config-inline"
  role   = aws_iam_role.aws_config_recorder_role.id
  policy = data.aws_iam_policy_document.aws_config_recorder_policy.json
}

resource "aws_iam_role_policy_attachment" "config_service_role" {
  role       = aws_iam_role.aws_config_recorder_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWS_ConfigRole"
}

resource "aws_config_configuration_recorder" "main" {
  name     = "${var.project_name}-recorder"
  role_arn = aws_iam_role.aws_config_recorder_role.arn

  recording_group {
    all_supported                 = true
    include_global_resource_types = true
  }
}

resource "aws_config_delivery_channel" "main" {
  name           = "${var.project_name}-delivery-channel"
  s3_bucket_name = var.config_bucket_name
  depends_on     = [aws_config_configuration_recorder.main]
}

resource "aws_config_config_rule" "iam_access_key_age" {
  name = "${var.project_name}-iam-access-key-age"

  source {
    owner             = "AWS"
    source_identifier = "ACCESS_KEYS_ROTATED"
  }

  input_parameters = jsonencode({
    maxAccessKeyAge = tostring(var.max_access_key_age_days)
  })

  depends_on = [aws_config_delivery_channel.main]
}

resource "aws_config_configuration_recorder_status" "main" {
  name       = aws_config_configuration_recorder.main.name
  is_enabled = true

  depends_on = [
    aws_config_delivery_channel.main,
    aws_iam_role_policy_attachment.config_service_role,
  ]
}

# --- Remediation Resources (enabled when var.enable_remediation = true) ---

data "aws_iam_policy_document" "ssm_remediation_assume_role" {
  count = var.enable_remediation ? 1 : 0

  statement {
    sid     = "AllowSSMAutomationAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ssm.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ssm_config_remediation" {
  count = var.enable_remediation ? 1 : 0

  name               = "${var.project_name}-ssm-remediation-role"
  assume_role_policy = data.aws_iam_policy_document.ssm_remediation_assume_role[0].json
}

data "aws_iam_policy_document" "ssm_remediation_policy" {
  count = var.enable_remediation ? 1 : 0

  statement {
    sid       = "AllowListIAMUsersForIdResolution"
    effect    = "Allow"
    actions   = ["iam:ListUsers"]
    resources = ["*"]
  }

  statement {
    sid    = "AllowDisableExpiredAccessKeys"
    effect = "Allow"
    actions = [
      "iam:ListAccessKeys",
      "iam:UpdateAccessKey"
    ]
    resources = [
      "arn:aws:iam::${var.account_id}:user/*"
    ]
  }
}

resource "aws_iam_role_policy" "ssm_remediation_inline" {
  count = var.enable_remediation ? 1 : 0

  name   = "${var.project_name}-ssm-remediation-inline"
  role   = aws_iam_role.ssm_config_remediation[0].id
  policy = data.aws_iam_policy_document.ssm_remediation_policy[0].json
}

resource "aws_ssm_document" "disable_iam_user_access_keys" {
  count = var.enable_remediation ? 1 : 0

  name            = "${var.project_name}-DisableAccessKey"
  document_type   = "Automation"
  document_format = "YAML"

  content = yamlencode({
    schemaVersion = "0.3"
    description   = "Resolves IAM UserName from UserId if needed and disables active IAM access keys"
    assumeRole    = "{{ AutomationAssumeRole }}"
    parameters = {
      UserName = {
        type        = "String"
        description = "IAM user name or unique ID (AIDA...) to inspect and disable keys for"
      }
      AutomationAssumeRole = {
        type        = "String"
        description = "IAM role ARN assumed by SSM Automation"
      }
    }
    mainSteps = [
      {
        name   = "ResolveUserName"
        action = "aws:executeScript"
        inputs = {
          Runtime = "python3.11"
          Handler = "handler"
          InputPayload = {
            UserOrId = "{{ UserName }}"
          }
          Script = <<-PYTHON
            import boto3

            def handler(event, context):
                iam = boto3.client("iam")
                target = event["UserOrId"].strip()

                paginator = iam.get_paginator("list_users")
                for page in paginator.paginate():
                    for user in page.get("Users", []):
                        if user.get("UserId") == target or user.get("UserName") == target:
                            return {"ResolvedUserName": user["UserName"]}

                raise ValueError(f"Could not find IAM user matching '{target}'")
          PYTHON
        }
        outputs = [
          {
            Name     = "ResolvedUserName"
            Selector = "$.Payload.ResolvedUserName"
            Type     = "String"
          }
        ]
      },
      {
        name   = "DisableActiveAccessKeys"
        action = "aws:executeScript"
        inputs = {
          Runtime = "python3.11"
          Handler = "handler"
          InputPayload = {
            UserName = "{{ ResolveUserName.ResolvedUserName }}"
          }
          Script = <<-PYTHON
            import boto3

            def handler(event, context):
                iam = boto3.client("iam")
                user_name = event["UserName"]
                disabled_keys = []

                paginator = iam.get_paginator("list_access_keys")
                for page in paginator.paginate(UserName=user_name):
                    for key in page.get("AccessKeyMetadata", []):
                        if key.get("Status") == "Active":
                            key_id = key["AccessKeyId"]
                            iam.update_access_key(
                                UserName=user_name,
                                AccessKeyId=key_id,
                                Status="Inactive"
                            )
                            disabled_keys.append(key_id)

                return {
                    "UserName": user_name,
                    "DisabledAccessKeys": disabled_keys
                }
          PYTHON
        }
        outputs = [
          {
            Name     = "DisabledAccessKeys"
            Selector = "$.Payload.DisabledAccessKeys"
            Type     = "StringList"
          }
        ]
      }
    ]
  })
}

resource "aws_config_remediation_configuration" "iam_access_key_remediation" {
  count = var.enable_remediation ? 1 : 0

  config_rule_name = aws_config_config_rule.iam_access_key_age.name
  resource_type    = "AWS::IAM::User"
  target_type      = "SSM_DOCUMENT"
  target_id        = aws_ssm_document.disable_iam_user_access_keys[0].name
  automatic        = var.enable_auto_remediation

  parameter {
    name         = "AutomationAssumeRole"
    static_value = aws_iam_role.ssm_config_remediation[0].arn
  }

  parameter {
    name           = "UserName"
    resource_value = "RESOURCE_ID"
  }

  depends_on = [aws_ssm_document.disable_iam_user_access_keys]
}

resource "aws_config_config_rule" "iam_policy_no_wildcards" {
  count = var.enable_remediation ? 1 : 0
  name = "${var.project_name}-iam-no-wildcards"

  source {
    owner             = "AWS"
    source_identifier = "IAM_POLICY_NO_STAR_IN_ACTIONS_OR_RESOURCES"
  }

  depends_on = [aws_config_delivery_channel.main]
}