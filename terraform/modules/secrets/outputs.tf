output "db_password_parameter_name" {
  value = aws_ssm_parameter.db_password.name
}

output "db_password_parameter_arn" {
  value = aws_ssm_parameter.db_password.arn
}
