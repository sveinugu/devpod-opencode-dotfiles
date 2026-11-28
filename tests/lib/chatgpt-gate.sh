#!/usr/bin/env bash
# Shared fixture for the ChatGPT gate tests (spec gates S1 and S3).
# Source after context-guards.sh, in a pod-outside-nono test.
#
# The fixture uses the deployed profile template, generator, launch helper,
# header helper, setpriv, nono and opencode-raw. It runs the generator as the
# test operator and uses the constrained sudo launch helper. It points the
# ChatGPT route at a local TLS stand-in and grants only the temporary probe
# and result directories. All credential values are synthetic.
#
# Children of the launch helper must be named opencode-raw; gate probes are
# small scripts with that name. They run as the agent user inside nono.

gate_deployed_launch_helper=/usr/local/libexec/dotfiles-launch-opencode-nono
gate_deployed_generator=/usr/local/libexec/dotfiles-generate-nono-profile
gate_deployed_header_helper=/usr/local/libexec/dotfiles-chatgpt-headers
gate_deployed_template=/etc/nono/profiles/devspace-opencode-secure.jsonc
gate_runtime_path=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

gate_fail() {
  printf 'FAIL %s: %s\n' "$gate_test_name" "$1" >&2
  exit 1
}

# The gates need a hub-provisioned root outside the profile's broad grants.
gate_configure_temp_root() {
  export TEMP='/var/lib/vscode-agent-shared-tmp'
  export TMP="$TEMP"
  export TMPDIR="$TEMP"
}

# gate_setup <test name> <hold seconds>: hold > 0 makes each header request
# keep a process with the session alive for that long, so isolation scans are
# deterministic. The held process then runs the deployed header helper.
gate_setup() {
  gate_test_name="$1"
  local hold="$2"
  local path
  for path in "$gate_deployed_launch_helper" "$gate_deployed_generator" "$gate_deployed_header_helper" \
      /usr/local/bin/nono /usr/bin/setpriv /usr/local/bin/opencode-raw; do
    [ -x "$path" ] || gate_fail "deployed $path is missing; rebuild and redeploy the image first"
  done
  [ -r "$gate_deployed_template" ] || gate_fail "deployed profile template is missing"
  command -v openssl >/dev/null || gate_fail "openssl is required"

  gate_agent_uid="$(id -u agent)" && gate_agent_gid="$(id -g agent)" || gate_fail "agent user not found"

  gate_configure_temp_root
  local temp_root
  temp_root="$(context_resolve_temp_root_workspace_or_fail "$gate_test_name")"
  temp_root="$(realpath -e "$temp_root")" || gate_fail "temporary root must exist"
  case "$temp_root" in
    /var/lib/vscode-agent-shared-tmp|/var/lib/vscode-agent-shared-tmp/*) ;;
    *) gate_fail "TEMP/TMP/TMPDIR must select /var/lib/vscode-agent-shared-tmp" ;;
  esac
  [ ! -L "$temp_root/tests" ] || gate_fail "temporary tests directory must not be a symlink"
  mkdir -p "$temp_root/tests"
  [ ! -L "$temp_root/tests" ] || gate_fail "temporary tests directory must not be a symlink"
  setfacl -m u:agent:--x "$temp_root/tests"
  gate_tmp="$(context_make_test_tmpdir "$temp_root" "$gate_test_name")"
  gate_upstream_pid=''
  gate_cleanup_profile=''
  gate_passed=false
  trap gate_cleanup_on_exit EXIT

  # Agent-writable test areas. Protected nono state cannot be removed by the sandbox.
  chmod 0755 "$gate_tmp"
  mkdir -p "$gate_tmp/work" "$gate_tmp/results" "$gate_tmp/home/.config" "$gate_tmp/home/.cache" \
    "$gate_tmp/home/.local/share" "$gate_tmp/home/.local/state" "$gate_tmp/bin" "$gate_tmp/fixture/profiles"
  chmod 0777 "$gate_tmp/work" "$gate_tmp/results" "$gate_tmp/home" "$gate_tmp/home/.config" "$gate_tmp/home/.cache" \
    "$gate_tmp/home/.local" "$gate_tmp/home/.local/share" "$gate_tmp/home/.local/state"
  chmod 0755 "$gate_tmp/bin" "$gate_tmp/fixture" "$gate_tmp/fixture/profiles"

  # This state is synthetic and belongs to the test operator, not the real
  # agent home. Keep it protected from the sandbox while allowing cleanup.
  mkdir -p "$gate_tmp/home/.local/state/nono"
  chmod 0700 "$gate_tmp/home/.local/state/nono"
  setfacl -m u:agent:rwx "$gate_tmp/home/.local/state/nono"
  setfacl -d -m u:agent:rwx,u:vscode:rwx "$gate_tmp/home/.local/state/nono"

  # The deployed agent pack keeps its ownership and lockfile. The test only
  # links to it; it must not install, update, or modify the agent's pack.
  mkdir -p "$gate_tmp/home/.config/nono"
  ln -s /home/agent/.config/nono/packages "$gate_tmp/home/.config/nono/packages"

  gate_real="synthetic-real-$(openssl rand -hex 16)"
  gate_real_re="synthetic-rea[l]-${gate_real#synthetic-real-}"
  gate_account="synthetic-account-$(openssl rand -hex 4)"
  gate_marker="GATE_OK_$(openssl rand -hex 4)"
  gate_log="$gate_tmp/fixture/upstream.jsonl"
  : >"$gate_log"

  local f="$gate_tmp/fixture"
  openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=chatgpt-gate-ca -keyout "$f/ca-key.pem" -out "$f/ca.pem" 2>/dev/null
  openssl req -newkey rsa:2048 -nodes -subj /CN=localhost -keyout "$f/key.pem" -out "$f/leaf.csr" 2>/dev/null
  printf '%s\n' 'basicConstraints=critical,CA:FALSE' 'keyUsage=critical,digitalSignature,keyEncipherment' \
    'extendedKeyUsage=serverAuth' 'subjectAltName=DNS:localhost,IP:127.0.0.1' >"$f/leaf.ext"
  openssl x509 -req -in "$f/leaf.csr" -CA "$f/ca.pem" -CAkey "$f/ca-key.pem" -CAcreateserial \
    -days 1 -sha256 -extfile "$f/leaf.ext" -out "$f/cert.pem" 2>/dev/null
  chmod 0644 "$f/ca.pem"
  chmod 0600 "$f/key.pem" "$f/ca-key.pem"

  local port
  port="$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')"
  gate_base="https://localhost:$port/backend-api/codex"
  GATE_REAL="$gate_real" GATE_ACCOUNT="$gate_account" GATE_MARKER="$gate_marker" \
    python3 -I "$repo_root/tests/lib/chatgpt_gate_upstream.py" "$port" "$f/cert.pem" "$f/key.pem" "$gate_log" &
  gate_upstream_pid=$!
  sleep 1
  kill -0 "$gate_upstream_pid" 2>/dev/null || gate_fail "local upstream did not start"

  python3 -I - "$gate_deployed_template" "$f/template.json" "$gate_base" "$f/ca.pem" "$hold" "$gate_deployed_header_helper" "$gate_tmp" <<'PY' || gate_fail "could not derive the gate template"
import json
import os
import sys

template, output, base, ca, hold, helper, temp = sys.argv[1:]
with open(template, encoding='utf-8') as fh:
    profile = json.load(fh)
filesystem = profile.setdefault('filesystem', {})
filesystem.setdefault('allow', []).extend(os.path.join(temp, name) for name in ('work', 'results'))
filesystem.setdefault('read', []).append(os.path.join(temp, 'bin'))
route = profile['network']['custom_credentials']['openai-chatgpt']
route['upstream'] = base
route['tls_ca'] = ca
if float(hold) > 0:
    profile['credential_capture']['openai_chatgpt']['command'] = ['/bin/sh', '-c', f'sleep {hold}; exec {helper}']
with open(output, 'w', encoding='utf-8') as fh:
    json.dump(profile, fh, indent=2)
PY
  printf '{"enabled_providers":["openai-chatgpt"],"provider":{}}\n' >"$f/runtime.json"
  chmod 0644 "$f/template.json" "$f/runtime.json"
  gate_cleanup_profile="$(gate_profile -)"
}

# gate_session <seconds until expiry>: prints a synthetic session value.
gate_session() {
  printf '{"access":"%s","account_id":"%s","expires_at":%s}' "$gate_real" "$gate_account" "$(( $(date +%s) + $1 ))"
}

# gate_profile <session|->: generates a runtime profile through the deployed generator.
gate_profile() {
  if [ "$1" = - ]; then
    env -u OPENAI_CHATGPT_SESSION "$gate_deployed_generator" --template "$gate_tmp/fixture/template.json" \
      --runtime "$gate_tmp/fixture/runtime.json" --output-dir "$gate_tmp/fixture/profiles"
  else
    OPENAI_CHATGPT_SESSION="$1" "$gate_deployed_generator" --template "$gate_tmp/fixture/template.json" \
      --runtime "$gate_tmp/fixture/runtime.json" --output-dir "$gate_tmp/fixture/profiles"
  fi
}

# gate_probe <name> <script>: installs a probe as an opencode-raw executable; prints its path.
gate_probe() {
  mkdir -p "$gate_tmp/bin/$1"
  chmod 0755 "$gate_tmp/bin/$1"
  printf '%s\n' "$2" >"$gate_tmp/bin/$1/opencode-raw"
  chmod 0755 "$gate_tmp/bin/$1/opencode-raw"
  printf '%s\n' "$gate_tmp/bin/$1/opencode-raw"
}

# gate_launch <session|-> <profile> <raw binary> <config content> <stdout> <stderr> [args...]
# Launches through the deployed launch helper, exactly as the wrapper does.
gate_launch() {
  local session="$1" profile="$2" raw="$3" config="$4" out="$5" err="$6"
  shift 6
  local h="$gate_tmp/home"
  local status=0
  (if [ "$session" = - ]; then
     unset OPENAI_CHATGPT_SESSION
   else
     export OPENAI_CHATGPT_SESSION="$session"
   fi
   cd "$gate_tmp/work" && timeout -k 5 240 sudo -n -- "$gate_deployed_launch_helper" \
    --setpriv-binary /usr/bin/setpriv --nono-binary /usr/local/bin/nono --profile "$profile" \
    --agent-uid "$gate_agent_uid" --agent-gid "$gate_agent_gid" \
    --runtime-home "$h" --runtime-xdg-config-home "$h/.config" --runtime-xdg-cache-home "$h/.cache" \
    --runtime-xdg-data-home "$h/.local/share" --runtime-xdg-state-home "$h/.local/state" \
    --opencode-xdg-state-home "$h/.local/state" --runtime-path "$gate_runtime_path" \
    --runtime-bash-env "$repo_root/.config/opencode/bash_env.sh" --opencode-config-content "$config" \
    --raw-opencode-binary "$raw" -- "$@" </dev/null >"$out" 2>"$err") || status=$?
  if [ "$status" -ne 0 ]; then
    printf 'Gate launch failed (status %s); stderr follows:\n' "$status" >&2
    cat "$err" >&2
  fi
  return "$status"
}

gate_hits() { wc -l <"$gate_log" | tr -d ' '; }
gate_count() { grep -c "$1" "$gate_log" || true; }

gate_check_count=0
gate_check() {
  if [ "$2" = "$3" ]; then
    printf 'PASS %s (%s)\n' "$1" "$3"
  else
    printf 'FAIL %s: expected %s, got %s\n' "$1" "$2" "$3"
    gate_check_count=$((gate_check_count + 1))
  fi
}

# Fails the test when the real token reached any file under the test tree outside the fixture.
gate_check_no_leak() {
  local probe leaks status=0
  probe="$(gate_probe leak-scan '#!/bin/sh
set -eu
R="$1"; H="$2"; W="$3"; PAT="$4"
# nono state is protected from this sandbox; verify that before excluding it.
if ls "$H/.local/state/nono" >/dev/null 2>&1; then
  echo "protected nono state is readable" >&2
  exit 1
fi
: >"$R/leak-scan-files"
for dir in "$W" "$R" "$H/.opencode" "$H/.config/opencode" "$H/.cache" \
  "$H/.local/share/opencode" "$H/.local/share/opentui" "$H/.local/state/opencode"; do
  if [ -d "$dir" ]; then
    find "$dir" -type f -print >>"$R/leak-scan-files"
  fi
done
matches=0
while IFS= read -r file; do
  status=0
  grep -qE -- "$PAT" "$file" || status=$?
  case "$status" in
    0) matches=$((matches + 1)) ;;
    1) ;;
    *) echo "could not scan $file" >&2; exit 1 ;;
  esac
done <"$R/leak-scan-files"
printf "%s\n" "$matches" >"$R/leak-scan-count"
')"
  gate_launch - "$gate_cleanup_profile" "$probe" '{}' "$gate_tmp/leak-scan.out" "$gate_tmp/leak-scan.err" \
    "$gate_tmp/results" "$gate_tmp/home" "$gate_tmp/work" "$gate_real_re" || \
    gate_fail "could not scan sandbox-visible files for the synthetic token"
  gate_check "real token absent from sandbox-visible files" 0 "$(cat "$gate_tmp/results/leak-scan-count")"

  grep -lF -- "$gate_real" "$gate_tmp"/*.out "$gate_tmp"/*.err >"$gate_tmp/leak-paths" || status=$?
  [ "$status" -le 1 ] || gate_fail "could not scan gate outputs for the synthetic token"
  leaks="$(wc -l <"$gate_tmp/leak-paths" | tr -d ' ')"
  gate_check "real token absent from gate outputs" 0 "$leaks"
}

gate_finish() {
  if [ "$gate_check_count" -eq 0 ]; then
    gate_passed=true
  else
    printf 'FAIL %s: %s check(s) failed\n' "$gate_test_name" "$gate_check_count" >&2
    exit 1
  fi
}

# The sandbox removes only its granted test files. Protected nono state remains
# inaccessible to the sandbox and must also be removed before the test passes.
gate_cleanup() {
  local cleanup_status=0
  [ -z "${gate_upstream_pid:-}" ] || kill "$gate_upstream_pid" 2>/dev/null || true
  if [ -n "${gate_cleanup_profile:-}" ] && [ -d "${gate_tmp:-}" ]; then
    local remover
    remover="$(gate_probe cleanup '#!/bin/sh
set -eu
for dir in "$@"; do
  if [ -d "$dir" ]; then
    find "$dir" -mindepth 1 -depth -delete
  fi
done')"
    gate_launch - "$gate_cleanup_profile" "$remover" '{}' "$gate_tmp/cleanup.out" "$gate_tmp/cleanup.err" \
      "$gate_tmp/work" "$gate_tmp/results" "$gate_tmp/home/.opencode" "$gate_tmp/home/.config/opencode" \
      "$gate_tmp/home/.cache" "$gate_tmp/home/.local/share/opencode" "$gate_tmp/home/.local/share/opentui" \
      "$gate_tmp/home/.local/state/opencode" || cleanup_status=1
  fi
  if [ -n "${gate_tmp:-}" ]; then
    rm -rf "$gate_tmp" || {
      printf 'FAIL %s: could not remove %s\n' "${gate_test_name:-chatgpt gate}" "$gate_tmp" >&2
      cleanup_status=1
    }
  fi
  return "$cleanup_status"
}

gate_cleanup_on_exit() {
  local status=$?
  trap - EXIT
  gate_cleanup || status=1
  if [ "$status" -eq 0 ] && [ "${gate_passed:-false}" = true ]; then
    printf 'PASS %s\n' "$gate_test_name"
  fi
  exit "$status"
}
