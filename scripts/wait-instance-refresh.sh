#!/usr/bin/env bash
# Waits for the rolling instance refresh that follows a new app image, and fails if it does not succeed.
#   scripts/wait-instance-refresh.sh <dev|prod>
set -euo pipefail

ENV_NAME="${1:?usage: wait-instance-refresh.sh <dev|prod>}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
AWS_DEFAULT_REGION="$(awk -F'"' '/^region[[:space:]]*=/{print $2; exit}' "$ROOT/terraform/environments/${ENV_NAME}.tfvars")"
export AWS_DEFAULT_REGION
ASG="${PROJECT_NAME:-secure-infra}-${ENV_NAME}-app-asg"

for _ in $(seq 1 80); do   # up to ~20 minutes
  STATUS="$(aws autoscaling describe-instance-refreshes --auto-scaling-group-name "$ASG" \
            --max-records 1 --query 'InstanceRefreshes[0].Status' --output text)"
  echo "instance refresh: ${STATUS}"
  case "$STATUS" in
    Successful|None) exit 0 ;;
    Failed|Cancelled|RollbackSuccessful|RollbackFailed) exit 1 ;;
  esac
  sleep 15
done
echo "Timed out waiting for the instance refresh" >&2
exit 1
