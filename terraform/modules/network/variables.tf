variable "name_prefix" {
  type        = string
  description = "Prefix used in resource names, e.g. secure-infra-dev"
}

variable "vpc_cidr" {
  type        = string
  description = "CIDR block of the VPC"
}

variable "availability_zones" {
  type        = list(string)
  description = "AZs used by the subnets (one per subnet CIDR)"
}

variable "public_subnet_cidrs" {
  type        = list(string)
  description = "CIDR blocks of the public subnets"
}

variable "private_subnet_cidrs" {
  type        = list(string)
  description = "CIDR blocks of the private subnets"
}
