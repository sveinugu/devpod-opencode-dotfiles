#!/usr/bin/env bash
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
dockerfile="$repo_root/Dockerfile"
shared_tmp='/var/lib/vscode-agent-shared-tmp'

grep -F "install -d -o vscode -g agent -m 0710 $shared_tmp" "$dockerfile" >/dev/null || {
  printf 'FAIL test_shared_tmp_permissions: vscode must own the shared root and the agent group must have traverse-only access\n' >&2
  exit 1
}
grep -F "install -d -o vscode -g agent -m 0710 $shared_tmp/tests" "$dockerfile" >/dev/null || {
  printf 'FAIL test_shared_tmp_permissions: gate fixture parent must not be group- or world-writable\n' >&2
  exit 1
}
cleanup_rule="vscode ALL=(root) NOPASSWD: /usr/bin/rm -rf --one-file-system --preserve-root=all -- $shared_tmp/.cleanup"
grep -F "'$cleanup_rule'" "$dockerfile" >/dev/null || {
  printf 'FAIL test_shared_tmp_permissions: missing fixed-path cleanup rule\n' >&2
  exit 1
}
[ "$(grep -Fc 'vscode ALL=(root) NOPASSWD: /usr/bin/rm' "$dockerfile")" = 1 ] || {
  printf 'FAIL test_shared_tmp_permissions: root rm must have only the fixed cleanup rule\n' >&2
  exit 1
}
python3 - "$repo_root/.config/nono/profiles/devspace-opencode-secure.jsonc" "$shared_tmp" <<'PY'
import json
import sys
from pathlib import Path, PurePosixPath

profile = json.loads(Path(sys.argv[1]).read_text(encoding='utf-8'))
shared = PurePosixPath(sys.argv[2])
for field in ('allow', 'read', 'write'):
    for value in profile.get('filesystem', {}).get(field, []):
        if isinstance(value, str) and value.startswith('/') and shared.is_relative_to(PurePosixPath(value)):
            raise SystemExit(f'FAIL test_shared_tmp_permissions: production {field} grants the shared root via {value}')
PY
printf 'PASS test_shared_tmp_permissions\n'
