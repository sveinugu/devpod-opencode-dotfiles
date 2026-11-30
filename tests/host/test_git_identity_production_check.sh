#!/usr/bin/env bash
set -euo pipefail

# DevSpace and kubectl are substituted so this host test cannot touch a cluster.
repo_root="$(git rev-parse --show-toplevel)"
source "$repo_root/tests/lib/context-guards.sh"
require_host_test 'test_git_identity_production_check'

fail() { printf 'FAIL test_git_identity_production_check: %s\n' "$1" >&2; exit 1; }

tmpdir="$(context_make_test_tmpdir "$(context_resolve_temp_root_host)" 'test_git_identity_production_check')"
trap 'rm -rf "$tmpdir"' EXIT
mkdir -p "$tmpdir/bin"
export TEST_IDENTITY_STATE="$tmpdir/state"

cat > "$tmpdir/bin/devspace" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
[ "$*" = '--kube-context k3d-dev-cluster -n devspace run-pipeline provision --no-prompts' ] || exit 2
[ "${HUB_GIT_IDENTITY_ARGS:-}" = '--no-prompts' ] || exit 2
printf '%s\n' "$HUB_GITHUB_USER_NAME" "$HUB_GITHUB_USER_EMAIL" > "$TEST_IDENTITY_STATE"
: > "$TEST_IDENTITY_STATE.provisioned"
[ "${TEST_FAIL_PROVISION:-0}" != 1 ] || exit 1
EOF
cat > "$tmpdir/bin/kubectl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [ "${1:-}" = '--context' ] && [[ " $* " == *' get pods '* ]]; then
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
chmod +x "$tmpdir/bin/devspace" "$tmpdir/bin/kubectl"
export PATH="$tmpdir/bin:$PATH"

script="$repo_root/scripts/check-git-identity-transport.sh"
for fixture in 'Casey Example' 'Casey\ Example' "Casey O'Example"; do
  rm -f "$TEST_IDENTITY_STATE.provisioned"
  printf 'Original User\noriginal@example.test\n' > "$TEST_IDENTITY_STATE"
  if ! bash "$script" "$fixture" >"$tmpdir/output" 2>&1; then
    fail "the check did not accept the fixture <$fixture>"
  fi
  [ "$(sed -n '1p' "$TEST_IDENTITY_STATE")" = "$fixture" ] || fail 'the selected name was not forwarded literally'
  [ "$(sed -n '2p' "$TEST_IDENTITY_STATE")" = 'casey@example.test' ] || fail 'the selected email was not forwarded literally'
done

for mismatch in name email; do
  rm -f "$TEST_IDENTITY_STATE.provisioned"
  printf 'Original User\noriginal@example.test\n' > "$TEST_IDENTITY_STATE"
  if TEST_MISMATCH="$mismatch" bash "$script" 'Casey Example' >"$tmpdir/output" 2>&1; then
    fail "a mismatched $mismatch must fail the check"
  fi
  grep -F 'FAIL: provisioned identity does not match the fixture' "$tmpdir/output" >/dev/null || fail "a mismatched $mismatch must report the mismatch"
  grep -Fi 'restore' "$tmpdir/output" >/dev/null || fail "a mismatched $mismatch must remind the user to restore the identity"
done

rm -f "$TEST_IDENTITY_STATE.provisioned"
printf 'Original User\noriginal@example.test\n' > "$TEST_IDENTITY_STATE"
if TEST_FAIL_PROVISION=1 bash "$script" 'Casey Example' >"$tmpdir/output" 2>&1; then
  fail 'a failed provision must fail the check'
fi
grep -Fi 'restore' "$tmpdir/output" >/dev/null || fail 'a failed provision must remind the user to restore the identity'

printf 'PASS test_git_identity_production_check\n'
