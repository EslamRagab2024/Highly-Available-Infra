variable "region" {
  type        = string
  description = "AWS region of this environment (dev: us-east-1, prod: eu-central-1)"
}

variable "project_name" {
  type    = string
  default = "secure-infra"
}

# ---- network ----
variable "vpc_cidr" {
  type = string
}

variable "public_subnet_cidrs" {
  type        = list(string)
  description = "One per AZ"
}

variable "private_subnet_cidrs" {
  type        = list(string)
  description = "One per AZ"
}

variable "nat_count" {
  type        = number
  default     = 1
  description = "NAT instances: 1 (dev) or one per AZ (prod)"
}

variable "admin_cidrs" {
  type        = list(string)
  description = "CIDRs allowed to SSH into the bastion. Pass with TF_VAR_admin_cidrs='[\"1.2.3.4/32\"]'"
}

# ---- compute ----
variable "instance_type" {
  type        = string
  default     = "t3.micro"
  description = "Bastion and NAT instances"
}

variable "monitoring_instance_type" {
  type    = string
  default = "t3.small"
}

variable "enable_monitoring" {
  type    = bool
  default = true
}

# ---- application ----
variable "app_image" {
  type        = string
  description = "Docker image of the application, for example youruser/ha-demo-app:12"
}

variable "app_port" {
  type    = number
  default = 3000
}

variable "app_instance_type" {
  type    = string
  default = "t3.micro"
}

variable "app_min_size" {
  type = number
}

variable "app_max_size" {
  type        = number
  description = "Hard limit of the scale-out"
}

variable "app_desired_capacity" {
  type = number
}

variable "app_cpu_target" {
  type    = number
  default = 50
}

# ---- data ----
variable "db_name" {
  type    = string
  default = "appdb"
}

variable "db_user" {
  type    = string
  default = "dbuser"
}

variable "db_password" {
  type        = string
  sensitive   = true
  description = "Pass with TF_VAR_db_password. RDS rejects / @ \" and spaces."
}

variable "db_multi_az" {
  type    = bool
  default = false
}

variable "redis_num_nodes" {
  type        = number
  default     = 1
  description = "1 = single node, 2 = primary + replica with automatic failover"
}
