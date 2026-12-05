variable "name_prefix" {
  type = string
}

variable "environment" {
  type = string
}

variable "region" {
  type = string
}

variable "ami_id" {
  type = string
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "key_name" {
  type = string
}

variable "security_group_id" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "target_group_arn" {
  type = string
}

variable "min_size" {
  type = number
}

variable "max_size" {
  type        = number
  description = "Upper limit of the scale-out; keeps a load test from running away"
}

variable "desired_capacity" {
  type = number
}

variable "cpu_target" {
  type        = number
  default     = 50
  description = "Average CPU % the group tries to hold"
}

variable "app_image" {
  type        = string
  description = "Docker image, for example youruser/ha-demo-app:12"
}

variable "app_port" {
  type = number
}

variable "db_host" {
  type = string
}

variable "db_name" {
  type = string
}

variable "db_user" {
  type = string
}

variable "redis_host" {
  type = string
}

variable "db_password_parameter_name" {
  type = string
}

variable "ssm_parameter_arns" {
  type = list(string)
}

variable "node_exporter_version" {
  type    = string
  default = "1.8.2"
}
