output "alb_dns_name" {
  value       = module.alb.dns_name
  description = "Public URL of the application"
}

output "bastion_public_ip" {
  value       = module.compute.bastion_public_ip
  description = "SSH entry point"
}

output "asg_name" {
  value = module.app.asg_name
}

output "rds_endpoint" {
  value       = module.database.endpoint
  description = "Private endpoint of the PostgreSQL database"
}

output "redis_endpoint" {
  value       = module.cache.address
  description = "Private primary endpoint of Redis"
}

output "monitoring_private_ip" {
  value = local.monitoring_private_ip
}

output "ssh_key_path" {
  value = module.compute.private_key_path
}

output "grafana_tunnel_command" {
  description = "Run it with eval, then open http://localhost:3000 (Prometheus 9090, Alertmanager 9093)"
  value = local.monitoring_private_ip == null ? null : join(" ", [
    "ssh -i ${module.compute.private_key_path}",
    "-o 'ProxyCommand=ssh -W %h:%p -i ${module.compute.private_key_path} ec2-user@${module.compute.bastion_public_ip}'",
    "-L 3000:127.0.0.1:3000 -L 9090:127.0.0.1:9090 -L 9093:127.0.0.1:9093",
    "ec2-user@${local.monitoring_private_ip}",
  ])
}
