#!/usr/bin/env bash
# Prints the PROD URL. The public IP changes at every stop/start (no Elastic IP by rule).
set -euo pipefail
ip=$(aws ec2 describe-instances --region ap-south-1 \
  --filters "Name=tag:Name,Values=trainee-30251-fitops-ec2-app-01" "Name=instance-state-name,Values=running" \
  --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
[ "$ip" != "None" ] || { echo "PROD server is not running"; exit 1; }
echo "http://$ip"
