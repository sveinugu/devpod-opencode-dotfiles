#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=scripts/lib/hub-repo-core.sh
source "$script_dir/lib/hub-repo-core.sh"
# shellcheck source=scripts/lib/refresh-managed-direnv-trust.sh
source "$script_dir/lib/refresh-managed-direnv-trust.sh"

workspace_root="${HUB_WORKSPACE_ROOT:-/workspaces/dotfiles}"
source_repo="${HUB_PROVISION_SOURCE:-https://github.com/sveinugu/devpod-opencode-dotfiles.git}"
origin_repo="${HUB_PROVISION_ORIGIN_URL:-$source_repo}"
install_branch="${HUB_INSTALL_BRANCH:-main}"
home_dir="${HOME:?HOME must be set}"
refresh_tools=false
tool_state_dir="$home_dir/.local/state/workspace-tools"

# Ensure we are not running from a managed worktree path that may need to be
# removed/recreated during bootstrap (for example an empty $workspace_root/main).
cd "$home_dir"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --refresh-tools)
      refresh_tools=true
      ;;
    *)
      printf 'usage: provision-workspace.sh [--refresh-tools]\n' >&2
      exit 2
      ;;
  esac
  shift
done

run_tool_installer() {
  local marker_path="$1"
  local command="$2"

  if [ "$refresh_tools" = false ] && [ -f "$marker_path" ]; then
    return 0
  fi

  zsh -lc "set -o pipefail; $command"
  touch "$marker_path"
}

stat_uid() {
  local path="$1"
  local uid=''

  if uid="$(stat -c '%u' "$path" 2>/dev/null)"; then
    printf '%s\n' "$uid"
    return 0
  fi

  if uid="$(stat -f '%u' "$path" 2>/dev/null)"; then
    printf '%s\n' "$uid"
    return 0
  fi

  return 1
}

is_workspace_pod_context() {
  [ -d /workspaces/dotfiles ] || return 1

  if [ -f "/.dockerenv" ] || [ -f "/run/.containerenv" ] || [ -n "${KUBERNETES_SERVICE_HOST:-}" ]; then
    return 0
  fi

  return 1
}

worktree_attached_to_bare() {
  local worktree_path="$1"
  local bare_dir="$2"
  local common_dir=''
  local common_abs=''
  local bare_abs=''

  [ -d "$worktree_path" ] || return 1

  common_dir="$(git -C "$worktree_path" rev-parse --git-common-dir 2>/dev/null || true)"
  [ -n "$common_dir" ] || return 1

  if ! common_abs="$(cd "$worktree_path" && cd "$common_dir" 2>/dev/null && pwd -P)"; then
    return 1
  fi

  if ! bare_abs="$(cd "$bare_dir" 2>/dev/null && pwd -P)"; then
    return 1
  fi

  [ "$common_abs" = "$bare_abs" ]
}

worktree_is_clean_for_ff() {
  local worktree_path="$1"

  git -C "$worktree_path" diff --quiet --ignore-submodules -- &&
    git -C "$worktree_path" diff --cached --quiet --ignore-submodules --
}

configure_git_identity() {
  local github_user_name="${HUB_GITHUB_USER_NAME:-}"
  local github_user_email="${HUB_GITHUB_USER_EMAIL:-}"

  if [ -z "$github_user_name" ] || [ -z "$github_user_email" ]; then
    printf 'warning: incomplete Git identity selection; verify name and email before migration\n' >&2
  fi

  if [ -n "$github_user_name" ]; then
    git config --global user.name "$github_user_name"
  fi

  if [ -n "$github_user_email" ]; then
    git config --global user.email "$github_user_email"
  fi
}

pyenv_install_command="${HUB_PYENV_INSTALL_COMMAND:-curl -fsSL https://pyenv.run | zsh}"

if [ -d "$workspace_root" ]; then
  workspace_uid="$(stat_uid "$workspace_root" || true)"
  if [ -n "$workspace_uid" ] && [ "$workspace_uid" != "$(id -u)" ]; then
    if is_workspace_pod_context; then
      if command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1; then
        sudo -n chown "$(id -u):$(id -g)" "$workspace_root"
      elif [ "$(id -u)" = "0" ]; then
        chown "$(id -u):$(id -g)" "$workspace_root"
      else
        printf 'refused: workspace root owner (%s) differs from current uid (%s) in pod context and sudo -n is unavailable\n' "$workspace_uid" "$(id -u)" >&2
        exit 1
      fi
    else
      printf 'refused: workspace root owner (%s) differs from current uid (%s); host-side provision will not auto-chown\n' "$workspace_uid" "$(id -u)" >&2
      exit 1
    fi
  fi
fi

create_bare_hub "$workspace_root" "$source_repo" main

if git --git-dir="$workspace_root/.bare" remote get-url origin >/dev/null 2>&1; then
  git --git-dir="$workspace_root/.bare" remote set-url origin "$origin_repo"
else
  git --git-dir="$workspace_root/.bare" remote add origin "$origin_repo"
fi

configure_git_identity

if ! GIT_TERMINAL_PROMPT=0 \
    GIT_ASKPASS=/bin/false \
    SSH_ASKPASS=/bin/false \
    git --git-dir="$workspace_root/.bare" fetch "$source_repo" "refs/heads/$install_branch:refs/remotes/origin/$install_branch" >/dev/null 2>&1; then
  printf 'refused: unable to access source repo non-interactively (verify public HTTPS URL and repository visibility)\n' >&2
  exit 1
fi

if ! git --git-dir="$workspace_root/.bare" show-ref --verify --quiet "refs/heads/$install_branch" && \
   git --git-dir="$workspace_root/.bare" show-ref --verify --quiet "refs/remotes/origin/$install_branch"; then
  git --git-dir="$workspace_root/.bare" branch "$install_branch" "origin/$install_branch" >/dev/null 2>&1 || true
fi

if ! git --git-dir="$workspace_root/.bare" show-ref --verify --quiet "refs/heads/$install_branch"; then
  printf 'refused: origin/%s is required for bootstrap\n' "$install_branch" >&2
  exit 1
fi

if [ ! -e "$workspace_root/main/.envrc" ]; then
  "$script_dir/lib/worktree-env.sh" "$workspace_root/main" hub >/dev/null
fi

mkdir -p "$home_dir/.ssh"
mkdir -p "$tool_state_dir"
run_tool_installer "$tool_state_dir/pyenv.installed" "$pyenv_install_command"

if [ "$install_branch" = "main" ]; then
  install_dir="$workspace_root/main"
else
  install_dir="$workspace_root/work/$install_branch"
  if worktree_attached_to_bare "$install_dir" "$workspace_root/.bare"; then
    :
  else
    mkdir -p "$(dirname "$install_dir")"
    git --git-dir="$workspace_root/.bare" worktree add "$install_dir" "$install_branch" >/dev/null
  fi
  mkdir -p "$workspace_root/state/hub/work/$install_branch" "$workspace_root/tmp/hub/work/$install_branch"
  if [ ! -e "$install_dir/.envrc" ]; then
    "$script_dir/lib/worktree-env.sh" "$install_dir" hub >/dev/null
  fi
fi

if worktree_is_clean_for_ff "$install_dir" &&
   git --git-dir="$workspace_root/.bare" show-ref --verify --quiet "refs/remotes/origin/$install_branch"; then
  git -C "$install_dir" merge --ff-only "origin/$install_branch" >/dev/null
fi

if [ ! -x "$install_dir/install.sh" ]; then
  chmod +x "$install_dir/install.sh"
fi

HUB_INSTALL_BRANCH="$install_branch" HUB_INSTALL_BRANCH_DIR="$install_dir" "$install_dir/install.sh"

refresh_managed_direnv_trust "$install_dir" "$workspace_root" provision

printf 'ok: provisioned top-level workspace at %s\n' "$workspace_root"
