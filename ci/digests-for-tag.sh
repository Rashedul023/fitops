#!/usr/bin/env bash
# By hand (laptop, export AWS_PROFILE=fitops): writes reports/digests.txt for a tag already in ECR.
# Used for the first DEV pin, or to look up an older release.
#   bash ci/digests-for-tag.sh <tag> [images...]        (default: all 6 images)
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
want=${1:?usage: digests-for-tag.sh <tag> [images...]}
shift
source ci/lib.sh
imgs=${*:-$ALL_IMAGES}
: > reports/digests.txt
for img in $imgs; do
  dig=$(aws ecr describe-images --region ap-south-1 --repository-name "trainee-30251-fitops-ecr-$img" \
        --image-ids imageTag="$want" --query 'imageDetails[0].imageDigest' --output text | tr -d '\r')
  echo "$img $want $dig" | tee -a reports/digests.txt
done
