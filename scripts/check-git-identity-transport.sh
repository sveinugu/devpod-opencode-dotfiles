#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 1 ]; then
  printf "usage: bash scripts/check-git-identity-transport.sh 'Casey Example|Casey\\ Example|Casey O\047Example'\n" >&2
  exit 2
fi
case "$1" in
  'Casey Example'|'Casey\ Example'|"Casey O'Example") fixture="$1" ;;
  *) printf 'refused: select one of the three approved synthetic names\n' >&2; exit 2 ;;
esac

context='k3d-dev-cluster'
namespace='devspace'
email='casey@example.test'

select_pod() {
  local pods
  pods="$(kubectl --context "$context" -n "$namespace" get pods \
    -l app.kubernetes.io/name=dotfiles-workspace -o name)" || return 1
  if [ -z "$pods" ] || [[ "$pods" == *$'\n'* ]]; then
    printf 'refused: expected exactly one workspace pod\n' >&2
    return 1
  fi
  printf '%s\n' "$pods"
}

query_global() {
  local pod="$1" key="$2"
  kubectl --context "$context" -n "$namespace" exec "$pod" -c workspace -- \
    env GIT_PAGER=cat git config --global --get-all "$key"
}

pod="$(select_pod)"
printf 'Before provisioning, record these human-global values and origins for manual restoration:\n'
for key in user.name user.email; do
  kubectl --context "$context" -n "$namespace" exec "$pod" -c workspace -- \
    env GIT_PAGER=cat git config --global --show-origin --get-all "$key"
done

trap 'printf "Restore the recorded human-global identity manually before another check, even if this check failed.\n" >&2' EXIT

HUB_GITHUB_USER_NAME="$fixture" \
HUB_GITHUB_USER_EMAIL="$email" \
HUB_GIT_IDENTITY_ARGS='--no-prompts' \
devspace --kube-context "$context" -n "$namespace" run-pipeline provision --no-prompts

pod="$(select_pod)"
actual_name="$(query_global "$pod" user.name)"
actual_email="$(query_global "$pod" user.email)"
printf 'Human-global name: <%s>\nHuman-global email: <%s>\n' "$actual_name" "$actual_email"
[ "$actual_name" = "$fixture" ] && [ "$actual_email" = "$email" ] || {
  printf 'FAIL: provisioned identity does not match the fixture\n' >&2
  exit 1
}
printf 'PASS: provisioned identity matches the fixture\n'
