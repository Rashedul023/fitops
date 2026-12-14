# shellcheck shell=bash disable=SC2034
# Shared by the ci/*.sh scripts (sourced, not run).

# Every image the pipeline knows, and where its Dockerfile is
ALL_IMAGES="member-service membership-service class-service notification-service frontend generator"

context_of() {
  case "$1" in
    frontend)  echo frontend ;;
    generator) echo tools/generator ;;
    member-service|membership-service|class-service|notification-service) echo "services/$1" ;;
    *) echo "unknown image: $1 (known: $ALL_IMAGES)" >&2; return 1 ;;
  esac
}

# Image tag = the commit being built, 7 characters (same as scripts/push-images.sh)
TAG=$(git rev-parse --short=7 HEAD)
LOCAL_REPO=fitops-ci          # local name before the push: fitops-ci/<image>:<TAG>
mkdir -p reports
