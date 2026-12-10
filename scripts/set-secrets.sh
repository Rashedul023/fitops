#!/usr/bin/env bash
# Puts the PROD secrets into AWS Parameter Store as SecureStrings (Day 8, refs #660651).
# Reads values from files OUTSIDE the repo, so nothing secret is ever in Git or Terraform state:
#   ~/.fitops/prod-secrets.env        (5 keys, same names as dev/secrets.env.example)
#   ~/.fitops/flux-prod-deploy-key    (private half of the read-only GitHub deploy key "flux-prod")
# Run from Git Bash:  export AWS_PROFILE=fitops;  bash scripts/set-secrets.sh
# Safe to run again: it overwrites the values (tags are only set the first time).
set -euo pipefail
export MSYS_NO_PATHCONV=1   # Git Bash: keep /trainee-30251/... as is

REGION=ap-south-1
PREFIX=/trainee-30251/fitops
SECRETS_FILE=${SECRETS_FILE:-$HOME/.fitops/prod-secrets.env}
KEY_FILE=${KEY_FILE:-$HOME/.fitops/flux-prod-deploy-key}
# shellcheck disable=SC2054  # commas belong to the AWS tag syntax
TAGS=(Key=Owner,Value=trainee-30251 Key=Project,Value=fitops Key=Environment,Value=prod
      Key=CostCenter,Value=bjit-academy-ysd6-devops-cloud-final-project)

[ -f "$SECRETS_FILE" ] || { echo "missing $SECRETS_FILE"; exit 1; }
[ -f "$KEY_FILE" ]     || { echo "missing $KEY_FILE"; exit 1; }

put() {  # put <name> <value>
  local name="$PREFIX/$1" value="$2"
  if aws ssm get-parameter --region "$REGION" --name "$name" >/dev/null 2>&1; then
    aws ssm put-parameter --region "$REGION" --name "$name" --type SecureString \
      --overwrite --value "$value" >/dev/null
    echo "updated  $name"
  else
    aws ssm put-parameter --region "$REGION" --name "$name" --type SecureString \
      --value "$value" --tags "${TAGS[@]}" Key=Name,Value="trainee-30251-fitops-param-$1" >/dev/null
    echo "created  $name"
  fi
}

# KEY=value lines -> lower-case-hyphen names (JWT_SECRET -> jwt-secret)
while IFS='=' read -r key value; do
  [[ -z "$key" || "$key" == \#* ]] && continue
  value=${value%$'\r'}                      # Windows line endings
  name=$(echo "$key" | tr 'A-Z_' 'a-z-')
  put "$name" "$value"
done < "$SECRETS_FILE"

put flux-deploy-key "$(tr -d '\r' < "$KEY_FILE")"

echo
echo "Names only (values stay hidden):"
aws ssm get-parameters-by-path --region "$REGION" --path "$PREFIX" \
  --query 'Parameters[].[Name,Type]' --output table
