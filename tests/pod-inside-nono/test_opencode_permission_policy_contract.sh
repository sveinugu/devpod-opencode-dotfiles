#!/usr/bin/env bash
set -euo pipefail

# Resolve actual OpenCode 1.19.6 rules, then mirror its wildcard matching:
# the last matching permission and request pattern wins; no match means ask.
# This does not model shell parsing or conversion of read paths to relative paths.
repo_root="$(git rev-parse --show-toplevel)"
source "$repo_root/tests/lib/context-guards.sh"
require_pod_inside_nono_test 'test_opencode_permission_policy_contract'
raw_opencode="${OPENCODE_RAW_BINARY:-/usr/local/bin/opencode-raw}"
version="$("$raw_opencode" --version)"
[ "$version" = 1.19.6 ] || { printf 'FAIL: expected OpenCode 1.19.6, got %s\n' "$version" >&2; exit 1; }
temp_root="$(context_resolve_temp_root_workspace_or_fail 'test_opencode_permission_policy_contract')"
tmp_root="$(context_make_test_tmpdir "$temp_root" 'test_opencode_permission_policy_contract')"
trap 'rm -rf "$tmp_root"' EXIT
mkdir -p "$tmp_root/config/opencode/agents" "$tmp_root/data" "$tmp_root/state" "$tmp_root/cache"
cp "$repo_root/.config/opencode/opencode.jsonc" "$tmp_root/config/opencode/"
cp "$repo_root"/.config/opencode/agents/*.md "$tmp_root/config/opencode/agents/"
for agent in build plan brainstormer planner docs-writer general maestro code-reviewer-gpt code-reviewer-claude docs-reviewer-gpt docs-reviewer-claude policy-implementer senior-implementer junior-implementer; do
  (
    cd "$tmp_root"
    env -u OPENCODE_CONFIG_CONTENT -u OPENCODE_CONFIG -u OPENCODE_CONFIG_DIR \
      XDG_CONFIG_HOME="$tmp_root/config" XDG_DATA_HOME="$tmp_root/data" \
      XDG_STATE_HOME="$tmp_root/state" XDG_CACHE_HOME="$tmp_root/cache" \
      timeout 120 "$raw_opencode" debug agent "$agent" --pure > "$tmp_root/$agent.json"
  )
done
python3 - "$tmp_root" <<'PY'
import json
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
def load_rules(agent):
    text = (root / f'{agent}.json').read_text()
    return json.loads(text[text.index('{'):])['permission']

authors = ['brainstormer', 'planner', 'docs-writer']
reviewers = ['code-reviewer-gpt', 'code-reviewer-claude', 'docs-reviewer-gpt', 'docs-reviewer-claude']
implementers = ['policy-implementer', 'senior-implementer', 'junior-implementer']
bound = ['build', 'plan', *authors, 'general', *reviewers]
rules_by_agent = {agent: load_rules(agent) for agent in [*bound, 'maestro', *implementers]}

def matches(pattern, value):
    expression = re.escape(pattern).replace(r'\*', '.*').replace(r'\?', '.')
    return re.fullmatch(expression, value, flags=re.DOTALL) is not None

def decision(agent, permission, pattern):
    return next((rule['action'] for rule in reversed(rules_by_agent[agent])
                 if matches(rule['permission'], permission) and matches(rule['pattern'], pattern)), 'ask')

cases = {
    'bash': {
        'allow': ['git status --short --branch', 'git add -A', 'git commit -m x',
                  'git worktree add ../x', 'sed -i s/a/b/ file', 'bin/new-worktree x', 'bash tests/run.sh static'],
        'ask': ['git rebase main', 'git reset --hard HEAD~1', 'git revert HEAD', 'rm --help',
                'rm -rf /tmp/x', 'ssh host', 'scp --help', 'sftp host', 'ftp host'],
        'deny': ['git push origin main', 'sudo true', 'sudo -n true'],
    },
    'read': {
        'allow': ['../state/hub/etc/install.env', '../../state/hub/etc/install.env',
                  '../../../../state/hub/etc/install.env', '../../state/hub/work/semi-yolo-permissions/lane-binding.env',
                  '../../../../state/repos/x/work/y/lane-binding.env', 'README.md'],
        'ask': ['.env', 'config/app.env', '../../state/hub/etc/other.env'],
    },
    'external_directory': {
        'allow': ['/home/agent/.cache/opencode/packages/superpowers/skills/*', '/home/agent/.config/nono/packages/*',
                  '/workspaces/dotfiles/state/hub/etc/*', '/home/agent/.config/opencode/skills/*',
                  '/home/agent/.local/share/opencode/storage/*', '/home/vscode/.config/opencode/skills/*',
                  '/home/vscode/.local/share/opencode/storage/*', '/tmp/x/*'],
        'ask': ['/etc/*', '/home/agent/*', '/home/agent/.cache/uv/*', '/home/agent/.npm/*',
                '/workspace-storage/x/*', '/proc/1/*'],
    },
}
expected_bash = [('*', 'allow'), *[(p, 'ask') for p in ('git rebase*', 'git reset*', 'git revert*', 'rm *', 'ssh*', 'scp*', 'sftp*', 'ftp*')],
                 ('git push*', 'deny'), ('sudo*', 'deny')]
errors = []
claude_text = (root / 'code-reviewer-claude.json').read_text()
claude = json.loads(claude_text[claude_text.index('{'):])
if claude['model'] != {'providerID': 'github-copilot', 'modelID': 'claude-opus-5.5'}:
    errors.append(f"code-reviewer-claude: unexpected model {claude['model']!r}")
for permission, groups in cases.items():
    for expected, patterns in groups.items():
        for pattern in patterns:
            actual = decision('build', permission, pattern)
            if actual != expected:
                errors.append(f'build {permission} {pattern!r}: expected {expected}, got {actual}')
agent_cases = [
    (authors, 'bash', 'git add -A', 'allow'),
    (authors, 'bash', 'git commit -m x', 'allow'),
    (authors, 'bash', 'git rebase main', 'ask'),
    (['maestro'], 'bash', 'git rebase main', 'allow'),
    (['maestro'], 'bash', 'git worktree add ../x', 'allow'),
    (['maestro', *reviewers], 'bash', 'git push origin main', 'deny'),
    (['maestro', 'general', *reviewers], 'bash', 'rm -rf /tmp/x', 'ask'),
    (['general'], 'bash', 'git rebase main', 'ask'),
    (reviewers, 'bash', 'uv run pytest', 'allow'),
    (implementers, 'bash', 'rm -rf /tmp/x', 'allow'),
    (['maestro', *reviewers], 'edit', 'foo.md', 'deny'),
    ([*authors, 'general', *implementers], 'edit', 'foo.md', 'allow'),
]
for agents, permission, pattern, expected in agent_cases:
    for agent in agents:
        actual = decision(agent, permission, pattern)
        if actual != expected:
            errors.append(f'{agent} {permission} {pattern!r}: expected {expected}, got {actual}')
for agent, rules in rules_by_agent.items():
    expected = expected_bash + ([('git rebase*', 'allow')] if agent == 'maestro' else
                               [('*', 'allow')] if agent in implementers else [])
    actual = [(r['pattern'], r['action']) for r in rules if r['permission'] == 'bash']
    if actual != expected:
        errors.append(f'{agent} bash rules: expected {expected!r}, got {actual!r}')
    if agent in reviewers and not any(r['permission'] == 'write' and r['pattern'] == '*' and r['action'] == 'deny' for r in rules):
        errors.append(f'{agent}: missing write * deny')
if errors:
    print('\n'.join(errors), file=sys.stderr)
    sys.exit(1)
print('PASS test_opencode_permission_policy_contract')
PY
