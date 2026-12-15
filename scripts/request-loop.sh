#!/usr/bin/env bash
# Sends a request to PROD every ~0.2 s for N seconds, counts failures, and prints each time the
# class-service version changes. Proof that a release or rollback never interrupts members (#660670).
#   bash scripts/request-loop.sh [seconds] [url]        (default 300 s, PROD URL from prod-url.sh)
#   API_PATH=/api/plans bash scripts/request-loop.sh    (another route)
set -uo pipefail
dur=${1:-300}
url=${2:-$(bash "$(dirname "$0")/prod-url.sh")}
path=${API_PATH:-/api/classes/sessions}
ok=0; fail=0; last=""; n=0; end=$((SECONDS + dur))
echo "$(date '+%F %T') loop: GET $url$path for ${dur}s"
while [ "$SECONDS" -lt "$end" ]; do
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$url$path")
  if [ "$code" = 200 ]; then ok=$((ok + 1)); else fail=$((fail + 1)); echo "$(date +%T) FAILED: HTTP $code"; fi
  n=$((n + 1))
  if [ $((n % 5)) -eq 0 ]; then
    v=$(curl -s --max-time 5 "$url/api/version/class" | sed -n 's/.*"version":"\([^"]*\)".*/\1/p')
    if [ -n "$v" ] && [ "$v" != "$last" ]; then echo "$(date +%T) class-service answers: $v"; last=$v; fi
  fi
  sleep 0.2
done
echo "$(date '+%F %T') requests=$((ok + fail)) ok=$ok failed=$fail"
[ "$fail" -eq 0 ]
