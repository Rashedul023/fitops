#!/usr/bin/env bash
# Shows that the PROD server was stopped and started by the schedules (#660656 evidence):
#   1. the schedules and whether they are on
#   2. the last StopInstances / StartInstances calls on MY server from CloudTrail, and who made them
#   3. the server's current state
# Run from the repo root in Git Bash:  export AWS_PROFILE=fitops;  bash scripts/schedule-history.sh
set -euo pipefail
export MSYS_NO_PATHCONV=1
REGION=ap-south-1
GROUP=trainee-30251-fitops-schedules

echo "== Schedules"
aws scheduler list-schedules --region "$REGION" --group-name "$GROUP" \
  --query 'Schedules[].[Name,State]' --output table
for s in stop start; do
  aws scheduler get-schedule --region "$REGION" --group-name "$GROUP" \
    --name "trainee-30251-fitops-schedule-$s" \
    --query '[Name,ScheduleExpression,ScheduleExpressionTimezone,State]' --output text
done

echo
ID=$(aws ec2 describe-instances --region "$REGION" \
  --filters "Name=tag:Name,Values=trainee-30251-fitops-ec2-app-01" \
  --query 'Reservations[-1].Instances[0].InstanceId' --output text)

echo "== Last stop/start calls on $ID (CloudTrail, newest first, only MY server)"
aws cloudtrail lookup-events --region "$REGION" --max-results 50 \
  --lookup-attributes AttributeKey=ResourceName,AttributeValue="$ID" \
  --query "Events[?EventName=='StopInstances' || EventName=='StartInstances'].[EventTime,EventName,Username]" \
  --output table || echo "  (cannot read CloudTrail)"
echo "Username: a scheduler session id = done by the schedule; your email = done by hand."
echo "CloudTrail can take up to 15 min to show a new event."

echo
echo "== Server now"
aws ec2 describe-instances --region "$REGION" \
  --filters "Name=tag:Name,Values=trainee-30251-fitops-ec2-app-01" \
  --query 'Reservations[].Instances[].[InstanceId,State.Name,StateTransitionReason]' --output table
