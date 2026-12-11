#!/usr/bin/env bash
# Waits until FitOps answers on the PROD URL and prints how long it took (rebuild timing, #660653).
# Usage:  bash scripts/wait-prod.sh [max-minutes]   (default 30)
# Ready = the page gives 200 AND an API call through nginx gives anything but 5xx
# (502/503/504 means nginx is up but the service behind it is not). API_PATH can be changed.
set -uo pipefail
API_PATH=${API_PATH:-/api/classes/sessions}   # a real API route (served by class-service)
max=$(( ${1:-30} * 60 )); start=$(date +%s)
echo "$(date '+%F %T') waiting for PROD..."
while :; do
  now=$(date +%s); took=$(( now - start ))
  url=$(bash "$(dirname "$0")/prod-url.sh" 2>/dev/null) || url=""
  if [ -n "$url" ]; then
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$url/" || true)
    api=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$url$API_PATH" || true)
    echo "$(date '+%T') +$((took/60))m$((took%60))s  $url  web=$code api=$api"
    if [ "$code" = 200 ] && [[ "$api" =~ ^[234][0-9][0-9]$ ]]; then
      echo "PROD READY after $((took/60))m $((took%60))s  ($url)"; exit 0
    fi
  else
    echo "$(date '+%T') +$((took/60))m$((took%60))s  server not running yet"
  fi
  [ "$took" -lt "$max" ] || { echo "gave up after $((max/60)) min"; exit 1; }
  sleep 20
done
