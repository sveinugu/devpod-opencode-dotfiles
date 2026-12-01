#!/usr/bin/env bash
set -euo pipefail

# Exercise the generated production profile and the real OpenCode binary.
# A synthetic credential activates the proxy; no local Copilot login is used.
fail() {
  printf 'FAIL test_copilot_provider_discovery: %s\n' "$1" >&2
  exit 1
}

repo_root="$(git rev-parse --show-toplevel)"
source "$repo_root/tests/lib/context-guards.sh"
require_pod_outside_nono_test 'test_copilot_provider_discovery'

temp_root="$(context_resolve_temp_root_workspace_or_fail 'test_copilot_provider_discovery')"
tmp_root="$(context_make_test_tmpdir "$temp_root" 'test_copilot_provider_discovery')"
trap 'rm -rf "$tmp_root"' EXIT

generator="$repo_root/scripts/lib/generate-nono-profile.py"
template="$repo_root/.config/nono/profiles/devspace-opencode-secure.jsonc"
nono_bin="${HUB_NONO_BIN:-nono}"
raw_opencode="${OPENCODE_RAW_BINARY:-/usr/local/bin/opencode-raw}"
synthetic_token='COPILOT_SYNTHETIC_CREDENTIAL_MUST_NOT_REACH_SANDBOX'
[ -x "$raw_opencode" ] || fail 'raw OpenCode binary is not executable'
command -v "$nono_bin" >/dev/null || fail 'nono is not available'
[ -d "${XDG_CONFIG_HOME:-$HOME/.config}/nono/packages/nolabs-ai/opencode-v1" ] || fail 'verified nolabs-ai/opencode-v1 pack is not installed in this operator runtime; test will not install it'
mkdir -p "$tmp_root/home" "$tmp_root/enabled" "$tmp_root/disabled" "$tmp_root/agents"

printf '%s\n' '{"enabled_providers":["github-copilot"],"provider":{}}' >"$tmp_root/enabled.json"
printf '%s\n' '{"enabled_providers":[],"provider":{}}' >"$tmp_root/disabled.json"
enabled_profile="$(env -u OPENAI_CHATGPT_SESSION python3 "$generator" --template "$template" --runtime "$tmp_root/enabled.json" --output-dir "$tmp_root/enabled")" || fail 'enabled profile generation failed'
disabled_profile="$(env -u OPENAI_CHATGPT_SESSION python3 "$generator" --template "$template" --runtime "$tmp_root/disabled.json" --output-dir "$tmp_root/disabled")" || fail 'disabled profile generation failed'

python3 - "$enabled_profile" "$disabled_profile" <<'PY' || fail 'Copilot route did not follow provider enablement'
import json
import sys

for path, expected in ((sys.argv[1], True), (sys.argv[2], False)):
    with open(path, encoding='utf-8') as f:
        network = json.load(f)['network']
    assert ('github-copilot' in network['credentials']) == expected
    assert ('github-copilot' in network['custom_credentials']) == expected
PY

# Supply the synthetic credential only to the proxy supervisor.
run_in_profile() {
  local profile="$1"
  shift
  ( cd "$tmp_root" && env -u GITHUB_TOKEN -u OPENCODE_AUTH_CONTENT -u OPENCODE_CONFIG -u OPENCODE_CONFIG_DIR -u OPENCODE_CONFIG_CONTENT \
      COPILOT_GITHUB_TOKEN="$synthetic_token" \
      "$nono_bin" run --profile "$profile" --allow "$tmp_root" -- "$@" </dev/null )
}

for state in enabled disabled; do
  if [ "$state" = enabled ]; then profile="$enabled_profile"; else profile="$disabled_profile"; fi
  run_in_profile "$profile" /bin/sh -c '
    if env | /bin/grep -F "COPILOT_SYNTHETIC_CREDENTIAL_MUST_NOT_REACH_SANDBOX" >/dev/null ||
       /usr/bin/tr "\000" "\n" </proc/self/environ | /bin/grep -F "COPILOT_SYNTHETIC_CREDENTIAL_MUST_NOT_REACH_SANDBOX" >/dev/null; then
      exit 1
    fi
    if [ "$1" = enabled ]; then
      [ -n "${COPILOT_GITHUB_TOKEN:-}" ] || exit 2
    else
      [ -z "${COPILOT_GITHUB_TOKEN:-}" ] || exit 3
    fi
  ' sh "$state" || fail "$state sandbox credential/placeholder probe failed"
done

config="$(python3 "$repo_root/scripts/lib/opencode-config-content.py" --runtime "$tmp_root/enabled.json" \
  --overrides "$tmp_root/no-overrides.json" --agents-dir "$tmp_root/agents")" || fail 'launch config generation failed'
if ! run_in_profile "$enabled_profile" /usr/bin/env \
    HOME="$tmp_root/home" XDG_CONFIG_HOME="$tmp_root/home/config" \
    XDG_DATA_HOME="$tmp_root/home/data" XDG_CACHE_HOME="$tmp_root/home/cache" \
    OPENCODE_CONFIG_CONTENT="$config" "$raw_opencode" models github-copilot --pure >"$tmp_root/models.out" 2>"$tmp_root/models.err"; then
  if grep -qi 'provider not found' "$tmp_root/models.out" "$tmp_root/models.err"; then
    fail 'enabled Copilot provider discovery: Provider not found'
  fi
  fail 'enabled Copilot provider discovery failed (opencode models returned nonzero)'
fi
if ! grep -q '^github-copilot/' "$tmp_root/models.out"; then
  fail 'enabled Copilot provider discovery returned no Copilot models'
fi

printf 'PASS test_copilot_provider_discovery\n'
