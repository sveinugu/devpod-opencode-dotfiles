#!/usr/bin/env bash
set -euo pipefail

fail() {
  printf 'FAIL test_workspace_provision: %s\n' "$1" >&2
  exit 1
}

repo_root="$(git rev-parse --show-toplevel)"
# shellcheck source=tests/lib/context-guards.sh
source "$repo_root/tests/lib/context-guards.sh"
require_host_test 'test_workspace_provision'

script="$repo_root/scripts/provision-workspace.sh"

[ -f "$script" ] || fail "scripts/provision-workspace.sh not found"

if grep -Eq '^cd /tmp$' "$script"; then
  fail "provision-workspace.sh should not force execution from /tmp"
fi

if grep -F -- '--no-prompts' "$script" >/dev/null; then
  fail "provision-workspace.sh should not expose unused --no-prompts option"
fi

grep -F 'refresh-managed-direnv-trust.sh' "$script" >/dev/null || fail "provision-workspace.sh should invoke shared managed direnv trust refresh helper"

temp_root="$(context_resolve_temp_root_host)"
tmpdir="$(context_make_test_tmpdir "$temp_root" 'test_workspace_provision')"
exec 3>&1 4>&2
exec >"$tmpdir/test-output.log" 2>&1
finish() {
  local result="$?"
  if [ "$result" -ne 0 ]; then
    cat "$tmpdir/test-output.log" >&4
  fi
  rm -rf "$tmpdir"
}
trap finish EXIT
refresh_log="$tmpdir/direnv-refresh.log"
: > "$refresh_log"
export HUB_TEST_DIRENV_REFRESH_LOG="$refresh_log"

assert_direnv_refresh() {
  local checkout="$1" workspace="$2" expected=''
  expected="$(printf '%s\t%s\t%s' "$(cd "$checkout" && pwd -P)" "$workspace" '--allow')"
  grep -Fx "$expected" "$refresh_log" >/dev/null || fail "direnv refresh did not run for $checkout"
}

make_source_repo_with_main() {
  local path="$1"
  mkdir -p "$path"
  git init "$path" >/dev/null 2>&1
  (
    cd "$path"
    git config user.name 'Test User'
    git config user.email 'test@example.com'
    git branch -M main
    cat > install.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'install-ran\n' > "$HOME/.workspace-install-ran"
EOF
    chmod +x install.sh
    mkdir -p bin
    cat > bin/allow-direnv-managed-worktrees <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\t%s\t%s\n' "$(pwd -P)" "${HUB_WORKSPACE_ROOT:?}" "$*" >> "${HUB_TEST_DIRENV_REFRESH_LOG:?}"
EOF
    chmod +x bin/allow-direnv-managed-worktrees
    git add install.sh bin/allow-direnv-managed-worktrees
    git commit -m 'fixture main' >/dev/null 2>&1
  )
}

make_source_repo_without_main() {
  local path="$1"
  mkdir -p "$path"
  git init "$path" >/dev/null 2>&1
  (
    cd "$path"
    git config user.name 'Test User'
    git config user.email 'test@example.com'
    printf 'no-main\n' > README.md
    git add README.md
    git commit -m 'fixture no main' >/dev/null 2>&1
  )
}

workspace_root="$tmpdir/workspace"
home_dir="$tmpdir/home"
source_repo="$tmpdir/source-main"
install_log="$tmpdir/tool-installs.log"
workspace_owned_by_other="$tmpdir/workspace-owned-by-other"

make_source_repo_with_main "$source_repo"
mkdir -p "$workspace_root" "$home_dir"

HUB_WORKSPACE_ROOT="$workspace_root" \
HUB_PROVISION_SOURCE="$source_repo" \
HUB_INSTALL_BRANCH='main' \
HUB_PYENV_INSTALL_COMMAND="printf 'pyenv-install\n' >> '$install_log'" \
HOME="$home_dir" \
bash "$script" > "$tmpdir/first-run.out"

for required in .bare .git main work repos state tmp; do
  [ -e "$workspace_root/$required" ] || fail "missing $required after first-time provision"
done

[ -d "$workspace_root/state/hub/main" ] || fail "missing canonical state/hub/main path"
[ -d "$workspace_root/tmp/hub/main" ] || fail "missing canonical tmp/hub/main path"
[ -f "$workspace_root/main/.envrc" ] || fail "missing managed .envrc for top-level main checkout"
[ -f "$workspace_root/main/.envrc.local" ] || fail "missing managed .envrc.local for top-level main checkout"

grep -F 'gitdir: ./.bare' "$workspace_root/.git" >/dev/null || fail ".git did not point to ./.bare"

[ "$(context_git_common_dir_abs "$workspace_root/main")" = "$(context_canonical_dir "$workspace_root/.bare")" ] || fail "top-level main not attached from bare repo"

main_branch="$(git -C "$workspace_root/main" rev-parse --abbrev-ref HEAD)"
[ "$main_branch" = "main" ] || fail "top-level main is not on main branch"
[ "$(git -C "$workspace_root/main" config --get "branch.main.remote" 2>/dev/null || true)" = "origin" ] || fail "top-level main should set branch.main.remote=origin"
[ "$(git -C "$workspace_root/main" config --get "branch.main.merge" 2>/dev/null || true)" = "refs/heads/main" ] || fail "top-level main should set branch.main.merge=refs/heads/main"

[ -f "$home_dir/.workspace-install-ran" ] || fail "main/install.sh was not invoked"
assert_direnv_refresh "$workspace_root/main" "$workspace_root"

[ -f "$home_dir/.local/state/workspace-tools/pyenv.installed" ] || fail "missing pyenv marker"

grep -F 'pyenv-install' "$install_log" >/dev/null || fail "pyenv install command was not invoked on first run"

mkdir -p "$workspace_owned_by_other"
if command -v chown >/dev/null 2>&1 && [ "$(id -u)" = "0" ]; then
  chown 65534:65534 "$workspace_owned_by_other"
  if HUB_WORKSPACE_ROOT="$workspace_owned_by_other" \
    HUB_PROVISION_SOURCE="$source_repo" \
    HUB_INSTALL_BRANCH='main' \
    HUB_PYENV_INSTALL_COMMAND=":" \
    HUB_OPENCODE_INSTALL_COMMAND=":" \
    HOME="$home_dir" \
    bash "$script" >"$tmpdir/host-owner-mismatch.out" 2>&1; then
    fail "expected host-side provision to refuse ownership mismatch without auto-chown"
  fi
  grep -F 'refused: workspace root owner (' "$tmpdir/host-owner-mismatch.out" >/dev/null || fail "host ownership refusal should mention owner mismatch"
  grep -F 'host-side provision will not auto-chown' "$tmpdir/host-owner-mismatch.out" >/dev/null || fail "host ownership refusal should mention host no-auto-chown policy"
fi

exclude_file="$workspace_root/.bare/info/exclude"
[ -f "$exclude_file" ] || fail "missing top-level bare info/exclude after first provision"
for pattern in '.envrc' '.envrc.local' '.envrc.bak.*' '.opencode/'; do
  grep -Fx "$pattern" "$exclude_file" >/dev/null || fail "missing $pattern in top-level bare info/exclude"
done

(
  cd "$source_repo"
  printf 'main-sync\n' > MAIN_SYNC_MARKER
  git add MAIN_SYNC_MARKER
  git commit -m 'add marker for provision main branch sync' >/dev/null 2>&1
)

printf 'manual-only\n' > "$exclude_file"

: > "$install_log"

HUB_WORKSPACE_ROOT="$workspace_root" \
HUB_PROVISION_SOURCE="$source_repo" \
HUB_INSTALL_BRANCH='main' \
HUB_PYENV_INSTALL_COMMAND="printf 'pyenv-install\n' >> '$install_log'" \
HOME="$home_dir" \
bash "$script" > "$tmpdir/second-run.out"

for pattern in '.envrc' '.envrc.local' '.envrc.bak.*' '.opencode/'; do
  grep -Fx "$pattern" "$exclude_file" >/dev/null || fail "second provision should reset $pattern in top-level bare info/exclude"
done

[ -f "$workspace_root/main/MAIN_SYNC_MARKER" ] || fail "second provision should update existing main worktree to latest source tip"

if [ -s "$install_log" ]; then
  fail "pyenv installer should not run when marker is present and --refresh-tools is absent"
fi

HUB_WORKSPACE_ROOT="$workspace_root" \
HUB_PROVISION_SOURCE="$source_repo" \
HUB_INSTALL_BRANCH='main' \
HUB_PYENV_INSTALL_COMMAND="printf 'pyenv-install\n' >> '$install_log'" \
HOME="$home_dir" \
bash "$script" --refresh-tools > "$tmpdir/refresh-run.out"

grep -F 'pyenv-install' "$install_log" >/dev/null || fail "--refresh-tools did not force pyenv install"

workspace_identity_gh="$tmpdir/workspace-identity-gh"
home_identity_gh="$tmpdir/home-identity-gh"
source_identity_gh="$tmpdir/source-identity-gh"
mock_bin_gh="$tmpdir/mock-bin-gh"
mkdir -p "$workspace_identity_gh" "$home_identity_gh" "$mock_bin_gh"
make_source_repo_with_main "$source_identity_gh"

cat > "$mock_bin_gh/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'gh should not be called for identity\n' >&2
exit 9
EOF
chmod +x "$mock_bin_gh/gh"

PATH="$mock_bin_gh:$PATH" \
HUB_WORKSPACE_ROOT="$workspace_identity_gh" \
HUB_PROVISION_SOURCE="$source_identity_gh" \
HUB_INSTALL_BRANCH='main' \
HUB_PYENV_INSTALL_COMMAND=":" \
HUB_OPENCODE_INSTALL_COMMAND=":" \
HOME="$home_identity_gh" \
bash "$script" >"$tmpdir/identity-gh.out"

identity_gh_name="$(git --git-dir="$workspace_identity_gh/.bare" config --local --get user.name || true)"
identity_gh_email="$(git --git-dir="$workspace_identity_gh/.bare" config --local --get user.email || true)"
[ -z "$identity_gh_name" ] || fail "provision should not set git user.name from gh identity"
[ -z "$identity_gh_email" ] || fail "provision should not set git user.email from gh identity"

workspace_identity_env="$tmpdir/workspace-identity-env"
home_identity_env="$tmpdir/home-identity-env"
source_identity_env="$tmpdir/source-identity-env"
home_identity_agent="$tmpdir/home-identity-agent"
mkdir -p "$workspace_identity_env" "$home_identity_env" "$home_identity_agent"
make_source_repo_with_main "$source_identity_env"
git config --file "$home_identity_env/.gitconfig" core.editor 'human-editor'
git config --file "$home_identity_agent/.gitconfig" user.name 'Agent User'
git config --file "$home_identity_agent/.gitconfig" user.email 'agent@example.test'

HUB_WORKSPACE_ROOT="$workspace_identity_env" \
HUB_PROVISION_SOURCE="$source_identity_env" \
HUB_GITHUB_USER_NAME='Env User' \
HUB_GITHUB_USER_EMAIL='env-user@example.com' \
HUB_INSTALL_BRANCH='main' \
HUB_PYENV_INSTALL_COMMAND=":" \
HUB_OPENCODE_INSTALL_COMMAND=":" \
HOME="$home_identity_env" \
GIT_CONFIG_GLOBAL="$home_identity_env/.gitconfig" \
bash "$script" >"$tmpdir/identity-env.out"

[ "$(git config --file "$home_identity_env/.gitconfig" --get user.name || true)" = 'Env User' ] || fail "provision should write the selected human-global name"
[ "$(git config --file "$home_identity_env/.gitconfig" --get user.email || true)" = 'env-user@example.com' ] || fail "provision should write the selected human-global email"
[ "$(git config --file "$home_identity_env/.gitconfig" --get core.editor)" = 'human-editor' ] || fail "provision should preserve unrelated human-global settings"
! git --git-dir="$workspace_identity_env/.bare" config --local --get user.name >/dev/null || fail "fresh hub should not have a local name"
! git --git-dir="$workspace_identity_env/.bare" config --local --get user.email >/dev/null || fail "fresh hub should not have a local email"
[ "$(git config --file "$home_identity_agent/.gitconfig" --get user.name)" = 'Agent User' ] || fail "provision should not change the agent-global name"
[ "$(git config --file "$home_identity_agent/.gitconfig" --get user.email)" = 'agent@example.test' ] || fail "provision should not change the agent-global email"

workspace_identity_partial_env="$tmpdir/workspace-identity-partial-env"
home_identity_partial_env="$tmpdir/home-identity-partial-env"
source_identity_partial_env="$tmpdir/source-identity-partial-env"
mock_bin_noauth="$tmpdir/mock-bin-noauth"
mkdir -p "$workspace_identity_partial_env" "$home_identity_partial_env"
make_source_repo_with_main "$source_identity_partial_env"

mkdir -p "$mock_bin_noauth"
cat > "$mock_bin_noauth/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
exit 1
EOF
chmod +x "$mock_bin_noauth/gh"

PATH="$mock_bin_noauth:$PATH" \
HUB_WORKSPACE_ROOT="$workspace_identity_partial_env" \
HUB_PROVISION_SOURCE="$source_identity_partial_env" \
HUB_GITHUB_USER_NAME='Partial Env User' \
HUB_INSTALL_BRANCH='main' \
HUB_PYENV_INSTALL_COMMAND=":" \
HUB_OPENCODE_INSTALL_COMMAND=":" \
HOME="$home_identity_partial_env" \
GIT_CONFIG_GLOBAL="$home_identity_partial_env/.gitconfig" \
bash "$script" >"$tmpdir/identity-partial-env.out"

identity_partial_env_name="$(git config --file "$home_identity_partial_env/.gitconfig" --get user.name || true)"
identity_partial_env_email="$(git config --file "$home_identity_partial_env/.gitconfig" --get user.email || true)"
[ "$identity_partial_env_name" = "Partial Env User" ] || fail "provision should write the provided human-global name"
[ -z "$identity_partial_env_email" ] || fail "provision should not invent a human-global email"
! git --git-dir="$workspace_identity_partial_env/.bare" config --local --get user.name >/dev/null || fail "partial input should not write a hub-local name"
! git --git-dir="$workspace_identity_partial_env/.bare" config --local --get user.email >/dev/null || fail "partial input should not write a hub-local email"

git --git-dir="$workspace_identity_env/.bare" config --local user.name 'Existing Hub User'
git --git-dir="$workspace_identity_env/.bare" config --local user.email 'hub@example.test'
git --git-dir="$workspace_identity_env/.bare" config --local core.editor 'hub-editor'

for attempt in first repeat; do
  HUB_WORKSPACE_ROOT="$workspace_identity_env" \
  HUB_PROVISION_SOURCE="$source_identity_env" \
  HUB_GITHUB_USER_NAME='Updated User' \
  HUB_GITHUB_USER_EMAIL='updated@example.test' \
  HUB_INSTALL_BRANCH='main' \
  HUB_PYENV_INSTALL_COMMAND=':' \
  HOME="$home_identity_env" \
  GIT_CONFIG_GLOBAL="$home_identity_env/.gitconfig" \
  bash "$script" >"$tmpdir/identity-existing-$attempt.out" 2>&1

  [ "$(git config --file "$home_identity_env/.gitconfig" --get user.name)" = 'Updated User' ] || fail "repeated provision should update the human-global name"
  [ "$(git config --file "$home_identity_env/.gitconfig" --get user.email)" = 'updated@example.test' ] || fail "repeated provision should update the human-global email"
  [ "$(git config --file "$home_identity_env/.gitconfig" --get core.editor)" = 'human-editor' ] || fail "repeated provision should preserve human-global settings"
  [ "$(git --git-dir="$workspace_identity_env/.bare" config --local --get user.name)" = 'Existing Hub User' ] || fail "repeated provision should preserve the hub-local name"
  [ "$(git --git-dir="$workspace_identity_env/.bare" config --local --get user.email)" = 'hub@example.test' ] || fail "repeated provision should preserve the hub-local email"
  [ "$(git --git-dir="$workspace_identity_env/.bare" config --local --get core.editor)" = 'hub-editor' ] || fail "repeated provision should preserve hub-local settings"
  [ "$(git config --file "$home_identity_agent/.gitconfig" --get user.name)" = 'Agent User' ] || fail "repeated provision should preserve the agent-global name"
  [ "$(git config --file "$home_identity_agent/.gitconfig" --get user.email)" = 'agent@example.test' ] || fail "repeated provision should preserve the agent-global email"
done

for missing_case in name email both; do
  case "$missing_case" in
    name) selected_name='' selected_email='selected@example.test' ;;
    email) selected_name='Selected User' selected_email='' ;;
    both) selected_name='' selected_email='' ;;
  esac
  partial_home="$tmpdir/home-missing-$missing_case"
  mkdir -p "$partial_home"
  for attempt in first repeat; do
    HUB_WORKSPACE_ROOT="$workspace_identity_env" \
    HUB_PROVISION_SOURCE="$source_identity_env" \
    HUB_GITHUB_USER_NAME="$selected_name" \
    HUB_GITHUB_USER_EMAIL="$selected_email" \
    HUB_INSTALL_BRANCH='main' \
    HUB_PYENV_INSTALL_COMMAND=':' \
    HOME="$partial_home" \
    GIT_CONFIG_GLOBAL="$partial_home/.gitconfig" \
    bash "$script" >"$tmpdir/missing-$missing_case-$attempt.out" 2>&1

    grep -Fi 'incomplete' "$tmpdir/missing-$missing_case-$attempt.out" >/dev/null || fail "provision should report incomplete identity for $missing_case ($attempt)"
    [ "$(git config --file "$partial_home/.gitconfig" --get user.name || true)" = "$selected_name" ] || fail "provision should not invent a name for $missing_case ($attempt)"
    [ "$(git config --file "$partial_home/.gitconfig" --get user.email || true)" = "$selected_email" ] || fail "provision should not invent an email for $missing_case ($attempt)"
    [ "$(git --git-dir="$workspace_identity_env/.bare" config --local --get user.name)" = 'Existing Hub User' ] || fail "provision should preserve hub-local name for $missing_case ($attempt)"
    [ "$(git --git-dir="$workspace_identity_env/.bare" config --local --get user.email)" = 'hub@example.test' ] || fail "provision should preserve hub-local email for $missing_case ($attempt)"
    [ "$(git --git-dir="$workspace_identity_env/.bare" config --local --get core.editor)" = 'hub-editor' ] || fail "provision should preserve unrelated hub-local settings"
  done
done

workspace_tools_fail="$tmpdir/workspace-tools-fail"
home_tools_fail="$tmpdir/home-tools-fail"
source_tools_fail="$tmpdir/source-tools-fail"
make_source_repo_with_main "$source_tools_fail"
mkdir -p "$workspace_tools_fail" "$home_tools_fail"

set +e
HUB_WORKSPACE_ROOT="$workspace_tools_fail" \
HUB_PROVISION_SOURCE="$source_tools_fail" \
HUB_INSTALL_BRANCH='main' \
HUB_PYENV_INSTALL_COMMAND='false | true' \
HUB_OPENCODE_INSTALL_COMMAND=':' \
HOME="$home_tools_fail" \
bash "$script" >"$tmpdir/tools-fail.out" 2>&1
tools_fail_rc="$?"
set -e

[ "$tools_fail_rc" != "0" ] || fail "provision should fail when tool installer pipeline fails"
[ ! -f "$home_tools_fail/.local/state/workspace-tools/pyenv.installed" ] || fail "pyenv success marker must not be written when installer pipeline fails"

workspace_branch_fetch="$tmpdir/workspace-branch-fetch"
home_branch_fetch="$tmpdir/home-branch-fetch"
source_branch_fetch="$tmpdir/source-branch-fetch"
origin_override_ssh='git@github.com:sveinugu/devpod-opencode-dotfiles.git'
make_source_repo_with_main "$source_branch_fetch"
mkdir -p "$workspace_branch_fetch" "$home_branch_fetch"

HUB_WORKSPACE_ROOT="$workspace_branch_fetch" \
HUB_PROVISION_SOURCE="$source_branch_fetch" \
HUB_PROVISION_ORIGIN_URL="$origin_override_ssh" \
HUB_INSTALL_BRANCH='main' \
HUB_PYENV_INSTALL_COMMAND=":" \
HUB_OPENCODE_INSTALL_COMMAND=":" \
HOME="$home_branch_fetch" \
bash "$script" >"$tmpdir/branch-fetch-initial.out"

branch_fetch_origin_url="$(git --git-dir="$workspace_branch_fetch/.bare" remote get-url origin)"
[ "$branch_fetch_origin_url" = "$origin_override_ssh" ] || fail "provision should honor HUB_PROVISION_ORIGIN_URL for bare origin"

(
  cd "$source_branch_fetch"
  git checkout -b feature/from-origin >/dev/null 2>&1
  printf 'from-origin\n' > BRANCH_FETCH_MARKER
  git add BRANCH_FETCH_MARKER
  git commit -m 'add marker branch for fetch test' >/dev/null 2>&1
)

HUB_WORKSPACE_ROOT="$workspace_branch_fetch" \
HUB_PROVISION_SOURCE="$source_branch_fetch" \
HUB_PROVISION_ORIGIN_URL="$origin_override_ssh" \
HUB_INSTALL_BRANCH='feature/from-origin' \
HUB_PYENV_INSTALL_COMMAND=":" \
HUB_OPENCODE_INSTALL_COMMAND=":" \
HOME="$home_branch_fetch" \
bash "$script" >"$tmpdir/branch-fetch-followup.out"

[ -f "$workspace_branch_fetch/work/feature/from-origin/BRANCH_FETCH_MARKER" ] || fail "provision should fetch and attach install branch created after first bootstrap"
assert_direnv_refresh "$workspace_branch_fetch/work/feature/from-origin" "$workspace_branch_fetch"

(
  cd "$source_branch_fetch"
  git checkout feature/from-origin >/dev/null 2>&1
  printf 'from-origin-update\n' > BRANCH_FETCH_MARKER_UPDATE
  git add BRANCH_FETCH_MARKER_UPDATE
  git commit -m 'update marker branch for existing worktree sync test' >/dev/null 2>&1
)

HUB_WORKSPACE_ROOT="$workspace_branch_fetch" \
HUB_PROVISION_SOURCE="$source_branch_fetch" \
HUB_PROVISION_ORIGIN_URL="$origin_override_ssh" \
HUB_INSTALL_BRANCH='feature/from-origin' \
HUB_PYENV_INSTALL_COMMAND=":" \
HUB_OPENCODE_INSTALL_COMMAND=":" \
HOME="$home_branch_fetch" \
bash "$script" >"$tmpdir/branch-fetch-existing-worktree-followup.out"

[ -f "$workspace_branch_fetch/work/feature/from-origin/BRANCH_FETCH_MARKER_UPDATE" ] || fail "provision should fast-forward existing install worktree to latest origin tip"

(
  cd "$source_branch_fetch"
  git checkout -b feature/from-origin-after-origin-drift >/dev/null 2>&1
  printf 'origin-drift\n' > ORIGIN_DRIFT_FETCH_MARKER
  git add ORIGIN_DRIFT_FETCH_MARKER
  git commit -m 'add marker branch for source-repo fetch after origin drift' >/dev/null 2>&1
)

broken_origin_remote="$tmpdir/non-repo-origin"
mkdir -p "$broken_origin_remote"
git --git-dir="$workspace_branch_fetch/.bare" remote set-url origin "$broken_origin_remote"

HUB_WORKSPACE_ROOT="$workspace_branch_fetch" \
HUB_PROVISION_SOURCE="$source_branch_fetch" \
HUB_PROVISION_ORIGIN_URL="$origin_override_ssh" \
HUB_INSTALL_BRANCH='feature/from-origin-after-origin-drift' \
HUB_PYENV_INSTALL_COMMAND=":" \
HUB_OPENCODE_INSTALL_COMMAND=":" \
HOME="$home_branch_fetch" \
bash "$script" >"$tmpdir/branch-fetch-source-repo-followup.out"

[ -f "$workspace_branch_fetch/work/feature/from-origin-after-origin-drift/ORIGIN_DRIFT_FETCH_MARKER" ] || fail "provision should fetch install branch from HUB_PROVISION_SOURCE even when origin remote drifts"
assert_direnv_refresh "$workspace_branch_fetch/work/feature/from-origin-after-origin-drift" "$workspace_branch_fetch"

branch_fetch_origin_url_after_drift="$(git --git-dir="$workspace_branch_fetch/.bare" remote get-url origin)"
[ "$branch_fetch_origin_url_after_drift" = "$origin_override_ssh" ] || fail "provision should continue enforcing HUB_PROVISION_ORIGIN_URL after origin drift"

source_no_main="$tmpdir/source-no-main"
workspace_no_main="$tmpdir/workspace-no-main"
make_source_repo_without_main "$source_no_main"
mkdir -p "$workspace_no_main"

(
  cd "$source_no_main"
  git checkout -b feature/install-only >/dev/null 2>&1
  cat > install.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'feature install\n' > "$HOME/.feature-install-ran"
EOF
  chmod +x install.sh
  git add install.sh
  git commit -m 'add feature install branch' >/dev/null 2>&1
)

if HUB_WORKSPACE_ROOT="$workspace_no_main" \
  HUB_PROVISION_SOURCE="$source_no_main" \
  HUB_INSTALL_BRANCH='feature/install-only' \
  HUB_PYENV_INSTALL_COMMAND=":" \
  HUB_OPENCODE_INSTALL_COMMAND=":" \
  HOME="$home_dir" \
  bash "$script" >"$tmpdir/no-main.out" 2>&1; then
  fail "expected provision to refuse when origin/main is absent even with HUB_INSTALL_BRANCH override"
fi

grep -F 'refused: origin/main is required for bootstrap' "$tmpdir/no-main.out" >/dev/null || fail "missing origin/main refusal message"

workspace_broken="$tmpdir/workspace-broken"
mkdir -p "$workspace_broken" "$tmpdir/home-broken"
make_source_repo_with_main "$tmpdir/source-broken"

workspace_empty_main="$tmpdir/workspace-empty-main"
mkdir -p "$workspace_empty_main/main" "$tmpdir/home-empty-main"
make_source_repo_with_main "$tmpdir/source-empty-main"

HUB_WORKSPACE_ROOT="$workspace_empty_main" \
HUB_PROVISION_SOURCE="$tmpdir/source-empty-main" \
HUB_INSTALL_BRANCH='main' \
HUB_PYENV_INSTALL_COMMAND=":" \
HUB_OPENCODE_INSTALL_COMMAND=":" \
HOME="$tmpdir/home-empty-main" \
bash "$script" >"$tmpdir/empty-main.out"

empty_main_branch="$(git -C "$workspace_empty_main/main" rev-parse --abbrev-ref HEAD)"
[ "$empty_main_branch" = "main" ] || fail "pre-created empty main directory was not converted into tracked main worktree"

[ "$(context_git_common_dir_abs "$workspace_empty_main/main")" = "$(context_canonical_dir "$workspace_empty_main/.bare")" ] || fail "empty main directory was not attached as .bare worktree"

workspace_empty_main_cwd="$tmpdir/workspace-empty-main-cwd"
mkdir -p "$workspace_empty_main_cwd/main" "$tmpdir/home-empty-main-cwd"
make_source_repo_with_main "$tmpdir/source-empty-main-cwd"

if ! (
  cd "$workspace_empty_main_cwd/main"
  HUB_WORKSPACE_ROOT="$workspace_empty_main_cwd" \
  HUB_PROVISION_SOURCE="$tmpdir/source-empty-main-cwd" \
  HUB_INSTALL_BRANCH='main' \
  HUB_PYENV_INSTALL_COMMAND=":" \
  HUB_OPENCODE_INSTALL_COMMAND=":" \
  HOME="$tmpdir/home-empty-main-cwd" \
  bash "$script" >"$tmpdir/empty-main-cwd.out" 2>&1
); then
  fail "provision should succeed when starting from runtime-created main as current working directory"
fi

empty_main_cwd_branch="$(git -C "$workspace_empty_main_cwd/main" rev-parse --abbrev-ref HEAD)"
[ "$empty_main_cwd_branch" = "main" ] || fail "cwd-started empty main directory was not converted into tracked main worktree"

HUB_WORKSPACE_ROOT="$workspace_broken" \
HUB_PROVISION_SOURCE="$tmpdir/source-broken" \
HUB_INSTALL_BRANCH='main' \
HUB_PYENV_INSTALL_COMMAND=":" \
HUB_OPENCODE_INSTALL_COMMAND=":" \
HOME="$tmpdir/home-broken" \
bash "$script" >/dev/null

git -C "$workspace_broken/main" checkout --detach >/dev/null 2>&1

if HUB_WORKSPACE_ROOT="$workspace_broken" \
  HUB_PROVISION_SOURCE="$tmpdir/source-broken" \
  HUB_INSTALL_BRANCH='main' \
  HUB_PYENV_INSTALL_COMMAND=":" \
  HUB_OPENCODE_INSTALL_COMMAND=":" \
  HOME="$tmpdir/home-broken" \
  bash "$script" >"$tmpdir/detached.out" 2>&1; then
  fail "expected provision to refuse detached existing main path"
fi

grep -F 'refused: existing main path is detached or invalid' "$tmpdir/detached.out" >/dev/null || fail "missing detached main refusal message"

printf 'PASS test_workspace_provision\n' >&3
