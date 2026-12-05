# Small and cheap: the same modules with the HA switches off.
region               = "us-east-1"
vpc_cidr             = "10.0.0.0/16"
public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24"]
private_subnet_cidrs = ["10.0.10.0/24", "10.0.20.0/24"]

nat_count            = 1
app_min_size         = 1
app_desired_capacity = 1
app_max_size         = 2
db_multi_az          = false
redis_num_nodes      = 1
enable_monitoring    = false

# Not set here: admin_cidrs (TF_VAR_admin_cidrs), db_password (TF_VAR_db_password), app_image.
