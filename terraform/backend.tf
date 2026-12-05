# Remote state in the S3 bucket created by ../bootstrap.
# Each workspace (dev, prod) gets its own state object: env:/<workspace>/secure-infra/terraform.tfstate
# Every change to that object triggers the notifier Lambda (email through SES).
#
# The bucket name is not hard-coded; pass it at init time:
#   terraform init -backend-config="bucket=<bucket>" -backend-config="region=<bootstrap region>"
terraform {
  backend "s3" {
    key          = "secure-infra/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}
