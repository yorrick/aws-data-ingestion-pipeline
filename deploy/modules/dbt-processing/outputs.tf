output "dbt_task_role_arn" {
  value = aws_iam_role.dbt_task_role.arn
}

output "dbt_execution_role_arn" {
  value = aws_iam_role.dbt_execution_role.arn
}

output "dbt_failure_log_group_name" {
  value = module.log_ecs_task_state_failures.log_group_name
}

output "image" {
  value = var.image
}

output "dbt_cluster_arn" {
  value = aws_ecs_cluster.dbt_cluster.arn
}

output "task_definition_arn" {
  value = aws_ecs_task_definition.dbt.arn
}
