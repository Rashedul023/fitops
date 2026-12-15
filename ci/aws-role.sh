# shellcheck shell=bash
# Sourced by ci/*.sh. Turns the CI user's key (from Jenkins credential aws-ci-user, masked)
# into role-ci credentials for 1 hour (DR-23). Never prints a credential.
assume_ci_role() {
  : "${AWS_ACCESS_KEY_ID:?missing (Jenkins credential aws-ci-user)}"
  : "${AWS_SECRET_ACCESS_KEY:?missing (Jenkins credential aws-ci-user)}"
  unset AWS_SESSION_TOKEN AWS_PROFILE
  local account ak sk st
  account=$(aws sts get-caller-identity --query Account --output text)
  read -r ak sk st < <(aws sts assume-role \
    --role-arn "arn:aws:iam::${account}:role/${CI_ROLE_NAME:-trainee-30251-fitops-role-ci}" \
    --role-session-name "jenkins-${BUILD_NUMBER:-manual}" --duration-seconds 3600 \
    --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
  if [ -z "${st:-}" ]; then echo "could not assume role-ci (see the error above)"; return 1; fi
  export AWS_ACCESS_KEY_ID="$ak" AWS_SECRET_ACCESS_KEY="$sk" AWS_SESSION_TOKEN="$st"
  echo "acting as: $(aws sts get-caller-identity --query Arn --output text)"
}
