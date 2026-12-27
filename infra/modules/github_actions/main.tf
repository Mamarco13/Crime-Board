# =============================================================================
# Identidad de GitHub Actions en AWS — Hito 4
# =============================================================================
# - OIDC de GitHub: credenciales temporales, sin claves de larga duración.
# - Rol audit: solo lectura del estado y de los recursos que Terraform refresca.
# - Rol deploy: solo SSM SendCommand/GetCommandInvocation sobre la instancia.
# No se concede terraform apply al CD automático.
# =============================================================================

locals {
  oidc_url          = "https://token.actions.githubusercontent.com"
  repository_parts  = split("/", var.github_repository)
  legacy_subject    = "repo:${var.github_repository}:ref:refs/heads/${var.github_branch}"
  immutable_subject = length(var.github_owner_id) > 0 && length(var.github_repository_id) > 0 ? "repo:${local.repository_parts[0]}@${var.github_owner_id}/${local.repository_parts[1]}@${var.github_repository_id}:ref:refs/heads/${var.github_branch}" : ""
  allowed_subjects  = compact([local.legacy_subject, local.immutable_subject])

  create_oidc_provider = var.github_oidc_provider_arn == ""
}

data "aws_caller_identity" "current" {}

# Thumbprints públicos de la cadena de certificados de GitHub Actions.
# Si la cuenta ya dispone de un proveedor, pásalo en github_oidc_provider_arn.
resource "aws_iam_openid_connect_provider" "github" {
  count = local.create_oidc_provider ? 1 : 0

  url            = local.oidc_url
  client_id_list = ["sts.amazonaws.com"]
  thumbprint_list = [
    "6938fd4d98bab03faadb97b34396831e3780aea1",
    "1c58a3a8518e8759bf075b76b750d4f2df264fcd",
  ]

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-github-oidc"
  })
}

locals {
  oidc_provider_arn = local.create_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : var.github_oidc_provider_arn
}

data "aws_iam_policy_document" "assume_github" {
  statement {
    sid     = "AllowGitHubActionsOIDC"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = local.allowed_subjects
    }
  }
}

# Nombres fijos: si el laboratorio se destruye y se vuelve a crear, los ARN
# de los roles no cambian y los secrets de GitHub siguen siendo válidos.
resource "aws_iam_role" "audit" {
  name               = "${var.name_prefix}-github-audit"
  description        = "Auditoría Terraform (solo lectura) desde GitHub Actions"
  assume_role_policy = data.aws_iam_policy_document.assume_github.json

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-github-audit"
  })
}

resource "aws_iam_role" "deploy" {
  name               = "${var.name_prefix}-github-deploy"
  description        = "Despliegue por SSM desde GitHub Actions"
  assume_role_policy = data.aws_iam_policy_document.assume_github.json

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-github-deploy"
  })
}

data "aws_iam_policy_document" "audit" {
  statement {
    sid    = "ReadTerraformStateBucket"
    effect = "Allow"

    actions = [
      "s3:ListBucket",
      "s3:GetBucketLocation",
      "s3:GetBucketVersioning",
      "s3:GetEncryptionConfiguration",
      "s3:GetBucketPublicAccessBlock",
      "s3:GetBucketPolicy",
      "s3:GetBucketOwnershipControls",
      "s3:GetBucketTagging",
    ]
    resources = ["arn:aws:s3:::${var.state_bucket_name}"]
  }

  statement {
    sid    = "ReadAndLockTerraformState"
    effect = "Allow"

    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
    ]
    resources = [
      "arn:aws:s3:::${var.state_bucket_name}/${var.state_key}",
      "arn:aws:s3:::${var.state_bucket_name}/${var.state_key}.tflock",
    ]
  }

  statement {
    sid       = "ReadComputeAndNetwork"
    effect    = "Allow"
    actions   = ["ec2:Describe*"]
    resources = ["*"]
  }

  statement {
    sid    = "ReadIamMetadata"
    effect = "Allow"

    actions = [
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:GetInstanceProfile",
      "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies",
      "iam:ListInstanceProfilesForRole",
    ]
    resources = [
      "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${var.name_prefix}-*",
      "arn:aws:iam::${data.aws_caller_identity.current.account_id}:instance-profile/${var.name_prefix}-*",
    ]
  }

  statement {
    sid    = "ReadIamOidcAndManagedPolicies"
    effect = "Allow"

    actions = [
      "iam:GetOpenIDConnectProvider",
      "iam:ListOpenIDConnectProviders",
      "iam:GetPolicy",
    ]
    resources = ["*"]
  }

  statement {
    sid    = "ReadSecretMetadata"
    effect = "Allow"

    actions = [
      "secretsmanager:DescribeSecret",
      "secretsmanager:GetSecretValue",
      "secretsmanager:GetResourcePolicy",
      "secretsmanager:ListSecretVersionIds",
    ]
    resources = [
      "arn:aws:secretsmanager:${var.aws_region}:${data.aws_caller_identity.current.account_id}:secret:${var.name_prefix}*",
    ]
  }
}

resource "aws_iam_role_policy" "audit" {
  name   = "terraform-audit-readonly"
  role   = aws_iam_role.audit.id
  policy = data.aws_iam_policy_document.audit.json
}

data "aws_iam_policy_document" "deploy" {
  statement {
    sid    = "SendCommandsToLabInstance"
    effect = "Allow"

    actions = ["ssm:SendCommand"]
    resources = [
      "arn:aws:ec2:${var.aws_region}:${data.aws_caller_identity.current.account_id}:instance/${var.instance_id}",
      "arn:aws:ssm:${var.aws_region}::document/AWS-RunShellScript",
    ]
  }

  statement {
    sid       = "ReadCommandResult"
    effect    = "Allow"
    actions   = ["ssm:GetCommandInvocation"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "deploy" {
  name   = "ssm-deploy-instance-only"
  role   = aws_iam_role.deploy.id
  policy = data.aws_iam_policy_document.deploy.json
}
