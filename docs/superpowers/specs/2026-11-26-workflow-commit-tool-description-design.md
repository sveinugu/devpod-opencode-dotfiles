# Workflow commit authority in the tool description

Date: 2026-11-26
Status: Proposed; direction agreed, written design pending review

## Goal and scope

Allow an approved workflow to authorize its required commits without a separate user request for each one. The exception applies only within the authorized work, the agent's role and existing permissions. An explicit user prohibition still applies.

The current `functions.bash` tool description requires an explicit request before a commit. It is binding in the current session. Repository policy prose cannot override it. The [exploration](../explorations/2026-11-26-tool-commit-rule-provenance.md) identifies an OpenCode `tool.definition` hook as a possible way to change the description delivered to future sessions. This design proposes that change. It does not change runtime instructions itself.

Keep the existing default `ask` permissions for `git add*` and `git commit*`. Keep all agent-specific permission rules unchanged. Do not add a permission hook, bypass a permission prompt, modify the installed binary or expand any agent's role. The description is an instruction to agents, not a mechanism that proves a workflow is approved.

## Proposed behavior

Add a small repository-owned OpenCode plugin using the supported `tool.definition` hook. For the `bash` tool, it replaces exactly this sentence when it occurs exactly once:

> Only commit, amend, push, or create PRs when explicitly requested.

The replacement must express this contract:

> Only commit when explicitly requested or when an approved workflow requires the commit within the authorized scope, the agent's role, and its existing permissions. Only amend, push, or create PRs when explicitly requested.

Preserve every other part of the tool description, including the existing status, diff, recent-log, staging and secret safeguards. An explicit user prohibition on committing takes precedence. A workflow commit exception does not authorize a merge or bypass any other applicable instruction or checkpoint. When the workflow, role or scope is unclear, ask before committing.

The hook applies to the `bash` description for all agents because the reported hook input does not identify the agent. This does not make every agent eligible to commit. Existing role ownership and effective permissions continue to govern each agent. Do not add a general permission exception.

## Failure and upgrade behavior

If the expected sentence is missing or occurs more than once, do not alter the description. Emit a visible diagnostic that identifies the mismatch without printing secrets. For a different tool ID, do not alter the description. Do not replace similar text or guess a new tool ID. On mismatch, the workflow exception is not established; the original applicable instruction remains in force.

An unloaded plugin cannot emit a mismatch diagnostic. Verification must therefore independently check plugin discovery and the description received by a new session. Treat failure to establish the active description as unresolved, not as proof that the exception is active. The tool ID, source sentence and plugin API are version-sensitive; review them when upgrading OpenCode.

## Verification

Use behavioral checks appropriate to the actual execution context. At minimum, verify that:

- A single exact match in the `bash` description produces the replacement and leaves the remaining text unchanged.
- Missing and duplicate matches leave the description unchanged and produce the specified diagnostic.
- An unrelated tool description remains unchanged.
- The replacement preserves explicit-request requirements for amend, push and PR creation, and does not grant merge authority.
- Default `git add*` and `git commit*` permissions remain `ask`; existing agent-specific permissions remain unchanged. The plugin does not alter permission decisions.
- A new session in the designated runtime receives the expected description, or reports that the result could not be verified. Check that authorized and unauthorized roles retain their existing permission behavior without performing unauthorized Git operations.

Run applicable checks only in their designated execution context. If runtime verification is `pod-outside-nono` or `vscode`-only, ask the human to run it and return the output. Do not bypass guards, switch users, alter sandbox variables or reproduce those operations inside the sandbox. Distinguish human-supplied results from agent-run checks.

The implementation plan must define how to observe a visible mismatch diagnostic and the new session's actual tool description. A unit check of a string transform alone does not prove the plugin loaded or that a session received the changed instruction.

## Deployment and rollback

Follow the managed repository and deployment workflow. The user applies host-side changes where required. OpenCode loads configuration and plugins at startup; after deployment, restart it before checking a new session. Existing sessions retain their current instructions. Removing or reverting the plugin and restarting is the proposed rollback; confirm this in the designated runtime rather than assuming it worked.

## Risks and limits

- The plugin changes the instruction delivered to all agents. Role and permission rules remain separate controls; the plugin cannot verify an agent's workflow approval.
- A source or API upgrade can prevent the rewrite. Exact matching, diagnostics and independent new-session verification make that condition visible rather than silently widening authority.
- A plugin may fail to load before it can report a mismatch. Discovery and active-description verification are mandatory.
- The reported hook mechanism has not been demonstrated in the designated runtime for this change. Treat deployment feasibility as pending verification.

## User Check-in

Review this written design before planning or implementation. Confirm the replacement contract, unchanged permissions, failure behavior and runtime verification boundaries, or request revisions.
