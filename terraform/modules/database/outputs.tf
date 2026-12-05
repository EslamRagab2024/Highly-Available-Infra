output "address" {
  value       = aws_db_instance.this.address
  description = "Hostname only (no port)"
}

output "endpoint" {
  value       = aws_db_instance.this.endpoint
  description = "host:port"
}
