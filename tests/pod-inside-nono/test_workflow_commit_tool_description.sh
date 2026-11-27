#!/usr/bin/env bash
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
source "$repo_root/tests/lib/context-guards.sh"
require_pod_inside_nono_test 'test_workflow_commit_tool_description'

node --experimental-default-type=module --input-type=module - "$repo_root" <<'NODE'
import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';

const plugin = await import(pathToFileURL(`${process.argv[2]}/.config/opencode/plugins/workflow-commit-tool-description.js`));
const hook = (await plugin.default({}))['tool.definition'];
const original = 'Only commit, amend, push, or create PRs when explicitly requested.';
const replacement = "Only commit when explicitly requested or when an approved workflow requires the commit within the authorized scope and the agent's role. Only amend, push, or create PRs when explicitly requested.";
const before = 'Synthetic sensitive marker: SECRET_EXAMPLE.\n# Git and GitHub\n';
const after = '\nBefore committing, inspect git status, diff, and log. Never commit secrets.';

async function check(toolID, description, expected, warning) {
  const parameters = { type: 'object', properties: { command: { type: 'string' } } };
  const output = { description, parameters };
  let stderr = '';
  const write = process.stderr.write;
  process.stderr.write = function (chunk) { stderr += chunk; return true; };
  try { await hook({ toolID }, output); } finally { process.stderr.write = write; }
  assert.equal(output.description, expected);
  assert.equal(output.parameters, parameters);
  assert.deepEqual(parameters, { type: 'object', properties: { command: { type: 'string' } } });
  if (warning) {
    assert.equal(stderr.trim().split('\n').length, 1);
    assert.match(stderr, warning);
    assert.doesNotMatch(stderr, /SECRET_EXAMPLE/);
  } else assert.equal(stderr, '');
}

await check('bash', before + original + after, before + replacement + after);
await check('bash', before + original.slice(0, -1) + '!' + after, before + original.slice(0, -1) + '!' + after, /missing/i);
await check('bash', before + original + original + after, before + original + original + after, /duplicat/i);
await check('other', before + original + after, before + original + after);
NODE

printf 'PASS test_workflow_commit_tool_description\n'
