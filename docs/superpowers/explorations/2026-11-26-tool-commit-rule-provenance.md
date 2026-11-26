# Tool-level commit rule: provenance investigation

Date: 2026-11-26

This report supersedes the earlier preliminary version of this file, which could not identify the rule's owner and recommended asking the operator. The owner and a usable change mechanism are now confirmed with verifiable evidence.

## Question

Who authors and controls the instruction that requires an explicit request before a commit, how does it reach the agent, and through which owner can it be changed so that an approved workflow can authorize commits without a separate request for each commit? [Task 3 of the plan](../plans/2026-11-26-dispatch-workflow-authority.md) requests this investigation. The [design](../specs/2026-11-26-dispatch-workflow-authority-design.md) records the desired end state in its "Workflow commit authority" section.

## Method

Evidence came from the session's own tool declarations, the installed OpenCode binary, the deployed launch chain and runbooks, the repository's `.config/opencode` surface with the `@opencode-ai/plugin` SDK declarations, and the upstream repository at the installed version's tag. Each finding lists the path or command a reviewer can repeat.

## Findings

### Origin of the instruction

The rule is the first bullet of the "# Git and GitHub" section in the built-in `bash` tool description:

> # Git and GitHub
> - Only commit, amend, push, or create PRs when explicitly requested.
> - Before committing, inspect `git status`, `git diff`, and `git log --oneline -10`; stage only intended files and never commit secrets.

- **Upstream author.** The OpenCode project, `github.com/anomalyco/opencode` (MIT license), authors the description. At the installed version's tag `v1.19.6`, the template is `packages/opencode/src/tool/shell/shell.txt`; the tool code substitutes `${intro}`, `${os}`, `${shell}`, `${workdirSection}` and `${commandSection}` at runtime. Source: <https://github.com/anomalyco/opencode/blob/v1.19.6/packages/opencode/src/tool/shell/shell.txt>.
- **Tool identity.** `packages/opencode/src/tool/shell/id.ts` exports `ToolID = "bash"` with the comment `// Keep the exposed tool ID and permission key as "bash" for compatibility with existing plugins, users, and saved permissions. Rename with opencode 2.0.` The instruction's tool ID is therefore `"bash"`, both for the plugin hook below and for the `permission.bash` key. Source: <https://github.com/anomalyco/opencode/blob/v1.19.6/packages/opencode/src/tool/shell/id.ts>.
- **Local delivery.** The sentence occurs exactly once in the installed binary:

```text
$ grep -a -b -o 'Only commit, amend, push, or create PRs when explicitly requested' \
    /usr/local/libexec/opencode/1.19.6/opencode
156107307:Only commit, amend, push, or create PRs when explicitly requested
```

The bytes around that offset contain the full template and match the `functions.bash` description in this session. `/usr/local/bin/opencode-raw` is a symlink to this binary, which the [workspace lifecycle runbook](../runbooks/devspace-workspace-lifecycle.md) records as image-installed, pinned and root-owned.
- **No local authorship.** A search of this worktree finds the sentence only in this report. The dotfiles' `.config/opencode`, the nono preamble, the skills, the agents and the templates neither contain nor restate the rule. The instruction reaches every session, including subagent sessions such as this one, as the developer-provided tool description.

### Change mechanisms and their owners

Three surfaces can change the delivered instruction. They have different owners.

**1. Upstream source — the OpenCode maintainers.** A change to `shell.txt` would alter the rule for all OpenCode users, would need upstream review and release, and would reach this deployment only after an image rebuild and a version-pin update. Acceptance of a workflow-specific exception cannot be assumed. This route is not under the user's control.

**2. Runtime rewrite through the repository's plugin surface — the user (recommended).** The installed version documents a plugin hook that modifies tool definitions before the model receives them. The SDK declaration (`@opencode-ai/plugin` 1.19.6, pinned by the committed `.config/opencode/package.json` and installed under the deployed config, so the file exists at `.config/opencode/node_modules/@opencode-ai/plugin/dist/index.d.ts`, lines 313–321, and is not committed) says:

> Modify tool definitions (description and parameters) sent to LLM

```ts
"tool.definition"?: (input: {
    toolID: string;
}, output: {
    description: string;
    parameters: any;
}) => Promise<void>;
```

The binary's tool registry triggers this hook for every tool while collecting tools for a request. The registry code around the trigger reads `let oe={description:G.description,parameters:G.parameters,jsonSchema:G.jsonSchema}; … o.trigger("tool.definition",{toolID:G.id},oe)`, and the mutated `oe.description` is what the model receives. The hook cannot change the tool's `execute` function; it changes only the instruction text.

A plugin file in `.config/opencode/plugins/` is auto-discovered without an `opencode.jsonc` entry. That directory already runs `nono-sandbox.ts`, `openai-compatible-fix.ts` and `opencode-loop.ts`; the `nono_status` tool (defined at `nono-sandbox.ts` line 414) and the `opencode_loop_goal_*` tools (defined at `opencode-loop.ts` lines 4977–5013) are active in this session, so local plugins demonstrably load under the current launch chain. The launch chain sets no `OPENCODE_PURE` or other plugin-disabling variable. The live configuration is the symlink `/home/agent/.config/opencode -> /workspaces/dotfiles/main/.config/opencode`, so a plugin committed to the repository deploys on the next OpenCode restart. The hook receives only `toolID`, not the agent or session, so the rewritten text applies to every agent and session, including subagents.

This route needs no upstream change and no operator action. It refines the design's statement that repository policy prose alone cannot change the rule: prose cannot, but the repository also owns this runtime configuration surface, which can rewrite the tool-level instruction so that policy and tool description state the same commit authority.

**3. The pinned binary — the image owner.** Patching `/usr/local/libexec/opencode/1.19.6/opencode` would change the rule, but the binary is root-owned and path-pinned by the launch contract, and the harness execution boundaries forbid modifying runtime state outside the authorized checkout. This route is not available to the user or to agents.

### Companion surface: the permission gate

Rewriting the instruction does not by itself produce unattended workflow commits. `opencode.jsonc` sets `permission.bash` with `"git add*": "ask"`, `"git commit*": "ask"` and `"git push*": "deny"`. After a description rewrite, the harness would still ask the user to confirm each `git commit` execution. The SDK also declares a `permission.ask` hook — `(input: Permission, output: { status: "ask" | "deny" | "allow" }) => Promise<void>` — which a plugin could use to resolve permission asks programmatically. Whether to keep the ask gate, widen the allow rules, or resolve asks in the plugin is an open decision for the proposal, not for this exploration.

### What remains unresolved

- The final replacement wording for the description bullet. The design's "Workflow commit authority" section defines the required semantics; the separate proposal owns the exact text.
- The permission-gate decision above.
- Upgrade coupling. The hook API, the description template and the tool ID are version-coupled to OpenCode, and upstream plans to rename the tool ID at OpenCode 2.0. A proposal must define how a changed template or ID is detected, so that an upgrade does not silently drop the rewrite.
- A live demonstration. This exploration establishes capability from the SDK declaration and the registry code; it did not rewrite any description. The proposal must include a verification step that shows the rewritten text in a new session's tool description.

## Conclusion and next step

Task 3 asked for the owner and the change mechanism, or a report of what remains unresolved. Both are now confirmed: the rule originates in upstream OpenCode's built-in `bash` tool description, is compiled into the pinned binary, and the user can change the delivered instruction through an auto-discovered local plugin using the documented `tool.definition` hook, subject to the open decisions above. Under the plan, the next step is a separate proposal to the user. The proposal must preserve commit scope, verification, required checkpoints and user prohibitions, and must not extend authority to amend, push, merge or open a pull request.

The current rule still governs. This exploration changed no tool instruction, runtime configuration or repository policy, and nothing in this report claims or implies new commit authority. This report was not committed; the explicit-request rule applies to committing it.
