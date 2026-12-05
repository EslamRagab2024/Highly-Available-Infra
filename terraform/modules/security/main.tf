# All rules are standalone resources so the groups can reference each other
# without creating dependency cycles.

resource "aws_security_group" "alb" {
  name        = "${var.name_prefix}-alb-sg"
  description = "Public HTTP into the ALB"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.name_prefix}-alb-sg" }
}

resource "aws_security_group" "bastion" {
  name        = "${var.name_prefix}-bastion-sg"
  description = "SSH into the bastion from the admin CIDRs only"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.name_prefix}-bastion-sg" }
}

resource "aws_security_group" "app" {
  name        = "${var.name_prefix}-app-sg"
  description = "App server: traffic from the ALB and SSH from the bastion"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.name_prefix}-app-sg" }
}

resource "aws_security_group" "monitoring" {
  name        = "${var.name_prefix}-monitoring-sg"
  description = "Monitoring server: SSH from the bastion only"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.name_prefix}-monitoring-sg" }
}

resource "aws_security_group" "rds" {
  name        = "${var.name_prefix}-rds-sg"
  description = "PostgreSQL from the app server only"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.name_prefix}-rds-sg" }
}

resource "aws_security_group" "redis" {
  name        = "${var.name_prefix}-redis-sg"
  description = "Redis from the app server only"
  vpc_id      = var.vpc_id
  tags        = { Name = "${var.name_prefix}-redis-sg" }
}

# ---- ALB ----
resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP from anywhere"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

# ---- Bastion ----
resource "aws_vpc_security_group_ingress_rule" "bastion_ssh" {
  for_each          = toset(var.admin_cidrs)
  security_group_id = aws_security_group.bastion.id
  description       = "SSH from admin CIDR"
  cidr_ipv4         = each.value
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "bastion_node_exporter" {
  security_group_id            = aws_security_group.bastion.id
  description                  = "node_exporter scraped by Prometheus"
  referenced_security_group_id = aws_security_group.monitoring.id
  from_port                    = 9100
  to_port                      = 9100
  ip_protocol                  = "tcp"
}

# ---- App ----
resource "aws_vpc_security_group_ingress_rule" "app_ssh" {
  security_group_id            = aws_security_group.app.id
  description                  = "SSH from the bastion"
  referenced_security_group_id = aws_security_group.bastion.id
  from_port                    = 22
  to_port                      = 22
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "app_from_alb" {
  security_group_id            = aws_security_group.app.id
  description                  = "App port from the ALB"
  referenced_security_group_id = aws_security_group.alb.id
  from_port                    = var.app_port
  to_port                      = var.app_port
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "app_node_exporter" {
  security_group_id            = aws_security_group.app.id
  description                  = "node_exporter scraped by Prometheus"
  referenced_security_group_id = aws_security_group.monitoring.id
  from_port                    = 9100
  to_port                      = 9100
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "app_port_from_monitoring" {
  security_group_id            = aws_security_group.app.id
  description                  = "Blackbox probes and /metrics scraped by Prometheus"
  referenced_security_group_id = aws_security_group.monitoring.id
  from_port                    = var.app_port
  to_port                      = var.app_port
  ip_protocol                  = "tcp"
}

# ---- Monitoring ----
resource "aws_vpc_security_group_ingress_rule" "monitoring_ssh" {
  security_group_id            = aws_security_group.monitoring.id
  description                  = "SSH from the bastion (also used for Grafana/Prometheus tunnels)"
  referenced_security_group_id = aws_security_group.bastion.id
  from_port                    = 22
  to_port                      = 22
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "monitoring_node_exporter_self" {
  security_group_id            = aws_security_group.monitoring.id
  description                  = "Prometheus container scrapes node_exporter on its own host"
  referenced_security_group_id = aws_security_group.monitoring.id
  from_port                    = 9100
  to_port                      = 9100
  ip_protocol                  = "tcp"
}

# ---- Data stores ----
resource "aws_vpc_security_group_ingress_rule" "rds_from_app" {
  security_group_id            = aws_security_group.rds.id
  description                  = "PostgreSQL from the app server"
  referenced_security_group_id = aws_security_group.app.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "redis_from_app" {
  security_group_id            = aws_security_group.redis.id
  description                  = "Redis from the app server"
  referenced_security_group_id = aws_security_group.app.id
  from_port                    = 6379
  to_port                      = 6379
  ip_protocol                  = "tcp"
}

# ---- Egress: allow all outbound for every group ----
locals {
  all_groups = {
    alb        = aws_security_group.alb.id
    bastion    = aws_security_group.bastion.id
    app        = aws_security_group.app.id
    monitoring = aws_security_group.monitoring.id
    rds        = aws_security_group.rds.id
    redis      = aws_security_group.redis.id
  }
}

resource "aws_vpc_security_group_egress_rule" "all" {
  for_each          = local.all_groups
  security_group_id = each.value
  description       = "All outbound"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
