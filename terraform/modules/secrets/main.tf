# The app reads its database password from here at startup (via its IAM role),
# so the password never appears in user_data or in the launch template.
resource "aws_ssm_parameter" "db_password" {
  name  = "/${var.name_prefix}/db_password"
  type  = "SecureString"
  value = var.db_password

  tags = { Name = "${var.name_prefix}-db-password" }
}
