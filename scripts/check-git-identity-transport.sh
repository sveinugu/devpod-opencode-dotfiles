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

# Run the reviewed checkout's devspace.yaml, not a caller-selected config.
cd "$(dirname "${BASH_SOURCE[0]}")/.."
unset DEVSPACE_CONFIG

isolated_kubeconfig=''
provision_started=false
on_exit() {
  if [ "$provision_started" = true ]; then
    printf 'Restore the recorded human-global identity manually before another check, even if this check failed.\n' >&2
  fi
  if [ -n "$isolated_kubeconfig" ] && ! rm -f -- "$isolated_kubeconfig"; then
    printf 'warning: could not remove temporary kubeconfig %s; delete it without displaying it\n' "$isolated_kubeconfig" >&2
  fi
}
trap on_exit EXIT

# The pipeline's own kubectl calls use the kubeconfig's current context, and
# DevSpace can switch to a cached target. Expose only the approved context.
umask 077
isolated_kubeconfig="$(mktemp "${TMPDIR:-/tmp}/git-identity-kubeconfig.XXXXXX")"
kubectl config view --minify --flatten --context "$context" > "$isolated_kubeconfig"
export KUBECONFIG="$isolated_kubeconfig"
if [ "$(kubectl config get-contexts -o name)" != "$context" ] ||
   [ "$(kubectl config current-context)" != "$context" ]; then
  printf 'refused: could not isolate kube context %s\n' "$context" >&2
  exit 1
fi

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

provision_started=true
HUB_GITHUB_USER_NAME="$fixture" \
HUB_GITHUB_USER_EMAIL="$email" \
HUB_GIT_IDENTITY_ARGS='--no-prompts' \
devspace --kubeconfig "$KUBECONFIG" --kube-context "$context" -n "$namespace" --no-warn \
  run-pipeline provision --no-prompts

pod="$(select_pod)"
actual_name="$(query_global "$pod" user.name)"
actual_email="$(query_global "$pod" user.email)"
printf 'Human-global name: <%s>\nHuman-global email: <%s>\n' "$actual_name" "$actual_email"
[ "$actual_name" = "$fixture" ] && [ "$actual_email" = "$email" ] || {
  printf 'FAIL: provisioned identity does not match the fixture\n' >&2
  exit 1
}
printf 'PASS: provisioned identity matches the fixture\n'
