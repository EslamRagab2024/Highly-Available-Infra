data "aws_availability_zones" "available" {
  state = "available"
}

# Red Hat Enterprise Linux 9 (the same owner id works in every region)
data "aws_ami" "rhel9" {
  most_recent = true
  owners      = ["309956199498"]

  filter {
    name   = "name"
    values = ["RHEL-9.*_HVM-*-x86_64-*"]
  }
}

locals {
  env         = terraform.workspace
  name_prefix = "${var.project_name}-${local.env}"
  azs         = slice(data.aws_availability_zones.available.names, 0, length(var.public_subnet_cidrs))
}

module "network" {
  source = "./modules/network"

  name_prefix          = local.name_prefix
  vpc_cidr             = var.vpc_cidr
  availability_zones   = local.azs
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
}

module "security" {
  source = "./modules/security"

  name_prefix = local.name_prefix
  vpc_id      = module.network.vpc_id
  admin_cidrs = var.admin_cidrs
  app_port    = var.app_port
}

# One NAT instance per AZ in prod (nat_count = 2), a single one in dev.
module "nat" {
  source = "./modules/nat"
  count  = var.nat_count

  name_prefix   = "${local.name_prefix}-${count.index + 1}"
  vpc_id        = module.network.vpc_id
  vpc_cidr      = module.network.vpc_cidr
  subnet_id     = module.network.public_subnet_ids[count.index]
  ami_id        = data.aws_ami.rhel9.id
  instance_type = var.instance_type
}

# Each private subnet sends its internet traffic to the NAT in its own AZ
# (or to the only NAT when nat_count = 1).
resource "aws_route" "private_default" {
  count                  = length(var.private_subnet_cidrs)
  route_table_id         = module.network.private_route_table_ids[count.index]
  destination_cidr_block = "0.0.0.0/0"
  network_interface_id   = module.nat[min(count.index, var.nat_count - 1)].network_interface_id
}

module "compute" {
  source = "./modules/compute"

  name_prefix      = local.name_prefix
  ami_id           = data.aws_ami.rhel9.id
  instance_type    = var.instance_type
  public_subnet_id = module.network.public_subnet_ids[0]
  bastion_sg_id    = module.security.bastion_sg_id
  key_output_dir   = "${path.root}/../.keys"
}

# Task item 5: print the bastion public IP with a local-exec provisioner.
resource "terraform_data" "print_bastion_ip" {
  triggers_replace = module.compute.bastion_public_ip

  provisioner "local-exec" {
    command = "echo 'Bastion public IP: ${module.compute.bastion_public_ip}'"
  }
}

module "alb" {
  source = "./modules/alb"

  name_prefix       = local.name_prefix
  vpc_id            = module.network.vpc_id
  public_subnet_ids = module.network.public_subnet_ids
  security_group_id = module.security.alb_sg_id
  app_port          = var.app_port
}

module "database" {
  source = "./modules/database"

  name_prefix        = local.name_prefix
  private_subnet_ids = module.network.private_subnet_ids
  security_group_id  = module.security.rds_sg_id
  db_name            = var.db_name
  db_user            = var.db_user
  db_password        = var.db_password
  multi_az           = var.db_multi_az
}

module "cache" {
  source = "./modules/cache"

  name_prefix        = local.name_prefix
  private_subnet_ids = module.network.private_subnet_ids
  security_group_id  = module.security.redis_sg_id
  num_nodes          = var.redis_num_nodes
}

module "secrets" {
  source = "./modules/secrets"

  name_prefix = local.name_prefix
  db_password = var.db_password
}

module "app" {
  source = "./modules/app_asg"

  # Instances need the NAT route to download Docker and the image when they boot.
  depends_on = [aws_route.private_default]

  name_prefix                = local.name_prefix
  environment                = local.env
  region                     = var.region
  ami_id                     = data.aws_ami.rhel9.id
  instance_type              = var.app_instance_type
  key_name                   = module.compute.key_name
  security_group_id          = module.security.app_sg_id
  private_subnet_ids         = module.network.private_subnet_ids
  target_group_arn           = module.alb.target_group_arn
  min_size                   = var.app_min_size
  max_size                   = var.app_max_size
  desired_capacity           = var.app_desired_capacity
  cpu_target                 = var.app_cpu_target
  app_image                  = var.app_image
  app_port                   = var.app_port
  db_host                    = module.database.address
  db_name                    = var.db_name
  db_user                    = var.db_user
  redis_host                 = module.cache.address
  db_password_parameter_name = module.secrets.db_password_parameter_name
  ssm_parameter_arns         = [module.secrets.db_password_parameter_arn]
}

# In the second private subnet (AZ-b) so one AZ failing does not take out the monitoring too.
module "monitoring" {
  source = "./modules/monitoring"
  count  = var.enable_monitoring ? 1 : 0

  name_prefix       = local.name_prefix
  ami_id            = data.aws_ami.rhel9.id
  instance_type     = var.monitoring_instance_type
  subnet_id         = module.network.private_subnet_ids[length(module.network.private_subnet_ids) - 1]
  security_group_id = module.security.monitoring_sg_id
  key_name          = module.compute.key_name
}
