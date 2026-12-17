#!/usr/bin/env bash
# Opens a PROD monitoring UI on this laptop through SSM port forwarding (#660672).
# No port is opened on the server: the UIs are NodePorts that the security group blocks;
# the SSM agent on the server connects to them from inside, and the tunnel runs over SSM.
#
#   bash scripts/prod-ui.sh grafana         -> http://localhost:3000   (user admin)
#   bash scripts/prod-ui.sh prometheus      -> http://localhost:9090
#   bash scripts/prod-ui.sh alertmanager    -> http://localhost:9093
#   MODE=local bash scripts/prod-ui.sh ...  fallback document (forwards to the server's localhost)
#
# Leave the window open while you use the page; Ctrl+C closes the tunnel.
# Needs: AWS profile fitops and the Session Manager plugin (same as scripts/prod-shell.sh).
set -euo pipefail
export MSYS_NO_PATHCONV=1
REGION=ap-south-1

case "${1:-grafana}" in
  grafana)      remote=30300; local_port=3000 ;;
  prometheus)   remote=30090; local_port=9090 ;;
  alertmanager) remote=30903; local_port=9093 ;;
  *) echo "usage: $0 grafana|prometheus|alertmanager" >&2; exit 1 ;;
esac

out=$(aws ec2 describe-instances --region "$REGION" \
  --filters "Name=tag:Name,Values=trainee-30251-fitops-ec2-app-01" "Name=instance-state-name,Values=running" \
  --query 'Reservations[0].Instances[0].[InstanceId,PrivateIpAddress]' --output text | tr -d '\r')
read -r id ip <<<"$out"
[ -n "${id:-}" ] && [ "$id" != "None" ] || { echo "PROD server is not running" >&2; exit 1; }

echo "Tunnel to ${1:-grafana} on $id -> open http://localhost:$local_port  (Ctrl+C to stop)"
if [ "${MODE:-remote}" = local ]; then
  aws ssm start-session --region "$REGION" --target "$id" \
    --document-name AWS-StartPortForwardingSession \
    --parameters "{\"portNumber\":[\"$remote\"],\"localPortNumber\":[\"$local_port\"]}"
else
  aws ssm start-session --region "$REGION" --target "$id" \
    --document-name AWS-StartPortForwardingSessionToRemoteHost \
    --parameters "{\"host\":[\"$ip\"],\"portNumber\":[\"$remote\"],\"localPortNumber\":[\"$local_port\"]}"
fi
