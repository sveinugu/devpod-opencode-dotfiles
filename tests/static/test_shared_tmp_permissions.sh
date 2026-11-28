#!/usr/bin/env bash
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
dockerfile="$repo_root/Dockerfile"
shared_tmp='/var/lib/vscode-agent-shared-tmp'

grep -F "install -d -o vscode -g vscode -m 0700 $shared_tmp" "$dockerfile" >/dev/null || {
  printf 'FAIL test_shared_tmp_permissions: shared temporary directory must be owned by vscode and private\n' >&2
  exit 1
}
grep -F "setfacl -m u:agent:--x $shared_tmp" "$dockerfile" >/dev/null || {
  printf 'FAIL test_shared_tmp_permissions: agent must have traverse-only access\n' >&2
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
