output "dbt_task_role_arn" {
  value = aws_iam_role.dbt_task_role.arn
}

output "dbt_execution_role_arn" {
  value = aws_iam_role.dbt_execution_role.arn
}

output "dbt_failure_sqs_queue_name" {
  value = aws_sqs_queue.alarm_failed_task.name
}

output "image" {
  value = var.image
}
