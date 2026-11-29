#!/usr/bin/env bash
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
source "$repo_root/tests/lib/context-guards.sh"
require_pod_inside_nono_test 'test_chatgpt_gate_fixture_home'
source "$repo_root/tests/lib/chatgpt-gate.sh"

temp_root="$(context_resolve_temp_root_workspace_or_fail 'test_chatgpt_gate_fixture_home')"
gate_tmp="$(context_make_test_tmpdir "$temp_root" 'chatgpt-gate-fixture-home')"
trap 'rm -rf "$gate_tmp"' EXIT
mkdir -p "$gate_tmp/home/.local/state/nono"
chmod 0700 "$gate_tmp/home/.local/state/nono"
gate_prepare_app_directories

for path in .opencode .cache/opencode .config/opencode .local/share/opencode \
    .local/share/opentui .local/state/opencode; do
  [ -d "$gate_tmp/home/$path" ] || { printf 'FAIL missing app directory: %s\n' "$path" >&2; exit 1; }
  [ "$(context_stat_mode "$gate_tmp/home/$path")" = 777 ] || {
    printf 'FAIL app directory not writable by sandbox agent: %s\n' "$path" >&2; exit 1;
  }
done
[ "$(context_stat_mode "$gate_tmp/home/.local/state/nono")" = 700 ] || {
  printf 'FAIL fixture changed protected nono state permissions\n' >&2; exit 1;
}
printf 'PASS test_chatgpt_gate_fixture_home\n'
