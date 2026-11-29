#!/usr/bin/env bash
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
source "$repo_root/tests/lib/context-guards.sh"
require_host_test 'test_git_identity_eval'

temp_root="$(context_resolve_temp_root_host)"
tmpdir="$(context_make_test_tmpdir "$temp_root" 'test_git_identity_eval')"
trap 'rm -rf "$tmpdir"' EXIT

cat > "$tmpdir/devspace.yaml" <<'EOF'
version: v2beta1
name: identity-eval-regression
pipelines:
  trace: |-
    HUB_GIT_IDENTITY_ENV=$(HUB_GITHUB_USER_NAME='Casey Example' HUB_GITHUB_USER_EMAIL='casey@example.test' bash "$IDENTITY_RESOLVER" --no-prompts)
    eval "$HUB_GIT_IDENTITY_ENV"
    [ "$HUB_GITHUB_USER_NAME" = 'Casey Example' ] || { printf 'FAIL: space case: <%s>\n' "$HUB_GITHUB_USER_NAME"; exit 1; }
    [ "$HUB_GITHUB_USER_EMAIL" = 'casey@example.test' ] || { printf 'FAIL: email case: <%s>\n' "$HUB_GITHUB_USER_EMAIL"; exit 1; }

    HUB_GIT_IDENTITY_ENV=$(HUB_GITHUB_USER_NAME='Casey\ Example' HUB_GITHUB_USER_EMAIL='casey@example.test' bash "$IDENTITY_RESOLVER" --no-prompts)
    eval "$HUB_GIT_IDENTITY_ENV"
    [ "$HUB_GITHUB_USER_NAME" = 'Casey\ Example' ] || { printf 'FAIL: backslash case: <%s>\n' "$HUB_GITHUB_USER_NAME"; exit 1; }

    HUB_GIT_IDENTITY_ENV=$(HUB_GITHUB_USER_NAME="Casey O'Example" HUB_GITHUB_USER_EMAIL='casey@example.test' bash "$IDENTITY_RESOLVER" --no-prompts)
    eval "$HUB_GIT_IDENTITY_ENV"
    [ "$HUB_GITHUB_USER_NAME" = "Casey O'Example" ] || { printf 'FAIL: quote case: <%s>\n' "$HUB_GITHUB_USER_NAME"; exit 1; }
    printf 'PASS test_git_identity_eval\n'
EOF

(
  cd "$tmpdir"
  IDENTITY_RESOLVER="$repo_root/scripts/resolve-git-identity.sh" devspace run-pipeline trace
)
