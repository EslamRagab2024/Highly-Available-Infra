#!/usr/bin/env bash
set -euo pipefail

env_name="${1:-}"
if [[ "$env_name" != "dev" && "$env_name" != "prod" ]]; then
  echo "Usage: $0 <dev|prod>" >&2
  exit 1
fi

# pathes
script_dir="$(cd "$(dirname "$0")" && pwd)"
project_root="$(cd "$script_dir/.." && pwd)"
tfvars_file="$project_root/terraform/environments/${env_name}.tfvars"

# read region 
region="$(grep -E '^region[[:space:]]*=' "$tfvars_file" | head -n 1 | cut -d'"' -f2)"
if [[ -z "$region" ]]; then
  echo "Error: Could not find region in $tfvars_file" >&2
  exit 1
fi
export AWS_DEFAULT_REGION="$region"

project_prefix="${PROJECT_NAME:-secure-infra}"
asg_name="${project_prefix}-${env_name}-app-asg"

# config waiting
max_attempts=80
sleep_seconds=15

echo "Waiting for ASG '$asg_name' refresh in '$region'..."

for ((attempt=1; attempt<=max_attempts; attempt++)); do
  status="$(aws autoscaling describe-instance-refreshes \
    --auto-scaling-group-name "$asg_name" \
    --max-records 1 \
    --query 'InstanceRefreshes[0].Status' \
    --output text)"

  echo "[$attempt/$max_attempts] status: $status"

  if [[ "$status" == "Successful" || "$status" == "None" ]]; then
    echo "Instance refresh finished successfully."
    exit 0
  fi

  if [[ "$status" == "Failed" || "$status" == "Cancelled" || "$status" == "RollbackSuccessful" || "$status" == "RollbackFailed" ]]; then
    echo "Instance refresh did not succeed ($status)." >&2
    exit 1
  fi

  sleep "$sleep_seconds"
done

echo "Timed out waiting for instance refresh after $((max_attempts * sleep_seconds)) seconds." >&2
exit 1
#==================================
##!/usr/bin/env bash
# # Waits for the rolling instance refresh that follows a new app image, and fails if it does not succeed.
# #  scripts/wait-instance-refresh.sh <dev|prod>
# set -euo pipefail

# ENV_NAME="${1:?usage: wait-instance-refresh.sh <dev|prod>}"
# ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# AWS_DEFAULT_REGION="$(awk -F'"' '/^region[[:space:]]*=/{print $2; exit}' "$ROOT/terraform/environments/${ENV_NAME}.tfvars")"
# export AWS_DEFAULT_REGION
# ASG="${PROJECT_NAME:-secure-infra}-${ENV_NAME}-app-asg"

# for _ in $(seq 1 80); do   # up to ~20 minutes
#   STATUS="$(aws autoscaling describe-instance-refreshes --auto-scaling-group-name "$ASG" \
#             --max-records 1 --query 'InstanceRefreshes[0].Status' --output text)"
#   echo "instance refresh: ${STATUS}"
#   case "$STATUS" in
#     Successful|None) exit 0 ;;
#     Failed|Cancelled|RollbackSuccessful|RollbackFailed) exit 1 ;;
#   esac
#   sleep 15
# done
# echo "Timed out waiting for the instance refresh" >&2
# exit 1
#===================================================================================================

