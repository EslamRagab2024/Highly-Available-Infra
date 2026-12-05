output "address" {
  value       = aws_elasticache_replication_group.this.primary_endpoint_address
  description = "Always points at the current primary, also after a failover"
}
