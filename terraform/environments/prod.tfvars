# The highly available environment from docs/architecture.drawio.
region               = "us-east-1"
vpc_cidr             = "10.1.0.0/16"
public_subnet_cidrs  = ["10.1.1.0/24", "10.1.2.0/24"]
private_subnet_cidrs = ["10.1.10.0/24", "10.1.20.0/24"]

nat_count            = 2
app_min_size         = 2
app_desired_capacity = 2
app_max_size         = 3 # the limit for the load test
app_cpu_target       = 50
db_multi_az          = true
redis_num_nodes      = 2
enable_monitoring    = true

# Not set here: admin_cidrs (TF_VAR_admin_cidrs), db_password (TF_VAR_db_password), app_image.
