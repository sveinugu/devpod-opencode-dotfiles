#!/usr/bin/env bash
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
deployment="$repo_root/k8s/devspace-bare-hub/workspace-deployment.yaml"

python3 - "$deployment" <<'PY'
import re
import sys
from pathlib import Path

deployment = Path(sys.argv[1]).read_text(encoding='utf-8')
match = re.search(
    r'^\s*- name: init-home-vscode-permissions\s*$(.*?)^\s*- name: init-home-agent-permissions\s*$',
    deployment,
    re.MULTILINE | re.DOTALL,
)
if not match:
    raise SystemExit('FAIL test_vscode_home_permissions: missing vscode home init container')
init = match.group(1)
home = '/workspace-storage/home-vscode'
checks = {
    'run the init container as root': r'^\s*runAsUser: 0\s*$',
    'stop on initialization errors': r'^\s*set -eu\s*$',
    'create the PVC home directory': rf'^\s*mkdir -p {re.escape(home)}\s*$',
    'reject a symlink as the home directory': rf'^\s*\[ ! -L {re.escape(home)} \] \|\| exit 1\s*$',
    'assign the home directory to vscode': rf'^\s*chown vscode:vscode {re.escape(home)}\s*$',
    'restrict access to the home directory': rf'^\s*chmod 0700 {re.escape(home)}\s*$',
    'mount the PVC root': r'^\s*mountPath: /workspace-storage\s*$',
}
for description, pattern in checks.items():
    if not re.search(pattern, init, re.MULTILINE):
        raise SystemExit(f'FAIL test_vscode_home_permissions: must {description}')
if re.search(rf'^\s*(?:chown|chmod)\s+[^\n]*-R[^\n]*\s{re.escape(home)}(?:\s|$)', init, re.MULTILINE):
    raise SystemExit('FAIL test_vscode_home_permissions: must not recursively alter the existing home')
print('PASS test_vscode_home_permissions')
PY
