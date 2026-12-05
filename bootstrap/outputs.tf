output "state_bucket" {
  value = aws_s3_bucket.state.bucket
}

output "backend_init_command" {
  description = "Run this in ../terraform"
  value       = "terraform init -backend-config=\"bucket=${aws_s3_bucket.state.bucket}\" -backend-config=\"region=${var.region}\""
}
