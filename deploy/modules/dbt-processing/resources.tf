resource "aws_ecs_cluster" "dbt_cluster" {
  name = "${terraform.workspace}-dbt-cluster"
}

locals {
  scheduler_group_name = "default"
  schedule_name = "${terraform.workspace}-dbt_cron"
  one_time_name = "${terraform.workspace}-dbt_one_time"
  task_overrides = jsonencode({
    "containerOverrides": [
      {
        "name": "python",
        "environment": [
          {"name": "ACCOUNT_NAME", "value": var.account_name},
          {"name": "ENVIRONMENT_NAME", "value": var.environment_name},
          {"name": "DBT_SELECT", "value": "tag:whitelabel tag:${var.product_name}"},
          {"name": "DBT_TARGET", "value": "prod"}
        ],
        "command": [
          "/bin/bash -c \" pip install awscli && aws s3 cp s3://$ARTIFACTS_BUCKET_PREFIX.us-east-1/artifacts/hydra-telemetry-aws-processing/install-and-run.sh /tmp && chmod +x /tmp/install-and-run.sh && /tmp/install-and-run.sh \" "
        ]
      }
    ]
  })
}

resource "aws_scheduler_schedule" "dbt_cron" {
  name       = local.schedule_name
  description = "Cron job for dbt task (${terraform.workspace})"
  group_name = local.scheduler_group_name

  flexible_time_window {
    mode = "OFF"
  }

  # every day at 1am PST
  schedule_expression = "cron(00 01 * * ? *)"
  schedule_expression_timezone = "America/Vancouver"

  target {
    arn      = aws_ecs_cluster.dbt_cluster.arn
    role_arn = aws_iam_role.dbt_cron.arn

    ecs_parameters {
      task_definition_arn = aws_ecs_task_definition.dbt.arn
      task_count = 1
      launch_type = "FARGATE"
      network_configuration {
        subnets = var.subnets
        security_groups = [aws_security_group.dbt_ecs.id]
      }
    }

    input = local.task_overrides
  }
}

resource "aws_security_group" "dbt_ecs" {
  name        = "${terraform.workspace}-dbt_ecs"
  description = "SG for DBT"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    tf_workspace = terraform.workspace
    Name         = "${terraform.workspace}-dbt_ecs"
  }
}

resource "aws_scheduler_schedule" "dbt_one_time" {
  name       = local.one_time_name
  description = "One time job for dbt task (${terraform.workspace})"
  group_name = local.scheduler_group_name

  flexible_time_window {
    mode = "OFF"
  }

  # past ts on purpose, we'll update it manually using a python script
  schedule_expression = "at(2023-01-01T00:00:00)"
  schedule_expression_timezone = "America/Montreal"

  target {
    arn      = aws_ecs_cluster.dbt_cluster.arn
    role_arn = aws_iam_role.dbt_cron.arn

    ecs_parameters {
      task_definition_arn = aws_ecs_task_definition.dbt.arn
      task_count = 1
      launch_type = "FARGATE"
      network_configuration {
        subnets = var.subnets
        security_groups = [aws_security_group.dbt_ecs.id]
      }
    }

    input = local.task_overrides
  }

  lifecycle {
    # those fields will be updated by a python script, so we ignore the changes
    ignore_changes = [
      schedule_expression,
      schedule_expression_timezone,
      # NOTE if overrides are updated, it's necessary to comment that line out for a single apply so changes are applied
      target[0].input,
    ]
  }
}

resource "aws_iam_role" "dbt_cron" {
  name               = "${terraform.workspace}-dbt_cron"
  assume_role_policy = jsonencode(
    {
        "Version": "2012-10-17",
        "Statement": [
            {
                "Effect": "Allow",
                "Principal": {
                    "Service": "scheduler.amazonaws.com"
                },
                "Action": "sts:AssumeRole",
                "Condition": {
                    "StringEquals": {
                        "aws:SourceArn": "arn:aws:scheduler:${var.region}:${data.aws_caller_identity.current.account_id}:schedule/${local.scheduler_group_name}/${local.schedule_name}",
                        "aws:SourceAccount": data.aws_caller_identity.current.account_id
                    }
                }
            },
            {
                "Effect": "Allow",
                "Principal": {
                    "Service": "scheduler.amazonaws.com"
                },
                "Action": "sts:AssumeRole",
                "Condition": {
                    "StringEquals": {
                        "aws:SourceArn": "arn:aws:scheduler:${var.region}:${data.aws_caller_identity.current.account_id}:schedule/${local.scheduler_group_name}/${local.one_time_name}",
                        "aws:SourceAccount": data.aws_caller_identity.current.account_id
                    }
                }
            }
        ]
    }
  )
}

resource "aws_iam_role_policy_attachment" "dbt_cron_pass_roles" {
  role       = aws_iam_role.dbt_cron.name
  policy_arn = aws_iam_policy.dbt_cron_pass_roles.arn
}

resource "aws_iam_policy" "dbt_cron_pass_roles" {
  name        = "${terraform.workspace}-dbt_cron_pass_roles"
  description = "Allow dbt cron to pass roles to ECS tasks"

  policy = jsonencode(
    {
        "Version": "2012-10-17",
        "Statement": [
            {
                "Effect": "Allow",
                "Action": [
                    "ecs:RunTask"
                ],
                "Resource": [
                  aws_ecs_task_definition.dbt.arn
                ],
                "Condition": {
                    "ArnLike": {
                        "ecs:cluster": aws_ecs_cluster.dbt_cluster.arn
                    }
                }
            },
            {
                "Effect": "Allow",
                "Action": [
                    "iam:PassRole"
                ],
                "Resource": [
                    aws_iam_role.dbt_execution_role.arn,
                    aws_iam_role.dbt_task_role.arn,
                ]
            }
        ]
    }
  )
}


resource "aws_ecs_task_definition" "dbt" {
  family                = "${terraform.workspace}-dbt"

  container_definitions = templatefile("${path.module}/dbt.tmpl", {
    REGION = var.region
    ENVIRONMENT_NAME = terraform.workspace
    ACCOUNT_ID = data.aws_caller_identity.current.account_id
    IMAGE = var.image
    LOG_GROUP = aws_cloudwatch_log_group.dbt.name
  })

  task_role_arn      = aws_iam_role.dbt_task_role.arn
  execution_role_arn = aws_iam_role.dbt_execution_role.arn

  memory = 3072
  cpu    = 1024

  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"

  runtime_platform {
    cpu_architecture = "X86_64"
    operating_system_family = "LINUX"
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_log_group" "dbt" {
  name              = "/ecs/${terraform.workspace}-dbt"
  retention_in_days = 60
  kms_key_id        = var.kms_key_arn

  tags = {
    tf_workspace = terraform.workspace
  }
}



data "aws_caller_identity" "current" {}

resource "aws_iam_role" "dbt_task_role" {
  name               = "${terraform.workspace}-dbt_task_role"
  assume_role_policy = jsonencode(
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Principal": {
        "Service": "ecs-tasks.amazonaws.com"
      },
      "Action": "sts:AssumeRole",
      "Condition": {
          "StringEquals": {
              "aws:SourceAccount": data.aws_caller_identity.current.account_id
          },
          "ArnLike": {
              "aws:SourceArn": "arn:aws:ecs:${var.region}:${data.aws_caller_identity.current.account_id}:*"
          }
      }
    }
  ]
}
)

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_iam_role_policy_attachment" "dbt_task_role" {
  count = length(var.ecs_task_iam_policies)
  policy_arn = var.ecs_task_iam_policies[count.index]
  role       = aws_iam_role.dbt_task_role.name
}

resource "aws_iam_role" "dbt_execution_role" {
  name               = "${terraform.workspace}-dbt_execution_role"
  assume_role_policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Sid" : "",
          "Effect" : "Allow",
          "Principal" : {
            "Service" : "ecs-tasks.amazonaws.com"
          },
          "Action" : "sts:AssumeRole"
        }
      ]
    }
  )
}

resource "aws_iam_role_policy_attachment" "dbt_execution_role-AmazonECSTaskExecutionRolePolicy" {
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
  role       = aws_iam_role.dbt_execution_role.name
}

resource "aws_iam_role_policy_attachment" "dbt_execution_role-read_ssm_parameters" {
  policy_arn = aws_iam_policy.read_ssm_parameters.arn
  role       = aws_iam_role.dbt_execution_role.name
}

resource "aws_iam_policy" "read_ssm_parameters" {
  name = "${terraform.workspace}-read_ssm_parameters"

  policy = jsonencode(
    {
        "Version": "2012-10-17",
        "Statement": [
            {
                "Effect": "Allow",
                "Action": [
                    "ssm:GetParameter*"
                ],
                "Resource": [
                    "arn:aws:ssm:${var.region}:${data.aws_caller_identity.current.account_id}:parameter/*"
                ]
            }
        ]
    }
  )
}

resource "aws_cloudwatch_event_rule" "log_task_state_change" {
  name        = "${terraform.workspace}-log_task_state_change"
  description = "Log ECS Task State Changes (${terraform.workspace})"

  event_pattern = jsonencode(
    {
      "source": ["aws.ecs"],
      "detail-type": ["ECS Task State Change"],
      "detail": {
        "clusterArn": [aws_ecs_cluster.dbt_cluster.arn]
      }
    }
  )
}

resource "aws_cloudwatch_event_target" "log_task_state_change" {
  rule      = aws_cloudwatch_event_rule.log_task_state_change.name
  arn       = aws_cloudwatch_log_group.dbt_task_state.arn
}

resource "aws_cloudwatch_log_group" "dbt_task_state" {
  name              = "/ecs/${terraform.workspace}-dbt_task_state"
  retention_in_days = 60
  kms_key_id        = var.kms_key_arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_log_resource_policy" "dbt_task_state" {
  policy_document = data.aws_iam_policy_document.dbt_task_state.json
  policy_name     = "${terraform.workspace}-dbt_task_state"
}

data "aws_iam_policy_document" "dbt_task_state" {
  statement {
    effect = "Allow"
    actions = [
      "logs:CreateLogStream"
    ]

    resources = [
      "${aws_cloudwatch_log_group.dbt_task_state.arn}:*"
    ]

    principals {
      type = "Service"
      identifiers = [
        "events.amazonaws.com"
      ]
    }
  }
  statement {
    effect = "Allow"
    actions = [
      "logs:PutLogEvents"
    ]

    resources = [
      "${aws_cloudwatch_log_group.dbt_task_state.arn}:*:*"
    ]

    principals {
      type = "Service"
      identifiers = [
        "events.amazonaws.com"
      ]
    }

    condition {
      test     = "ArnEquals"
      values   = [aws_cloudwatch_event_rule.log_task_state_change.arn]
      variable = "aws:SourceArn"
    }
  }
}

resource "aws_cloudwatch_event_rule" "alarm_failed_task" {
  name        = "${terraform.workspace}-alarm_failed_task"
  description = "Log ECS Task State Changes (${terraform.workspace})"

  event_pattern = jsonencode(
    {
      "source": ["aws.ecs"],
      "detail-type": ["ECS Task State Change"],
      "detail": {
        "clusterArn": [aws_ecs_cluster.dbt_cluster.arn],
        "lastStatus": ["STOPPED"],
        "containers": {
          "name": ["python"],
            "exitCode": [ { "anything-but": [0] } ]
        },
        "overrides": {
          "containerOverrides": {
            "name": ["python"],
            "environment": {
                "name": ["DBT_TARGET"],
                # prod DBT target actually means "all dataset", regardless of the environment
                "value": ["prod"]
            }
          }
        }
      }
    }
  )
}

resource "aws_cloudwatch_event_target" "alarm_failed_task" {
  rule      = aws_cloudwatch_event_rule.alarm_failed_task.name
  arn       = aws_sqs_queue.alarm_failed_task.arn
}

resource "aws_sqs_queue" "alarm_failed_task" {
  name = "${terraform.workspace}-alarm_failed_task"

  # 14 days (maximum)
  message_retention_seconds = 14 * 24 * 60 * 60
  fifo_queue = false
  sqs_managed_sse_enabled = true
}

resource "aws_sqs_queue_policy" "alarm_failed_task" {
  policy = data.aws_iam_policy_document.alarm_failed_task.json
  queue_url = aws_sqs_queue.alarm_failed_task.id
}

data "aws_iam_policy_document" "alarm_failed_task" {
  statement {
    effect = "Allow"
    actions = [
      "sqs:SendMessage"
    ]

    resources = [
      aws_sqs_queue.alarm_failed_task.arn
    ]

    principals {
      type = "Service"
      identifiers = [
        "events.amazonaws.com"
      ]
    }

    condition {
      test     = "ArnEquals"
      values   = [aws_cloudwatch_event_rule.alarm_failed_task.arn]
      variable = "aws:SourceArn"
    }
  }
}
