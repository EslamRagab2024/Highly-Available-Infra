variable "name_prefix" {
  type = string
}

variable "ami_id" {
  type = string
}

variable "instance_type" {
  type        = string
  default     = "t3.small"
  description = "t3.micro (1 GB RAM) is too small for Prometheus + Grafana + Alertmanager"
}

variable "volume_size" {
  type    = number
  default = 20
}

variable "subnet_id" {
  type = string
}

variable "security_group_id" {
  type = string
}

variable "key_name" {
  type = string
}
