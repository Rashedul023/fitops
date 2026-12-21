# shellcheck shell=bash disable=SC2034
# Shared by the ci/*.sh scripts (sourced, not run).

# Every image the pipeline knows, and where its Dockerfile is
ALL_IMAGES="member-service membership-service class-service notification-service frontend generator exporter"

context_of() {
  case "$1" in
    frontend)  echo frontend ;;
    generator) echo tools/generator ;;
    exporter)  echo tools/exporter ;;
    member-service|membership-service|class-service|notification-service) echo "services/$1" ;;
    *) echo "unknown image: $1 (known: $ALL_IMAGES)" >&2; return 1 ;;
  esac
}

# Image tag = the commit being built, 7 characters (same as scripts/push-images.sh)
TAG=$(git rev-parse --short=7 HEAD)
LOCAL_REPO=fitops-ci          # local name before the push: fitops-ci/<image>:<TAG>
mkdir -p reports

# Where each image reports its version over HTTP, through the frontend's nginx (DR-25).
version_path() {
  case "$1" in
    member-service)       echo /api/version/member ;;
    membership-service)   echo /api/version/membership ;;
    class-service)        echo /api/version/class ;;
    notification-service) echo /api/version/notification ;;
    frontend)             echo /version.json ;;
    *)                    echo "" ;;            # generator: a CronJob, no HTTP endpoint
  esac
}

# wait_for_version <base-url> <image> <tag> [max-seconds]
# Ready when the image answers with <tag> 6 times in a row (so every pod behind the Service has it).
wait_for_version() {
  local base=$1 img=$2 want=$3 max=${4:-600} path got="" streak=0 start=$SECONDS
  path=$(version_path "$img")
  if [ -z "$path" ]; then echo "   $img: no HTTP version endpoint, skipped"; return 0; fi
  while [ $((SECONDS - start)) -lt "$max" ]; do
    got=$(curl -s --max-time 5 "$base$path" | sed -n 's/.*"version":"\([^"]*\)".*/\1/p')
    if [ "$got" = "$want" ]; then
      streak=$((streak + 1))
      if [ "$streak" -ge 6 ]; then echo "   $img: $base$path -> $want (6 times in a row)"; return 0; fi
    else
      streak=0
    fi
    sleep 5
  done
  echo "   $img: $base$path still not $want after ${max}s (last answer: ${got:-none})"
  return 1
}
