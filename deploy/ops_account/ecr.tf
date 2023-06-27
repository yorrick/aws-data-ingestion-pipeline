resource "aws_ecr_repository" "python" {
  name                 = "python"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}


resource "aws_ecr_repository_policy" "python" {
  repository = aws_ecr_repository.python.name

  policy = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
        {
          "Effect": "Allow",
          "Principal": {
            "AWS": "*"
          },
          "Action": "ecr:*",
          "Condition": {
            "StringLike": {
              "aws:PrincipalARN": "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AWSAdministratorAccess_*"
            }
          }
        },
        {
          "Effect": "Allow",
          "Principal": {
            "AWS": "*"
          },
          "Action": [
            "ecr:GetAuthorizationToken",
            "ecr:BatchCheckLayerAvailability",
            "ecr:GetDownloadUrlForLayer",
            "ecr:BatchGetImage",
          ],
          "Condition": {
            "StringEquals": {
              "aws:PrincipalOrgID": data.aws_organizations_organization.organization.id
            }
          }
        }
      ]
    }
  )
}



resource "aws_ecr_repository" "hydra_telemetry_external_integrations" {
  name                 = "hydra-telemetry-external-integrations"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}


resource "aws_ecr_repository_policy" "hydra_telemetry_external_integrations" {
  repository = aws_ecr_repository.hydra_telemetry_external_integrations.name

  policy = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
        {
          "Effect": "Allow",
          "Principal": {
            "AWS": "*"
          },
          "Action": "ecr:*",
          "Condition": {
            "StringLike": {
              "aws:PrincipalARN": "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AWSAdministratorAccess_*"
            }
          }
        },
        {
          "Effect": "Allow",
          "Principal": {
            "AWS": "*"
          },
          "Action": [
            "ecr:GetAuthorizationToken",
            "ecr:BatchCheckLayerAvailability",
            "ecr:GetDownloadUrlForLayer",
            "ecr:BatchGetImage",
          ],
          "Condition": {
            "StringEquals": {
              "aws:PrincipalOrgID": data.aws_organizations_organization.organization.id
            }
          }
        }
      ]
    }
  )
}

resource "aws_ecr_repository" "ingest_app_packaging" {
  name                 = "ingest-app-packaging"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}


resource "aws_ecr_repository_policy" "ingest_app_packaging" {
  repository = aws_ecr_repository.ingest_app_packaging.name

  policy = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
        {
          "Effect": "Allow",
          "Principal": {
            "AWS": "*"
          },
          "Action": "ecr:*",
          "Condition": {
            "StringLike": {
              "aws:PrincipalARN": "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AWSAdministratorAccess_*"
            }
          }
        },
        {
          "Effect": "Allow",
          "Principal": {
            "AWS": "*"
          },
          "Action": [
            "ecr:GetAuthorizationToken",
            "ecr:BatchCheckLayerAvailability",
            "ecr:GetDownloadUrlForLayer",
            "ecr:BatchGetImage",
          ],
          "Condition": {
            "StringEquals": {
              "aws:PrincipalOrgID": data.aws_organizations_organization.organization.id
            }
          }
        }
      ]
    }
  )
}
