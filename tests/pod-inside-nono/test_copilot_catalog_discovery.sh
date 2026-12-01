#!/usr/bin/env bash
set -euo pipefail

# Exercise the real OpenCode binary and launch-config helper with the bundled
# catalog and a controlled catalog. Credentials and the cached catalog are synthetic.
fail() { printf 'FAIL test_copilot_catalog_discovery: %s\n' "$1" >&2; exit 1; }

repo_root="$(git rev-parse --show-toplevel)"
source "$repo_root/tests/lib/context-guards.sh"
require_pod_inside_nono_test 'test_copilot_catalog_discovery'
temp_root="$(context_resolve_temp_root_workspace_or_fail 'test_copilot_catalog_discovery')"
tmp_root="$(context_make_test_tmpdir "$temp_root" 'test_copilot_catalog_discovery')"
trap 'rm -rf "$tmp_root"' EXIT
raw="${OPENCODE_RAW_BINARY:-/usr/local/bin/opencode-raw}"
[ -x "$raw" ] || fail 'raw OpenCode binary is unavailable'
mkdir -p "$tmp_root/home" "$tmp_root/agents"

cat >"$tmp_root/catalog.json" <<'JSON'
{"github-copilot":{"id":"github-copilot","name":"GitHub Copilot","env":["COPILOT_GITHUB_TOKEN"],"npm":"@ai-sdk/github-copilot","models":{"fixture-model":{"id":"fixture-model","name":"Fixture model","release_date":"2026-01-01","attachment":false,"reasoning":false,"temperature":true,"tool_call":true,"limit":{"context":8192,"output":1024}}}}}
JSON
cat >"$tmp_root/runtime.json" <<'JSON'
{"enabled_providers":["github-copilot"],"provider":{}}
JSON

run_models() {
  local catalog="$1" config="$2" token_name="$3"
  local -a catalog_env=()
  [ "$catalog" = bundled ] || catalog_env=(OPENCODE_MODELS_PATH="$tmp_root/catalog.json")
  (cd "$tmp_root" && env -u GITHUB_TOKEN -u COPILOT_GITHUB_TOKEN -u GH_TOKEN -u GITHUB_COPILOT_TOKEN \
    -u OPENCODE_AUTH_CONTENT -u OPENCODE_CONFIG -u OPENCODE_CONFIG_DIR -u OPENCODE_MODELS_PATH -u OPENCODE_MODELS_URL \
    HOME="$tmp_root/home" XDG_CONFIG_HOME="$tmp_root/home/config" XDG_DATA_HOME="$tmp_root/home/data" \
    XDG_CACHE_HOME="$tmp_root/home/cache" XDG_STATE_HOME="$tmp_root/home/state" \
    OPENCODE_DISABLE_MODELS_FETCH=true OPENCODE_CONFIG_CONTENT="$config" "${catalog_env[@]}" \
    "$token_name=synthetic-placeholder" timeout 60 "$raw" models github-copilot --pure)
}

old_config='{"enabled_providers":["github-copilot"],"provider":{}}'
if run_models cached "$old_config" GITHUB_TOKEN >"$tmp_root/old.out" 2>&1; then
  fail 'old launch configuration unexpectedly discovered the controlled catalog'
fi
grep -qi 'provider not found' "$tmp_root/old.out" || fail 'old launch configuration failed for a reason other than provider discovery'

config="$(python3 "$repo_root/scripts/lib/opencode-config-content.py" --runtime "$tmp_root/runtime.json" \
  --overrides "$tmp_root/no-overrides.json" --agents-dir "$tmp_root/agents")" || fail 'launch config generation failed'

cat >"$tmp_root/allowlist.json" <<'JSON'
{"enabled_providers":["github-copilot"],"provider":{"github-copilot":{"whitelist":["fixture-model"]}}}
JSON
allowlist_config="$(python3 "$repo_root/scripts/lib/opencode-config-content.py" --runtime "$tmp_root/allowlist.json" \
  --overrides "$tmp_root/no-overrides.json" --agents-dir "$tmp_root/agents")" || fail 'allowlist config generation failed'
python3 - "$allowlist_config" <<'PY' || fail 'Copilot override must preserve the model allowlist'
import json, sys
assert json.loads(sys.argv[1])['provider']['github-copilot'] == {'env': ['COPILOT_GITHUB_TOKEN'], 'whitelist': ['fixture-model']}
PY
printf '%s\n' '{"enabled_providers":[],"provider":{}}' >"$tmp_root/disabled.json"
disabled_config="$(python3 "$repo_root/scripts/lib/opencode-config-content.py" --runtime "$tmp_root/disabled.json" \
  --overrides "$tmp_root/no-overrides.json" --agents-dir "$tmp_root/agents")" || fail 'disabled config generation failed'
python3 - "$disabled_config" <<'PY' || fail 'disabled Copilot must not get a provider override'
import json, sys
assert 'github-copilot' not in json.loads(sys.argv[1])['provider']
PY

run_models bundled "$config" COPILOT_GITHUB_TOKEN >"$tmp_root/bundled.out" 2>&1 || fail 'generated launch config did not discover Copilot with the bundled catalog'
grep -Fx 'github-copilot/claude-fable-5' "$tmp_root/bundled.out" >/dev/null || fail 'bundled catalog model missing'
run_models cached "$config" COPILOT_GITHUB_TOKEN >"$tmp_root/cached.out" 2>&1 || fail 'generated launch config did not discover Copilot with the controlled catalog'
grep -Fx 'github-copilot/fixture-model' "$tmp_root/cached.out" >/dev/null || fail 'controlled catalog model missing'

printf 'PASS test_copilot_catalog_discovery\n'
