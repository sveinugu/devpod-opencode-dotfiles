#!/usr/bin/env bash
set -euo pipefail

install_link_path() {
  local source_path="$1"
  local link_path="$2"
  local run_as_user="${3:-}"
  local link_parent_dir=''

  link_parent_dir="$(dirname "$link_path")"

  if [ "$dry_run" = true ]; then
    if [ -n "$run_as_user" ]; then
      printf 'DRY-RUN sudo -n -u %s ln -sfn %s %s\n' "$run_as_user" "$source_path" "$link_path"
    else
      printf 'DRY-RUN ln -sfn %s %s\n' "$source_path" "$link_path"
    fi
    return 0
  fi

  if [ -n "$run_as_user" ]; then
    if ! command -v sudo >/dev/null 2>&1; then
      printf 'refused: sudo is required to link %s as user %s\n' "$link_path" "$run_as_user" >&2
      exit 1
    fi

    sudo -n -u "$run_as_user" /usr/bin/mkdir -p "$link_parent_dir"
    sudo -n -u "$run_as_user" /usr/bin/rm -rf "$link_path"
    sudo -n -u "$run_as_user" /usr/bin/ln -sfn "$source_path" "$link_path"
    return 0
  fi

  if [ -e "$link_path" ] && [ ! -L "$link_path" ]; then
    rm -rf "$link_path"
  fi

  mkdir -p "$link_parent_dir"
  ln -sfn "$source_path" "$link_path"
}

install_plugin() {
  local repo_url="$1"
  local dest_path="$2"

  if [ "$dry_run" = true ]; then
    printf 'DRY-RUN git clone %s %s\n' "$repo_url" "$dest_path"
    return 0
  fi

  if [ ! -d "$dest_path" ]; then
    git clone "$repo_url" "$dest_path"
  else
    printf '%s already installed, skipping.\n' "$(basename "$dest_path")"
  fi
}

install_rebuild_project_skills() {
  local helper="$source_root/scripts/lib/install/install-project-skills.sh"

  if [ ! -x "$helper" ]; then
    printf 'missing project skill installer helper: %s\n' "$helper" >&2
    exit 1
  fi

  if [ "$dry_run" = true ]; then
    DRY_RUN=true bash "$helper" "$source_root"
    return 0
  fi

  bash "$helper" "$source_root"
}

install_global_opencode_skill() {
  local skill_name="$1"
  local opencode_config_dir="$home_dir/.config/opencode"
  local skill_source="wondelai/skills/$skill_name"
  local staging_dir=''

  if [ "$dry_run" = true ]; then
    printf 'DRY-RUN (stage npx -y skills add %s -y; copy to %s/skills/%s)\n' "$skill_source" "$opencode_config_dir" "$skill_name"
    return 0
  fi

  staging_dir="$(mktemp -d)"
  (
    trap 'rm -rf "$staging_dir"' EXIT
    cd "$staging_dir"
    npx -y skills add "$skill_source" -y

    local staged_skill_dir="$staging_dir/.agents/skills/$skill_name"
    local global_skill_dir="$opencode_config_dir/skills/$skill_name"
    if [ ! -f "$staged_skill_dir/SKILL.md" ]; then
      printf 'refused: fetched skill is missing SKILL.md: %s\n' "$staged_skill_dir" >&2
      exit 1
    fi

    mkdir -p "$opencode_config_dir/skills"
    rm -rf "$global_skill_dir"
    cp -R "$staged_skill_dir" "$global_skill_dir"
    if [ -d "${HUB_NONO_RUNTIME_HOME:-/home/agent}" ] && [ "${HUB_NONO_RUNTIME_HOME:-/home/agent}" != "$home_dir" ]; then
      find "$global_skill_dir" -type d -exec setfacl -m "u:${HUB_NONO_AGENT_USER:-agent}:rwx" {} +
    fi
  )
}

install_global_opencode_skills() {
  install_global_opencode_skill pragmatic-programmer
  install_global_opencode_skill clean-code
}

install_refresh_harness_installs() {
  local helper="$source_root/scripts/lib/install/run-harness-installs.sh"

  if [ ! -x "$helper" ]; then
    printf 'missing harness install runner helper: %s\n' "$helper" >&2
    exit 1
  fi

  if [ "$dry_run" = true ]; then
    printf 'DRY-RUN (cd %s && %s)\n' "$source_root" "$helper"
    DRY_RUN=true bash "$helper" "$source_root"
    return 0
  fi

  bash "$helper" "$source_root"
}

# Regenerate this checkout's provider runtime files from the read-only manifest
# that provision writes from HUB_ENABLED_PROVIDERS in the host .env. Installing
# another branch in the pod then keeps the host's provider selection.
install_sync_provider_runtime() {
  local manifest="$install_env_dir/provider-enablement.json"
  local sync_cmd="$source_root/bin/sync-provider-enablement"
  local opencode_dir="$source_root/.config/opencode"

  if [ ! -f "$manifest" ]; then
    printf 'warning: no provider enablement at %s; run devspace run-pipeline provision on the host\n' "$manifest" >&2
    return 0
  fi

  if [ "$dry_run" = true ]; then
    printf 'DRY-RUN %s --manifest %s --policy %s/provider-policy.jsonc --runtime-output %s/provider-runtime.json --verification-output %s/provider-verification.json\n' \
      "$sync_cmd" "$manifest" "$opencode_dir" "$opencode_dir" "$opencode_dir"
    return 0
  fi

  printf 'generating provider runtime from %s...\n' "$manifest"
  (cd "$source_root" && "$sync_cmd" --manifest "$manifest" --policy "$opencode_dir/provider-policy.jsonc" \
    --runtime-output "$opencode_dir/provider-runtime.json" --verification-output "$opencode_dir/provider-verification.json") >/dev/null
}

install_ensure_oh_my_zsh() {
  if [ ! -f "$oh_my_zsh_dir/oh-my-zsh.sh" ]; then
    if [ -d "$oh_my_zsh_dir" ]; then rm -rf "$oh_my_zsh_dir"; fi
    if [ "$dry_run" = true ]; then
      printf 'DRY-RUN install oh-my-zsh to %s\n' "$oh_my_zsh_dir"
    else
      printf 'installing oh-my-zsh...\n'
      tmp_installer="$(mktemp)"
      if ! curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh -o "$tmp_installer"; then
        printf 'failed to download oh-my-zsh installer\n' >&2
        rm -f "$tmp_installer"
        exit 1
      fi
      zsh "$tmp_installer" "" --unattended --skip-chsh
      rm -f "$tmp_installer"
    fi
  fi
}

install_materialize() {
  local agent_user=''
  local agent_home=''

  install_ensure_oh_my_zsh

  mkdir -p "$home_dir/.config"
  mkdir -p "$zsh_custom/themes" "$zsh_custom/plugins"

  install_link_path "$source_root/.zshrc" "$home_dir/.zshrc"
  install_link_path "$source_root/.zprofile" "$home_dir/.zprofile"

  printf 'installing workspace navigation package...\n'
  install_link_path "$source_root/.config/shell/workspace-navigation.zsh" "$home_dir/.config/shell/workspace-navigation.zsh"

  install_plugin "https://github.com/reobin/typewritten" "$zsh_custom/themes/typewritten"
  install_plugin "https://github.com/zsh-users/zsh-syntax-highlighting" "$zsh_custom/plugins/zsh-syntax-highlighting"
  install_plugin "https://github.com/zsh-users/zsh-autosuggestions" "$zsh_custom/plugins/zsh-autosuggestions"

  install_link_path "$source_root/.config/opencode" "$home_dir/.config/opencode"
  agent_user="${HUB_NONO_AGENT_USER:-agent}"
  agent_home="${HUB_NONO_RUNTIME_HOME:-/home/agent}"
  if [ -d "$agent_home" ] && [ "$agent_home" != "$home_dir" ]; then
    install_link_path "$source_root/.config/opencode" "$agent_home/.config/opencode" "$agent_user"
  fi
  install_link_path "$source_root/.config/nono" "$home_dir/.config/nono"

  install_rebuild_project_skills
  install_global_opencode_skills
  install_refresh_harness_installs
  install_sync_provider_runtime

  printf 'ok: dotfiles applied from %s\n' "$source_root"
}
