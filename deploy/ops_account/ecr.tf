resource "aws_ecr_registry_scanning_configuration" "configuration" {
  scan_type = "ENHANCED"

  rule {
    scan_frequency = "CONTINUOUS_SCAN"
    repository_filter {
      filter      = "*"
      filter_type = "WILDCARD"
    }
  }
}


# TODO remove this repo once "Cleanup docker container" PR is merged and changes applied everywhere
resource "aws_ecr_repository" "python" {
  name                 = "python"
  image_tag_mutability = "MUTABLE"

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



resource "aws_ecr_repository" "hydra-telemetry-aws-ingest-data_compactor" {
  name                 = "hydra-telemetry-aws-ingest-data_compactor"
  image_tag_mutability = "MUTABLE"

  encryption_configuration {
    encryption_type = "AES256"
  }
}

resource "aws_ecr_repository_policy" "hydra-telemetry-aws-ingest-data_compactor" {
  repository = aws_ecr_repository.hydra-telemetry-aws-ingest-data_compactor.name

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


resource "aws_ecr_repository" "hydra_telemetry_aws_processing" {
  name                 = "hydra-telemetry-aws-processing"
  image_tag_mutability = "MUTABLE"

  encryption_configuration {
    encryption_type = "AES256"
  }
}


resource "aws_ecr_repository_policy" "hydra_telemetry_aws_processing" {
  repository = aws_ecr_repository.hydra_telemetry_aws_processing.name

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
