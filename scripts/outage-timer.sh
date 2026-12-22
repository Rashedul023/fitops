#!/usr/bin/env bash
# Measures how long PROD is down during a failure drill (#660690). Run it on the laptop BEFORE
# breaking something; it checks the URL every second and prints each change:
#   DOWN at 17:46:03 (HTTP 502)  ...  UP at 17:46:41 after 38 s down
# Stop it with Ctrl+C or let it end after N seconds; the summary is the drill's recovery time.
#   bash scripts/outage-timer.sh [seconds] [url]        (default 600 s, PROD URL from prod-url.sh)
#   API_PATH=/api/plans bash scripts/outage-timer.sh    (another route)
set -uo pipefail
dur=${1:-600}
url=${2:-$(bash "$(dirname "$0")/prod-url.sh")}
path=${API_PATH:-/api/classes/sessions}
end=$((SECONDS + dur)); state=up; down_at=0; total=0; outages=0; longest=0; ok=0; fail=0
summary() {
  [ "$state" = down ] && echo "$(date +%T) still DOWN after $((SECONDS - down_at)) s"
  echo "$(date '+%F %T') checks=$((ok + fail)) ok=$ok failed=$fail outages=$outages longest=${longest}s total_down=${total}s"
  exit 0
}
trap summary INT TERM
echo "$(date '+%F %T') watching $url$path every 1 s for ${dur}s (Ctrl+C to stop)"
while [ "$SECONDS" -lt "$end" ]; do
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 "$url$path")
  if [ "$code" = 200 ]; then
    ok=$((ok + 1))
    if [ "$state" = down ]; then
      d=$((SECONDS - down_at)); total=$((total + d)); [ "$d" -gt "$longest" ] && longest=$d
      echo "$(date +%T) UP after ${d} s down"; state=up
    fi
  else
    fail=$((fail + 1))
    if [ "$state" = up ]; then echo "$(date +%T) DOWN (HTTP $code)"; state=down; down_at=$SECONDS; outages=$((outages + 1)); fi
  fi
  sleep 1
done
summary
