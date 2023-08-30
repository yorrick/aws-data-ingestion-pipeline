resource "aws_iam_role" "redshift_serverless" {
  count = var.create_redshift_resources ? 1 : 0
  name = "${terraform.workspace}-redshift_serverless"

  assume_role_policy = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
          {
              "Effect": "Allow",
              "Principal": {
                  "Service": [
                      "sagemaker.amazonaws.com",
                      "redshift.amazonaws.com",
                      "redshift-serverless.amazonaws.com"
                  ]
              },
              "Action": "sts:AssumeRole"
          }
      ]
    }
  )

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

resource "aws_iam_role_policy_attachment" "redshift_serverless_AmazonRedshiftAllCommandsFullAccess" {
  count = var.create_redshift_resources ? 1 : 0
  policy_arn = "arn:aws:iam::aws:policy/AmazonRedshiftAllCommandsFullAccess"
  role       = aws_iam_role.redshift_serverless[count.index].name
}

resource "aws_iam_role_policy_attachment" "redshift_serverless_AmazonS3ReadOnlyAccess" {
  count = var.create_redshift_resources ? 1 : 0
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"
  role       = aws_iam_role.redshift_serverless[count.index].name
}

resource "aws_iam_role_policy_attachment" "redshift_serverless_AWSGlueConsoleFullAccess" {
  count = var.create_redshift_resources ? 1 : 0
  policy_arn = "arn:aws:iam::aws:policy/AWSGlueConsoleFullAccess"
  role       = aws_iam_role.redshift_serverless[count.index].name
}

resource "aws_iam_role_policy_attachment" "redshift_serverless_s3_access" {
  count = var.create_redshift_resources ? 1 : 0
  policy_arn = aws_iam_policy.redshift_serverless_s3[count.index].arn
  role       = aws_iam_role.redshift_serverless[count.index].name
}

resource "aws_iam_policy" "redshift_serverless_s3" {
  count = var.create_redshift_resources ? 1 : 0
  name = "${terraform.workspace}-redshift_serverless_s3"

  policy = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
          {
              "Action": [
                  "s3:GetObject",
                  "s3:GetBucketAcl",
                  "s3:GetBucketCors",
                  "s3:GetEncryptionConfiguration",
                  "s3:GetBucketLocation",
                  "s3:ListBucket",
                  "s3:ListAllMyBuckets",
                  "s3:ListMultipartUploadParts",
                  "s3:ListBucketMultipartUploads",
                  "s3:PutObject",
                  "s3:PutBucketAcl",
                  "s3:PutBucketCors",
                  "s3:DeleteObject",
                  "s3:AbortMultipartUpload",
                  "s3:CreateBucket"
              ],
              "Effect": "Allow",
              "Resource": [
                  "arn:aws:s3:::${aws_s3_bucket.telemetry.bucket}/*",
                  "arn:aws:s3:::${aws_s3_bucket.telemetry.bucket}"
              ]
          }
      ]
    }
  )

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

resource "aws_security_group" "redshift_serverless" {
  count = var.create_redshift_resources ? 1 : 0
  name        = "${terraform.workspace}-redshift_serverless"
  description = "Redshift Serverless SG"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "Allow traffic on port 5439 for Redshift"
    from_port   = 5439
    to_port     = 5439
    protocol    = "tcp"
    cidr_blocks = [for cidr in concat(
      values(var.phx_vpn_cidrs),
      [for ip in var.redshift_extra_whitelisted_ips: "${split("#", ip)[1]}/32"],
      var.google_data_studio_cidrs,
      var.aws_quicksight_cidrs,
    ): cidr]
  }

  # only adds the rule if Airflow resources are created
  dynamic "ingress" {
    for_each = range(0, var.create_airflow_resources ? 1 : 0)
    content {
      description = "Allow traffic on port 5439 for Redshift from Airflow"
      from_port   = 5439
      to_port     = 5439
      protocol    = "tcp"
      security_groups = [aws_security_group.telemetry_airflow[0].id]
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

# A workgroup is a collection of compute resources from which an endpoint is created
resource "aws_redshiftserverless_workgroup" "telemetry" {
  count = var.create_redshift_resources ? 1 : 0
  namespace_name = aws_redshiftserverless_namespace.telemetry[0].namespace_name
  workgroup_name = "${terraform.workspace}-telemetry"

  publicly_accessible = true
  enhanced_vpc_routing = true

  base_capacity = 32

  config_parameter {
    parameter_key = "max_query_execution_time"
    parameter_value = 3600
  }

  security_group_ids = [aws_security_group.redshift_serverless[0].id]
  subnet_ids = [for subnet in aws_subnet.airflow_public: subnet.id]

  lifecycle {
    ignore_changes = [config_parameter]
  }

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

locals {
  namespace_name = "${terraform.workspace}-telemetry"
}

# A namespace is a collection of database objects and users
resource "aws_redshiftserverless_namespace" "telemetry" {
  count = var.create_redshift_resources ? 1 : 0
  namespace_name = local.namespace_name
  # Specify both the user name and password, or neither
#  admin_username = "admin"
  db_name = local.namespace_name


  default_iam_role_arn = aws_iam_role.redshift_serverless[0].arn
  iam_roles = [aws_iam_role.redshift_serverless[0].arn]

  log_exports = ["userlog", "connectionlog", "useractivitylog"]
  # Your data is encrypted by default with an AWS owned key.
#  kms_key_id = "xxx"

  tags = {
    application = "hydra-telemetry-aws-processing"
  }

  # See https://github.com/hashicorp/terraform-provider-aws/issues/26624
  lifecycle {
    ignore_changes = [iam_roles]
  }

  depends_on = [
    aws_cloudwatch_log_group.redshift_serverless_connectionlog,
    aws_cloudwatch_log_group.redshift_serverless_useractivitylog,
    aws_cloudwatch_log_group.redshift_serverless_userlog
  ]
}

resource "aws_cloudwatch_log_group" "redshift_serverless_connectionlog" {
  count = var.create_redshift_resources ? 1 : 0
  name              = "/aws/redshift/${local.namespace_name}/connectionlog"
  retention_in_days = 90
  kms_key_id = aws_kms_key.cloudwatch_log_group.arn

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

resource "aws_cloudwatch_log_group" "redshift_serverless_useractivitylog" {
  count = var.create_redshift_resources ? 1 : 0
  name              = "/aws/redshift/${local.namespace_name}/useractivitylog"
  retention_in_days = 90
  kms_key_id = aws_kms_key.cloudwatch_log_group.arn

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

resource "aws_cloudwatch_log_group" "redshift_serverless_userlog" {
  count = var.create_redshift_resources ? 1 : 0
  name              = "/aws/redshift/${local.namespace_name}/userlog"
  retention_in_days = 90
  kms_key_id = aws_kms_key.cloudwatch_log_group.arn

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

locals {
  redshift_schemas = var.create_redshift_resources ? {
    "telemetry" = aws_athena_database.telemetry.name
    "dev" = aws_athena_database.processed_dev.name
    "ci_cd" = aws_athena_database.processed_ci_cd.name
    "prod" = aws_athena_database.processed.name
  } : {}
}

locals {
  force_redshift_processed_external_schema_recreation_value = var.force_redshift_processed_external_schema_recreation ? uuid() : var.force_redshift_processed_external_schema_recreation_value
}


# There are Redshift Terraform providers out there, but none of them use the Redshift Data API that allow us to connnect to RS without a Postgres driver,
# and those providers need connection info to be passed in at provider initialization time, which is not possible because TF also provisions the Redshift endpoint
module "redshift_processed_external_schema" {
  for_each = local.redshift_schemas

  source = "../modules/adhoc-terraform-resource"

  create_command = "./../../redshift.py create-external-schema"
  destroy_command = "./../../redshift.py destroy-external-schema"

  triggers = {
    force_recreate_value = local.force_redshift_processed_external_schema_recreation_value
    schema_name = each.value
    glue_database_name = each.value
    role_name = aws_iam_role.redshift_serverless[0].name
    database_name = aws_redshiftserverless_namespace.telemetry[0].namespace_name
    workgroup_name = aws_redshiftserverless_workgroup.telemetry[0].workgroup_name
  }
}

resource "random_password" "data_studio_user_password" {
  count = var.create_redshift_resources ? 1 : 0

  length    = 16
  special   = true
  min_lower = 1
  min_upper = 1
  min_numeric = 1
  min_special = 1
}

locals {
  force_data_studio_user_recreation_value = var.force_data_studio_user_recreation ? uuid() : var.force_data_studio_user_recreation_value
}

# There are Redshift Terraform providers out there, but none of them use the Redshift Data API that allow us to connnect to RS without a Postgres driver,
# and those providers need connection info to be passed in at provider initialization time, which is not possible because TF also provisions the Redshift endpoint
module "redshift_processed_data_studio_user" {
  count = var.create_redshift_resources ? 1 : 0

  source = "../modules/adhoc-terraform-resource"

  create_command = "./../../redshift.py create-user"
  destroy_command = "./../../redshift.py destroy-user"

  triggers = {
    force_recreate_value = local.force_data_studio_user_recreation_value
    user_name = "data_studio"
    password = random_password.data_studio_user_password[0].result
    database_name = aws_redshiftserverless_namespace.telemetry[0].namespace_name
    workgroup_name = aws_redshiftserverless_workgroup.telemetry[0].workgroup_name
  }

  depends_on = [module.redshift_processed_external_schema]
}
