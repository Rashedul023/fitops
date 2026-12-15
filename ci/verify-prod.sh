#!/usr/bin/env bash
# main only, after approval and "promote.sh prod": finds the PROD server (as role-ci), then waits until
# PROD answers with the new version over its public URL. Flux on PROD picks up the commit within ~1-2 min.
#   bash ci/verify-prod.sh member-service frontend ...
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
source ci/lib.sh
source ci/aws-role.sh
assume_ci_role

ip=$(aws ec2 describe-instances --region "${AWS_REGION:-ap-south-1}" \
  --filters "Name=tag:Owner,Values=trainee-30251" "Name=tag:Project,Values=fitops" \
            "Name=instance-state-name,Values=running" \
  --query 'Reservations[].Instances[].PublicIpAddress' --output text | awk '{print $1}')
if [ -z "$ip" ] || [ "$ip" = None ]; then
  echo "The PROD server is not running (it runs 07:45-19:30 on working days)."; exit 1
fi
URL="http://$ip"
echo "== PROD at $URL: waiting for $TAG"

max=900                                     # the first image also waits for Flux
for img in "$@"; do
  wait_for_version "$URL" "$img" "$TAG" "$max"
  max=300
done
echo "PROD verified: $TAG ($*) at $URL" | tee reports/verify-prod.txt
