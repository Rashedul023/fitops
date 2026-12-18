#!/usr/bin/env bash
# Install (if missing) and configure the CloudWatch agent on the PROD host (#660678, runbook 4.16).
# Run as root ON THE SERVER, once after a new server is built:
#   laptop: bash scripts/prod-shell.sh  ->  sudo -i  ->  paste this file into: bash -s  (Ctrl+D)
# The academy boundary does not allow SSM associations, and user-data must not change (DR-22),
# so this one step is manual. The agent then starts by itself on every boot (systemd).
# Its settings come from the SSM parameter that Terraform writes (observability.tf).
set -euo pipefail
REGION=ap-south-1
PARAM=/trainee-30251/fitops/cloudwatch-agent-config
CTL=/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl

if [ ! -x "$CTL" ]; then
  arch=$(dpkg --print-architecture)                       # amd64 on t3a
  url="https://amazoncloudwatch-agent-${REGION}.s3.${REGION}.amazonaws.com/ubuntu/${arch}/latest/amazon-cloudwatch-agent.deb"
  echo "installing the agent from $url"
  curl -fsSLo /tmp/amazon-cloudwatch-agent.deb "$url"
  dpkg -i -E /tmp/amazon-cloudwatch-agent.deb
  rm -f /tmp/amazon-cloudwatch-agent.deb
else
  echo "agent already installed: $($CTL -a status | grep -o '"version": "[^"]*"')"
fi

# load the settings from Parameter Store (node role: ReadOwnParameters), enable and (re)start
"$CTL" -a fetch-config -m ec2 -s -c "ssm:${PARAM}"
systemctl is-enabled amazon-cloudwatch-agent
"$CTL" -a status
