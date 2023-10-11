output "secret_name" {
  value = var.secret_name
}

output "secret_arn" {
  value = aws_secretsmanager_secret.secret.arn
}
