variable "name_prefix" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "security_group_id" {
  type = string
}

variable "node_type" {
  type    = string
  default = "cache.t3.micro"
}

variable "parameter_group_name" {
  type    = string
  default = "default.redis7"
}

variable "num_nodes" {
  type        = number
  default     = 1
  description = "1 = single node (dev). 2 or more = primary + replicas in different AZs with automatic failover (prod)"
}
