# Workflow Commit Tool Description Implementation Plan

> **For agentic workers:** Maestro delegates this executable plan to the senior implementer after plan approval. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let an approved workflow require a commit within the authorized scope and agent role without a separate request for that commit.

**Architecture:** One auto-discovered local OpenCode plugin rewrites the single exact sentence in the `bash` tool description. It must leave all other tool fields and permissions alone. Verify the hook in isolation, then verify discovery and the tool description in a fresh request from the designated runtime.

**Tech Stack:** OpenCode 1.19.6 `tool.definition` hook, JavaScript, Node.js, and the existing synthetic deployment test fixture.

**Spec:** [Workflow commit authority in the tool description](../specs/2026-11-26-workflow-commit-tool-description-design.md), revision `eacda12`.

## Global Constraints

- Do not change permission rules, agent roles, checkpoints, the tool schema or execution, the installed binary, or production sandbox settings. Do not add a permission hook. Existing execution prompts and denials still apply.
- Keep production changes to one small plugin. Do not restate the exception in role prompts or rewrite historical policy. The [provenance investigation](../explorations/2026-11-26-tool-commit-rule-provenance.md) explains why a repository policy edit alone cannot change the delivered instruction.
- The current session's explicit-request rule still applies. Publishing a plan, writing the hook, or passing its tests does not make the exception active. Do not use a Git write to test the authority rule.

## Exact text contract

For tool ID `bash` only, replace this exact sentence, including the final period, only when it occurs once:

> Only commit, amend, push, or create PRs when explicitly requested.

Use this exact replacement as a single line. Preserve the surrounding description byte for byte, including the existing Git safeguards:

> Only commit when explicitly requested or when an approved workflow requires the commit within the authorized scope and the agent's role. Only amend, push, or create PRs when explicitly requested. Do not commit if the user prohibits it. Ask before committing if the workflow, role, or scope is unclear. This exception does not authorize merges or bypass other instructions or checkpoints.

## User Check-in — Before implementation

Review the exact replacement and the verification cases below. Approve the plan before implementation dispatch. Operator deployment and outside-nono verification remain separate steps.

## Task 1: Add and test the description-only hook

**Create:** `.config/opencode/plugins/workflow-commit-tool-description.js`, `tests/pod-inside-nono/test_workflow_commit_tool_description.sh`. **Modify:** `tests/run.sh` to register the test in `pod-inside-nono`.

- [ ] Write the guarded test first. Import the actual default plugin factory in Node and invoke the `tool.definition` hook with `{ toolID }` and `{ description, parameters }`. Use fixed test fixtures independent of plugin constants. Use the cases below as the acceptance contract, not source-text assertions. Run `bash tests/pod-inside-nono/test_workflow_commit_tool_description.sh`; record the initial failure due to the absent plugin, then demonstrate a pass-through hook fails the positive case before implementing the rewrite.
- [ ] Implement the smallest factory with one `tool.definition` hook. Use the installed version's local plugin discovery, which accepts `.js`; no registry entry or new dependency is needed. Leave non-`bash` tools alone. For `bash`, replace exactly one match or emit one fixed warning to stderr identifying a missing or duplicate match without including description text, paths, arguments, or secrets. For example: `[workflow-commit-tool-description] bash source sentence missing; description unchanged`. A duplicate warning must identify duplication. Never rewrite on either mismatch.
- [ ] Capture stderr in the test and check the mismatch reason and absence of a synthetic sensitive marker. Run the focused test for green. At a separate refactor checkpoint, check for unnecessary abstractions or hooks, record any cleanup or why none was needed, and rerun the test. Run `bash tests/run.sh static` and `git diff --check`; inspect the diff to confirm no permission or runtime-setting changes outside the description hook.

| Input | Observable result |
| --- | --- |
| `bash`, one exact match between unrelated text and real Git safeguard examples | Output equals the original with just the pinned replacement. Same `parameters`. No warning. |
| `bash`, zero matches, including a near match with different punctuation | Description and parameters unchanged. One missing-match warning. |
| `bash`, two exact matches | Description and parameters unchanged. One duplicate-match warning. |
| Another tool ID with identical source sentence | Description and parameters unchanged. No warning. |

## Task 2: Verify discovery, delivery, and rollback in the designated runtime

**Modify:** `.config/opencode/plugins/README.md` for the operator procedure. Extend `tests/pod-outside-nono/test_chatgpt_opencode_stub_gate.sh` and its local receiver `tests/lib/chatgpt_gate_upstream.py` with an opt-in description check. Reuse their existing synthetic credentials, route, context guard, and deployed launch helper. Keep the existing gate's default behavior and do not change the fixture's permissions or network route.

- [ ] In the opt-in gate mode (`--workflow-commit-description`), have the local receiver check the decoded outbound Responses request for the `bash` function entry and its `description`. Ignore requests without `bash`, such as title generation, but fail if no request with that entry arrives. Use a tool-enabled agent, a fixed synthetic prompt, and a text-only fixture response. Keep only case results and the matched Git-rule text for reporting; never store or print request bodies, headers, or credentials. Do not request or execute any Git operation in the test session.
- [ ] Have the gate launch fresh sessions through the existing deployed helper and pinned binary from the same fixture workspace: without the plugin, with the deployed plugin file auto-discovered in the fixture's OpenCode config, and again after removing it from the fixture. Require the original sentence once in the first and last cases and the exact replacement once instead in the middle case. All other description text must be identical. Keep the comparison in the fixture and report only the result and matched rule. Provide `--workflow-commit-description=original` for a baseline-only check after deployment rollback, when there is no deployed plugin to copy. This checks what the designated runtime sends in the synthetic session, not whether a model follows the rule.
- [ ] Document how the operator verifies discovery separately: resolve the active checkout's OpenCode config path, record its Git revision, and run `opencode debug info` through the normal launcher without `--pure`. Confirm the plugin URL resolves to the plugin in that checkout. The list proves discovery only. Show where to find a mismatch (stderr from the launch) and use the focused test to demonstrate both diagnostics. Silence does not prove the plugin loaded.

### User Check-in — Deployment and runtime evidence

- [ ] After review, ask the user to deploy through the managed checkout used by the target runtime and restart OpenCode. Do not change the active checkout or host-side state from the planning or implementation session. Already-running sessions retain their current instructions.
- [ ] Ask the user to run the discovery check and `bash tests/pod-outside-nono/test_chatgpt_opencode_stub_gate.sh --workflow-commit-description` from the deployed checkout in their designated shell outside nono. Record the deployed commit, OpenCode version, discovery result, and fresh-request baseline, replacement, and rollback results as operator evidence. Do not run this gate as an agent or bypass its guard. If discovery or delivery cannot be verified, report that the exception is unverified and do not rely on it.
- [ ] For a deployment rollback, the operator reverts or removes the plugin in the deployed source and restarts OpenCode. Confirm the plugin no longer appears in discovery and use the gate's `=original` mode to verify the original description in a new request. Rerun discovery and delivery checks at OpenCode upgrades. If the tool ID, source sentence, or hook API changes, stop and review rather than broadening the match.
