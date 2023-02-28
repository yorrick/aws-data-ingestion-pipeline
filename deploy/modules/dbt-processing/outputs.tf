output "dbt_task_role_arn" {
  value = aws_iam_role.dbt_task_role.arn
}

output "dbt_execution_role_arn" {
  value = aws_iam_role.dbt_execution_role.arn
}
