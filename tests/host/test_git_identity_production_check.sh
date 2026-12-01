#!/usr/bin/env bash
set -euo pipefail

# DevSpace and cluster-facing kubectl calls are substituted so this host test
# cannot touch a cluster. Offline `kubectl config` calls use the real kubectl
# against fixture kubeconfig files, because the check relies on its semantics.
repo_root="$(git rev-parse --show-toplevel)"
source "$repo_root/tests/lib/context-guards.sh"
require_host_test 'test_git_identity_production_check'

fail() { printf 'FAIL test_git_identity_production_check: %s\n' "$1" >&2; exit 1; }

REAL_KUBECTL="$(command -v kubectl)" || fail 'kubectl is required for offline kubeconfig checks'
export REAL_KUBECTL

tmpdir="$(context_make_test_tmpdir "$(context_resolve_temp_root_host)" 'test_git_identity_production_check')"
trap 'rm -rf "$tmpdir"' EXIT
mkdir -p "$tmpdir/bin" "$tmpdir/cwd"
export TEST_IDENTITY_STATE="$tmpdir/state"
export TEST_KUBECONFIG_RECORD="$tmpdir/used-kubeconfig"
export TEST_DEVSPACE_CALLED="$tmpdir/devspace-called"
export TEST_REPO_ROOT="$repo_root"

make_host_kubeconfig() {
  local path="$1" include_approved="$2"
  : > "$path"
  "$REAL_KUBECTL" --kubeconfig "$path" config set-cluster other-cluster --server=https://other.invalid >/dev/null
  "$REAL_KUBECTL" --kubeconfig "$path" config set-context other-cluster --cluster=other-cluster --namespace=devspace >/dev/null
  if [ "$include_approved" = yes ]; then
    "$REAL_KUBECTL" --kubeconfig "$path" config set-cluster k3d-dev-cluster --server=https://approved.invalid >/dev/null
    "$REAL_KUBECTL" --kubeconfig "$path" config set-context k3d-dev-cluster --cluster=k3d-dev-cluster >/dev/null
  fi
  "$REAL_KUBECTL" --kubeconfig "$path" config use-context other-cluster >/dev/null
}

cat > "$tmpdir/bin/devspace" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
: > "$TEST_DEVSPACE_CALLED"
printf '%s\n' "$KUBECONFIG" > "$TEST_KUBECONFIG_RECORD"
[ "$*" = "--kubeconfig $KUBECONFIG --kube-context k3d-dev-cluster -n devspace --no-warn run-pipeline provision --no-prompts" ] || { echo "bad devspace args: $*" >&2; exit 2; }
[ "$KUBECONFIG" != "$HOST_KUBECONFIG" ] || { echo 'devspace used the host kubeconfig' >&2; exit 2; }
[ "$("$REAL_KUBECTL" config get-contexts -o name)" = k3d-dev-cluster ] || { echo 'kubeconfig exposes other contexts' >&2; exit 2; }
[ "$("$REAL_KUBECTL" config current-context)" = k3d-dev-cluster ] || { echo 'kubeconfig current context is not approved' >&2; exit 2; }
[ -z "${DEVSPACE_CONFIG+set}" ] || { echo 'DEVSPACE_CONFIG was not removed' >&2; exit 2; }
[ "$(pwd -P)" = "$(cd "$TEST_REPO_ROOT" && pwd -P)" ] || { echo 'devspace did not run from the reviewed checkout' >&2; exit 2; }
[ "${HUB_GIT_IDENTITY_ARGS:-}" = '--no-prompts' ] || exit 2
printf '%s\n' "$HUB_GITHUB_USER_NAME" "$HUB_GITHUB_USER_EMAIL" > "$TEST_IDENTITY_STATE"
: > "$TEST_IDENTITY_STATE.provisioned"
[ "${TEST_FAIL_PROVISION:-0}" != 1 ] || exit 1
EOF
cat > "$tmpdir/bin/kubectl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
# Only offline `kubectl config ...` reaches the real binary; pod commands that
# run `git config` must stay substituted.
[ "${1:-}" != config ] || exec "$REAL_KUBECTL" "$@"
[ "$KUBECONFIG" != "$HOST_KUBECONFIG" ] || { echo 'cluster query used the host kubeconfig' >&2; exit 2; }
if [[ " $* " == *' get pods '* ]]; then
  printf 'pod/workspace-fixture\n'
  exit 0
fi
case "${*: -1}" in
  user.name)
    IFS= read -r value < "$TEST_IDENTITY_STATE"
    if [ -e "$TEST_IDENTITY_STATE.provisioned" ] && [ "${TEST_MISMATCH:-}" = name ]; then value='Wrong Name'; fi
    ;;
  user.email)
    value="$(sed -n '2p' "$TEST_IDENTITY_STATE")"
    if [ -e "$TEST_IDENTITY_STATE.provisioned" ] && [ "${TEST_MISMATCH:-}" = email ]; then value='wrong@example.test'; fi
    ;;
  *) exit 1 ;;
esac
printf '%s\n' "$value"
EOF
REAL_RM="$(command -v rm)"
export REAL_RM
cat > "$tmpdir/bin/rm" <<'EOF'
#!/usr/bin/env bash
# Fails only for the check's temporary kubeconfig when TEST_FAIL_RM=1.
if [ "${TEST_FAIL_RM:-0}" = 1 ]; then
  for arg in "$@"; do
    case "$arg" in *git-identity-kubeconfig.*) exit 1 ;; esac
  done
fi
exec "$REAL_RM" "$@"
EOF
chmod +x "$tmpdir/bin/devspace" "$tmpdir/bin/kubectl" "$tmpdir/bin/rm"
export PATH="$tmpdir/bin:$PATH"

export HOST_KUBECONFIG="$tmpdir/host-kubeconfig"
make_host_kubeconfig "$HOST_KUBECONFIG" yes
cp "$HOST_KUBECONFIG" "$tmpdir/host-kubeconfig.before"
export KUBECONFIG="$HOST_KUBECONFIG"
export DEVSPACE_CONFIG="$tmpdir/unreviewed-devspace.yaml"

script="$repo_root/scripts/check-git-identity-transport.sh"

reset_case() {
  rm -f "$TEST_IDENTITY_STATE.provisioned" "$TEST_KUBECONFIG_RECORD" "$TEST_DEVSPACE_CALLED"
  printf 'Original User\noriginal@example.test\n' > "$TEST_IDENTITY_STATE"
}

run_check() {
  (cd "$tmpdir/cwd" && bash "$script" "$@") >"$tmpdir/output" 2>&1
}

assert_target_isolated() {
  cmp -s "$HOST_KUBECONFIG" "$tmpdir/host-kubeconfig.before" || fail 'the host kubeconfig was changed'
  if [ -e "$TEST_KUBECONFIG_RECORD" ]; then
    [ ! -e "$(cat "$TEST_KUBECONFIG_RECORD")" ] || fail 'the temporary kubeconfig was not removed'
  fi
}

for fixture in 'Casey Example' 'Casey\ Example' "Casey O'Example"; do
  reset_case
  run_check "$fixture" || { cat "$tmpdir/output" >&2; fail "the check did not accept the fixture <$fixture>"; }
  [ "$(sed -n '1p' "$TEST_IDENTITY_STATE")" = "$fixture" ] || fail 'the selected name was not forwarded literally'
  [ "$(sed -n '2p' "$TEST_IDENTITY_STATE")" = 'casey@example.test' ] || fail 'the selected email was not forwarded literally'
  assert_target_isolated
done

for mismatch in name email; do
  reset_case
  if TEST_MISMATCH="$mismatch" run_check 'Casey Example'; then
    fail "a mismatched $mismatch must fail the check"
  fi
  grep -F 'FAIL: provisioned identity does not match the fixture' "$tmpdir/output" >/dev/null || fail "a mismatched $mismatch must report the mismatch"
  grep -Fi 'restore' "$tmpdir/output" >/dev/null || fail "a mismatched $mismatch must remind the user to restore the identity"
  assert_target_isolated
done

reset_case
if TEST_FAIL_PROVISION=1 run_check 'Casey Example'; then
  fail 'a failed provision must fail the check'
fi
grep -Fi 'restore' "$tmpdir/output" >/dev/null || fail 'a failed provision must remind the user to restore the identity'
assert_target_isolated

reset_case
TEST_FAIL_RM=1 run_check 'Casey Example' || true
grep -Fi 'restore' "$tmpdir/output" >/dev/null || fail 'a cleanup failure must not suppress the restoration reminder'
leftover="$(cat "$TEST_KUBECONFIG_RECORD")"
grep -F "$leftover" "$tmpdir/output" >/dev/null || fail 'a cleanup failure must report the leftover kubeconfig path'
if grep -F 'approved.invalid' "$tmpdir/output" >/dev/null; then
  fail 'a cleanup failure must not display the kubeconfig contents'
fi
"$REAL_RM" -f -- "$leftover"
assert_target_isolated

reset_case
make_host_kubeconfig "$HOST_KUBECONFIG" no
cp "$HOST_KUBECONFIG" "$tmpdir/host-kubeconfig.before"
if run_check 'Casey Example'; then
  fail 'a kubeconfig without the approved context must be refused'
fi
[ ! -e "$TEST_DEVSPACE_CALLED" ] || fail 'provisioning must not start without the approved context'
assert_target_isolated

printf 'PASS test_git_identity_production_check\n'
