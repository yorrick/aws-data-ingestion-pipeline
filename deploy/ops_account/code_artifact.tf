resource "aws_codeartifact_domain" "production" {
  domain = "production"
  encryption_key = aws_kms_key.code_artifact.arn
}

resource "aws_codeartifact_repository" "liveops" {
  repository = "liveops"
  domain     = aws_codeartifact_domain.production.domain
}

resource "aws_kms_key" "code_artifact" {
  description = "KMS key for CodeArtifact"
}

data "aws_iam_policy_document" "default" {
  statement {
    effect = "Allow"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalOrgID"
      values   = [data.aws_organizations_organization.organization.id]
    }

    actions   = [
      "codeartifact:*",
      "sts:GetServiceBearerToken",
    ]
    resources = ["*"]
  }
}

resource "aws_codeartifact_domain_permissions_policy" "default" {
  domain          = aws_codeartifact_domain.production.domain
  policy_document = data.aws_iam_policy_document.default.json
}

resource "aws_codeartifact_repository_permissions_policy" "default" {
  domain          = aws_codeartifact_domain.production.domain
  policy_document = data.aws_iam_policy_document.default.json
  repository      = aws_codeartifact_repository.liveops.repository
}
