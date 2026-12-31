#!/usr/bin/env bash
set -e  # if fail exit 

# 1. recieve input
ENV_NAME=$1
ACTION=$2

# sure user send input
if [ -z "$ENV_NAME" ] || [ -z "$ACTION" ]; then
  echo "Usage: ./terraform-env.sh <dev|prod> <plan|apply|destroy|output>"
  exit 1
fi

# remove first && second input
shift 2


cd "$(dirname "$0")/../terraform"

VAR_FILE="environments/${ENV_NAME}.tfvars"

## sure file env exist
if [ ! -f "$VAR_FILE" ]; then
  echo "Error: File $VAR_FILE does not exist!"
  exit 1
fi


if [ -z "$TF_STATE_BUCKET" ]; then
  echo "Error: Please set TF_STATE_BUCKET environment variable first."
  exit 1
fi

#  seleect region
if [ "$ENV_NAME" == "dev" ]; then
  export AWS_DEFAULT_REGION="us-east-1"
elif [ "$ENV_NAME" == "prod" ]; then
  export AWS_DEFAULT_REGION="eu-central-1"
else
  echo "Error: Unknown environment $ENV_NAME"
  exit 1
fi

# 4. select Workspace
echo "--- Initializing Terraform ---"
terraform init -input=false \
  -backend-config="bucket=$TF_STATE_BUCKET" \
  -backend-config="region=us-east-1"

echo "--- Selecting Workspace: $ENV_NAME ---"
terraform workspace select -or-create "$ENV_NAME"

# 
if [ "$ACTION" == "plan" ]; then
  terraform plan -input=false -var-file="$VAR_FILE" "$@"

elif [ "$ACTION" == "apply" ]; then
  terraform apply -input=false -auto-approve -var-file="$VAR_FILE" "$@"

elif [ "$ACTION" == "destroy" ]; then
  terraform destroy -input=false -auto-approve -var-file="$VAR_FILE" "$@"

elif [ "$ACTION" == "output" ]; then
  terraform output -raw "$@"

else
  echo "Error: Unknown action '$ACTION'"
  exit 1
fi
