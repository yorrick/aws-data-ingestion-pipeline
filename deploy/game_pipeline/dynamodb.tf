resource "aws_dynamodb_table" "model_version" {
  name           = "${replace(terraform.workspace, "_", "-")}-model_version"
  billing_mode   = "PAY_PER_REQUEST"

  hash_key       = "event_name"
  range_key      = "version"

  attribute {
    name = "event_name"
    type = "S"
  }

  attribute {
    name = "version"
    type = "S"
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_dax_cluster" "model_version" {
  cluster_name       = "${replace(terraform.workspace, "_", "-")}-model-version"
  iam_role_arn       = aws_iam_role.dax_model_version.arn
  node_type          = "dax.t3.small"
  # having at least 2 nodes allows for 0 downtime during maintenance
  replication_factor = max(2, length(var.availability_zones))
  maintenance_window = "sun:05:00-sun:06:00"
  server_side_encryption {
    enabled = true
  }
  parameter_group_name = aws_dax_parameter_group.model_version.name
  subnet_group_name = aws_dax_subnet_group.model_version.name
  security_group_ids = [aws_security_group.dax_sg.id]

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_dax_subnet_group" "model_version" {
  name       = "${replace(terraform.workspace, "_", "-")}-model-version"
  subnet_ids = [for subnet in aws_subnet.private_with_internet_access: subnet.id]
}

resource "aws_dax_parameter_group" "model_version" {
  name = "${replace(terraform.workspace, "_", "-")}-model-version"

  parameters {
    name  = "query-ttl-millis"
    value = var.models_client_caching_ttl_in_seconds * 1000
  }
  parameters {
    name  = "record-ttl-millis"
    value = var.models_client_caching_ttl_in_seconds * 1000
  }
}

resource "aws_iam_role" "dax_model_version" {
  name = "${terraform.workspace}-model_version"

  assume_role_policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "Service": "dax.amazonaws.com"
            },
            "Action": "sts:AssumeRole"
        }
    ]
}
)

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_iam_role_policy_attachment" "dax_model_version" {
  role       = aws_iam_role.dax_model_version.name
  policy_arn = aws_iam_policy.dax_model_version.arn
}

resource "aws_iam_policy" "dax_model_version" {
  name = "${terraform.workspace}-model_version"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "dynamodb:BatchGetItem",
                "dynamodb:GetItem",
                "dynamodb:Query",
                "dynamodb:Scan",
                "dynamodb:DescribeLimits",
                "dynamodb:DescribeTimeToLive",
                "dynamodb:DescribeTable",
                "dynamodb:ListTables"
            ],
            "Resource": [
                "arn:aws:dynamodb:${var.pipeline_region}:${data.aws_caller_identity.current.account_id}:table/${aws_dynamodb_table.model_version.name}"
            ]
        }
    ]
}
)

  tags = {
    tf_workspace = terraform.workspace
  }
}

