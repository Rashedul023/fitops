#!/usr/bin/env bash
# Opens a shell on the PROD server through SSM Session Manager (no SSH, no port 22).
# Needs the Session Manager plugin for the AWS CLI on Windows.
set -euo pipefail
id=$(aws ec2 describe-instances --region ap-south-1 \
  --filters "Name=tag:Name,Values=trainee-30251-fitops-ec2-app-01" "Name=instance-state-name,Values=running" \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)
[ "$id" != "None" ] || { echo "PROD server is not running"; exit 1; }
echo "Session to $id (type exit to leave)"
aws ssm start-session --region ap-south-1 --target "$id"
