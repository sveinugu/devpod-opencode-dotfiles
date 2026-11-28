#!/usr/bin/env bash
# Run as the test operator, after the sandboxed test has stopped.

shared_tmp_cleanup() (
  local fixture="$1"
  local root='/var/lib/vscode-agent-shared-tmp'
  local name="${fixture##*/}"
  local slot="$root/.cleanup"
  local lock_fd

  if [ "$fixture" != "$root/tests/$name" ] || [[ ! "$name" =~ ^test_[A-Za-z0-9_.-]+-[A-Za-z0-9]{6}$ ]]; then
    printf 'refused: invalid shared test fixture: %s\n' "$fixture" >&2
    return 1
  fi
  exec {lock_fd}<"$root" || return 1
  if ! flock -w 30 "$lock_fd"; then
    printf 'refused: timed out waiting for the shared cleanup lock\n' >&2
    return 1
  fi
  if [ -e "$slot" ] || [ -L "$slot" ]; then
    printf 'refused: shared cleanup slot already exists: %s\n' "$slot" >&2
    return 1
  fi
  if [ ! -d "$fixture" ] || [ -L "$fixture" ]; then
    printf 'refused: shared test fixture is missing or is a symlink: %s\n' "$fixture" >&2
    return 1
  fi
  if ! mv -T -n -- "$fixture" "$slot"; then
    printf 'refused: could not move test fixture into the cleanup slot: %s\n' "$fixture" >&2
    return 1
  fi
  if [ -e "$fixture" ] || [ -L "$fixture" ]; then
    printf 'refused: cleanup slot became occupied: %s\n' "$slot" >&2
    return 1
  fi
  if ! sudo -n -- /usr/bin/rm -rf --one-file-system --preserve-root=all -- "$slot"; then
    printf 'FAIL: test fixture remains in the cleanup slot: %s\n' "$slot" >&2
    return 1
  fi
)
