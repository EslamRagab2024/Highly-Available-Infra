variable "name_prefix" {
  type = string
}

variable "ami_id" {
  type = string
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "public_subnet_id" {
  type        = string
  description = "Subnet of the bastion host"
}

variable "bastion_sg_id" {
  type = string
}

variable "key_output_dir" {
  type        = string
  description = "Directory where the generated .pem file is written"
}
