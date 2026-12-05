variable "name_prefix" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "admin_cidrs" {
  type        = list(string)
  description = "CIDR blocks allowed to SSH into the bastion, e.g. [\"203.0.113.10/32\"]"
}

variable "app_port" {
  type        = number
  description = "Port the application listens on"
}
