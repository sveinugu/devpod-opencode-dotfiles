# Semi-YOLO OpenCode bash, read and external-directory permissions

Date: 2026-12-01
Status: Proposed; shared and per-agent direction agreed, revised design pending review

## Goal and scope

Reduce routine permission prompts in this repository's OpenCode setup without moving to full trust. The design changes the shared `permission.bash` policy in `.config/opencode/opencode.jsonc` from an ask-first baseline to an allow-first baseline with a small explicit ask and deny set, adds a narrow shared `permission.read` allow list for recurring lane metadata files, and expands the shared `permission.external_directory` allow list for recurring agent-owned runtime paths. It also changes the bash-related frontmatter of the agents in `.config/opencode/agents/`, so that the shared bash policy binds the roles that currently prompt most, and so that each blanket bash allow has one visible source.

This design applies to the shared bash, `read` and `external_directory` permission rules, and to the bash-related `tools:` and `permission:` entries of the agent files listed under "Agent overrides". It does not widen reviewer write or edit permissions, does not change `opencode-loop-local`'s deny-all policy, and does not modify the separate bash tool-description commit instruction.

The intent is operational, not security-hardening. OpenCode's shell permission matching is literal and pattern-based. It can reduce accidental dangerous commands and user interruption, but it is not a complete boundary against wrapped or generated shell behavior.

## Evidence and rationale

Post-`77fbe4972cffad155c88eb99f640a97d52180b83` log data shows that the current ask-first baseline still creates frequent low-value prompts after the recent policy refactor. In the observed window, OpenCode recorded 81 bash asks, 43 `external_directory` asks, 28 read asks and 4 edit asks, while overall evaluated actions were 16,445 allow, 196 ask and 1 deny.

The most common bash asks were routine commands such as `git status --short --branch`, `git diff --check`, `bash tests/run.sh static`, `git status --short`, `git log --oneline -10` and `git rebase main`. This indicates that the current baseline still interrupts common review and verification work.

The post-cutoff read asks were even more concentrated. Twelve asks were for `install.env` reads under `state/hub/etc/install.env`, and sixteen asks were for `lane-binding.env` files under `state/.../lane-binding.env`. These are recurring lane and install metadata reads, not broad requests to relax `.env` handling in general.

The post-cutoff `external_directory` asks also show repeated low-value prompts on recurring agent-owned paths. The most common asks were under `/home/agent/.cache/opencode/.../superpowers/...`, with smaller clusters under `/home/agent/.config/nono/packages/...`. The remaining asks were mostly one-off broad host paths such as `/*`, `/home/agent/*`, `/workspace-storage/*`, `/proc/*`, `/usr/local/bin/*`, `.npm` and `.cache/uv`.

OpenCode source at v1.19.6 shows two matching details that matter for this design:

- Permission rule order is significant. Evaluation uses `findLast(...)`, so the last matching rule wins.
- The shell tool parses a command line into shell `command` nodes and checks each command node separately.

Those behaviors support a broad allow rule with later narrow ask and deny overrides. They also mean a plain `git rebase*` rule already catches the `git rebase ...` part of a compound line such as `git status && git rebase main`.

### Agent permission precedence

Shared rules alone do not decide what an agent can do. The resolved rule list of an agent is the shared rules followed by the agent's own rules, and the last matching rule wins. The `opencode-raw debug agent <name>` command (v1.19.6, read-only) prints this resolved list in evaluation order. For the current configuration it shows, for example:

- `code-reviewer`: the shared bash rules end at index 76 (`ftp*` deny). Agent-level rules follow: `edit *` deny (84), `bash *` allow (85), `write *` deny (86).
- `senior-implementer`: `edit *` allow (84), `bash *` allow (85).
- `brainstormer`: `edit *` allow (84), `git commit*` allow (85), `git add*` allow (86).
- `maestro`: `edit *` deny (84), `git worktree*` allow (85), then three `task` allows. It has no blanket bash allow.

OpenCode v1.19.6 builds the agent-level rules in `ConfigAgentV1.normalize` (`packages/core/src/v1/config/agent.ts`). A `tools:` entry set to `true` becomes `<tool> allow`, and set to `false` becomes `<tool> deny`. The tools `write`, `edit` and `patch` map to the `edit` permission. Keys in the agent's `permission:` block then overwrite the keys from `tools:`.

Two consequences follow:

- `tools: bash: true` is not only "bash is available". When the agent has no `permission.bash` entry, it compiles to a blanket `bash *` allow that sits after the shared rules and bypasses every shared bash ask and deny rule. The reviewers have this today and have no other bash rule.
- A narrow `permission.bash` block replaces that compiled allow. Roles with such a block (Maestro and the authors) therefore fall back to the shared bash rules for every other command. This is why they prompt often.

The precedence result comes from the resolved rule list and the source. It does not come from the merge code itself, which is not available in the installed packages.

### Agent evidence

Whole-log counts from `opencode.log`, with prompts attributed to the last agent stream seen in the same run. Concurrent sessions interleave, so the counts are approximate. The qualitative pattern is reliable.

- Maestro has the most bash asks, about 355. About 296 matched the shared catch-all `"*": "ask"` rule. The commands include `git commit`, `git add`, `git rebase`, `git stash`, `git merge`, `bin/new-worktree`, `bin/clone-repo`, `env`, `wc`, `sort`, `pwd` and test runs. They are not read-only commands.
- `planner`, `brainstormer` and `docs-writer` have about 51, 40 and 11 bash asks.
- `general`, `senior-implementer`, `junior-implementer` and `policy-implementer` show no bash asks. They have a blanket allow.
- The code reviewers show no bash asks, only allows. They run `uv run pytest`, `bash` scripts, `mkdir`, `rm -rf $tmpdir` and `git` inspection commands.
- `rm` appears in many evaluated commands, mostly temp-directory cleanup such as `rm -rf $tmpdir`: about 95 for `senior-implementer`, 20 for `general`, 14 for the reviewers and 5 for Maestro. The whole log has one `deny` evaluation. The existing `rm *` deny never blocked the blanket-allow roles.
- `sudo -n true` style probes appear for `senior-implementer` (about 17) and the reviewers (about 12). `git push` appears about 2 times for `senior-implementer` and once for Maestro.

## Proposed behavior

### Bash policy

Set the shared bash baseline to:

```json
"permission": {
  "bash": {
    "*": "allow"
  }
}
```

Then place narrow overrides after that baseline so they win by order. Order the shared bash block as baseline allow, then the ask rules, then the deny rules.

### Ask set

Ask for commands that are destructive or leave the machine, but that are sometimes legitimate:

- `git rebase*`
- `git reset*`
- `git revert*`
- `rm *`
- `ssh*`
- `scp*`
- `sftp*`
- `ftp*`

`rm *` and the `ssh*` family move from deny to ask. Removing a temporary directory after a test and copying files are routine and often safe, so a deny that blocks them without any way to approve is too strict. A prompt keeps the decision with the user.

Remove the current shared ask rules for `git add*`, `git commit*`, `git worktree add*` and `sed -i*`. Those prompts create friction in normal workflows and do not fit the new small ask set.

### Deny set

Keep a small explicit deny set for commands whose accidental execution is more costly than a prompt and that agents should not run in routine work:

- `git push*`
- `sudo*`

`git push*` stays denied for now, including for Maestro. `sudo*` is new. Repository policy already forbids agents from switching users or crossing an execution boundary.

These rules are convenience protections, not complete enforcement. They match literal command strings, so wrappers such as `bash -lc 'rm -rf ...'` are outside their reliable coverage.

Per-agent policy remains in force. See "Agent overrides" for the changes this design makes to it, and for the roles that stay outside the shared bash rules.

## Pattern and matching limits

Do not use `"*git rebase*": "ask"` as the primary rebase rule.

That infix pattern is valid, but it matches only commands that contain the exact contiguous substring `git rebase`. It does not match `git -C /repo rebase main`, because that string does not contain contiguous `git rebase`. It can also overmatch wrappers such as `bash -lc "git rebase main"`.

Use `git rebase*` as the primary ask rule instead. Because OpenCode parses and evaluates shell command nodes separately, this simple rule already covers ordinary `git rebase ...` commands inside compound lines.

This design accepts that flag-in-the-middle variants such as `git -C ... rebase ...` or `git -c ... rebase ...` may bypass the ask rule unless later evidence shows that targeted extra patterns are worth the added complexity. The same class of limit applies to the other ask rules and to the deny set. Semi-YOLO is therefore a friction-optimization policy, not a complete command-classification system.

### Read policy

Add an explicit shared `read` block that keeps `.env` reads cautious by default while allowing only the recurring lane metadata files:

```json
"permission": {
  "read": {
    "*.env": "ask",
    "*state/hub/etc/install.env": "allow",
    "*state/*/lane-binding.env": "allow"
  }
}
```

Place the narrow allow rules after `*.env`, because the last matching rule wins.

Do not broaden this policy to all `.env` files. Keep other `.env` reads on ask, because they are more likely to contain credentials or unrelated local state.

Because `read` permissions are evaluated on the path relative to the current worktree, do not hard-code one exact prefix such as `../state/...`. Different worktree depths produce different `../` counts. Use suffix-style patterns that match the stable metadata tail instead.

### External-directory policy

Keep `external_directory` on an ask-first baseline:

```json
"permission": {
  "external_directory": {
    "**": "ask"
  }
}
```

Then expand the shared allow list for recurring repository-owned and agent-owned runtime paths that generated repeated low-value prompts:

- keep `/workspaces/dotfiles/**`
- keep `/home/agent/.config/opencode/**`
- keep `/home/agent/.local/share/opencode/**`
- keep `/home/vscode/.config/opencode/**`
- keep `/home/vscode/.local/share/opencode/**`
- keep `/tmp/**`
- add `/home/agent/.cache/opencode/**`
- add `/home/agent/.config/nono/**`

Do not broaden this policy to `/*`, `/home/agent/**`, `/workspace-storage/**` or other generic host roots in this design. The evidence there is sparse or too broad, and those locations are more likely to expose unrelated runtime state. They should stay on ask unless later evidence justifies a narrower allow rule.

### Agent overrides

The shared bash rules bind an agent only when the agent has no blanket `bash *` allow. This design chooses which roles the shared rules bind, and makes each blanket allow come from one visible `permission.bash: allow` entry.

Roles that the shared rules bind:

- Maestro, `brainstormer`, `planner`, `docs-writer` and `general`. These roles either prompt most today or act for the user on a weaker model.
- The three reviewers. They do not need a blanket allow. Their blanket allow is a side effect of `tools: bash: true`. Binding them means they cannot push, run `sudo`, or reset and revert without a prompt, and it adds prompts only for `rm` temp cleanup.
- `build` and `plan` (built-in). They have no agent-level bash rule.

Roles that stay outside the shared bash rules:

- `policy-implementer`, `senior-implementer` and `junior-implementer`. They run `rm`, `git rebase`, `git reset` and `git revert` frequently and show no prompts today. Binding them would add many prompts for little benefit.

Changes per agent file in `.config/opencode/agents/`:

| Agent | Change |
| --- | --- |
| `maestro` | Remove `bash: true` from `tools:`. Keep `write: false` and `edit: false`. Replace `permission.bash` `git worktree*: allow` with `git rebase*: allow`. Keep the three `task` allows. |
| `brainstormer`, `planner`, `docs-writer` | Remove `bash: true` from `tools:` and remove the `permission.bash` block (`git commit*` and `git add*` allows). Keep `write: true` and `edit: true`. |
| `general` | Remove `bash: true` from `tools:` and remove `permission: bash: allow`. Keep `write: true` and `edit: true`. |
| `policy-implementer`, `senior-implementer`, `junior-implementer` | Remove `bash: true` from `tools:`. Keep `permission: bash: allow` as the single source of the blanket allow. |
| `code-reviewer`, `docs-reviewer-gpt`, `docs-reviewer-claude` | Remove `bash: true` from `tools:`. Keep `write: false`, `edit: false`, `write: deny` and `edit: deny`. |
| `opencode-loop-local` | No change. It keeps `"*": deny`. |

Notes on these choices:

- Removing `bash: true` does not remove the bash tool. Bash stays available unless a rule denies it.
- Maestro keeps its `tools: write: false` and `edit: false`. They compile to `edit *` deny. No extra `write` or `edit` permission entry is needed. The `tools:` entries state the role's intent directly, and Maestro should do what its role defines instead of working around a denial.
- Maestro gets `git rebase*: allow` because it rebases before every local merge. The block has no blanket rule, so every other shared bash rule still applies to Maestro.
- The `write: deny` entry in the reviewers is probably inert, because the write tool uses the `edit` permission. This design does not change it. The `edit` denial is redundant with the compiled `tools` denial and stays for the same reason.
- The `write: true` and `edit: true` entries compile to `edit *` allow. The shared config has no `edit` rule, so this has no effect today and this design leaves it.

## Configuration shape

Keep the shared bash permission block simple:

- one broad baseline allow rule
- a small ask section after it
- a small deny section after that, or otherwise ordered so the intended later override wins

Do not preserve the existing long allow list once the broad allow baseline exists. Keeping both would add maintenance noise without changing behavior.

Keep the shared `read` block simple too:

- preserve a cautious `.env` baseline
- add only narrow allows for recurring lane metadata files
- do not broaden the policy to unrelated `.env` files

Keep the shared `external_directory` block simple too:

- one broad ask baseline
- a small allow list for approved repository-owned and agent-owned runtime roots
- no broad allow for generic host roots

Keep the agent frontmatter simple too:

- each agent has at most one source of a blanket bash allow, and it is an explicit `permission.bash: allow`
- no agent uses `tools: bash: true`
- bound roles have no agent-level bash rule, except Maestro's `git rebase*` allow

## Verification

The implementation plan must use behavioral verification, not only source inspection.

At minimum, verify in a fresh OpenCode session after restart that:

- a routine command such as `git status --short --branch` runs without a permission prompt
- `git rebase main` asks before execution
- `git reset --hard HEAD~1` asks before execution
- `git revert HEAD` asks before execution
- `git push origin main` is denied before execution
- `sudo true` is denied before execution
- `rm --help` or another safe `rm ...` sample asks before execution
- `scp --help` or another safe `scp ...` sample asks before execution
- a compound line such as `git status --short && git rebase main` asks because the rebase subcommand asks
- reading `../state/hub/etc/install.env` or the equivalent path from a deeper worktree no longer asks
- reading `../state/.../lane-binding.env` or the equivalent path from a deeper worktree no longer asks
- reading an unrelated `.env` file still asks
- reading a path under `/home/agent/.cache/opencode/**` no longer asks
- reading a path under `/home/agent/.config/nono/**` no longer asks
- reading an outside path such as `/*` still asks

Also verify these per-agent behaviors in fresh sessions of the named roles:

- `brainstormer`, `planner` and `docs-writer`: `git add` and `git commit` run without a prompt, and `git rebase main` asks
- Maestro: `git rebase main` runs without a prompt, `git push origin main` is denied, and `rm -rf <temp dir>` asks
- `general`: `git rebase main` asks and `rm -rf <temp dir>` asks
- a reviewer: `rm -rf <temp dir>` asks, `git push origin main` is denied, and an edit attempt is still denied
- `senior-implementer`: `rm -rf <temp dir>` still runs without a prompt

Also verify these structural conditions, using `opencode-raw debug agent <name>` or an equivalent dump of the resolved rule list:

- the config file parses correctly
- the final rule order matches the intended precedence
- per-agent denies for reviewer write and edit access are unchanged
- `opencode-loop-local` still denies all permissions
- Maestro, `brainstormer`, `planner`, `docs-writer`, `general` and the three reviewers have no `bash *` allow after the shared rules, and Maestro's only agent-level bash rule is `git rebase*` allow
- `policy-implementer`, `senior-implementer` and `junior-implementer` each have exactly one `bash *` allow after the shared rules
- Maestro and the reviewers still have `edit *` deny, and the authors and `general` still have `edit *` allow

If designated runtime checks require a context outside this sandbox, ask the human to run them and return the output. Do not treat sandbox-only evidence as proof for a different runtime.

## Deployment and rollback

OpenCode loads configuration at startup. After deployment, restart OpenCode before checking behavior in a new session. Existing sessions retain their current permissions.

Rollback is a revert of the config change followed by another restart. Because rule order is significant, rollback verification must confirm the active rule set rather than assume the previous behavior returned.

## Risks and limits

- Broad allow reduces friction, but it also removes prompts for commands that were previously reviewed case by case.
- Literal wildcard matching is not a hard security boundary. Wrapped commands, generated commands and some flag-in-the-middle forms can bypass narrow ask or deny rules.
- The design depends on rule order. A later misplaced broad rule could silently override a narrow protection.
- Adding narrow `read` allows for lane metadata reduces friction, but it also makes those metadata files readable without a prompt. Keep the allow list limited to stable operational files, not general `.env` paths.
- Expanding `external_directory` allows on agent-owned paths reduces friction, but it also makes those runtime trees readable without a prompt. Keep the allow list narrow and evidence-based.
- The separate bash tool-description commit instruction remains a distinct control. This design does not by itself authorize commits.
- The three implementer roles keep a blanket bash allow. The shared ask and deny rules, including `git push*` and `sudo*`, do not bind them. This keeps their current behavior and is a known gap, not a bug. A later change can bind them if the evidence supports it.
- Maestro cannot push. The `git push*` deny binds it. This is accepted for now.
- Bound roles now prompt for `rm` and `git rebase*`, `git reset*`, `git revert*`. The reviewers and Maestro prompt for temp-directory cleanup. If this proves too noisy, narrow the `rm *` ask rather than restoring a blanket allow.
- Compiled `tools:` rules and `permission:` rules interact in ways that are easy to miss. The verification list therefore checks the resolved rule list, not only the frontmatter text.
- The agent evidence comes from a log that mixes configuration eras and role names, and its attribution is approximate.

## User Check-in

Review this written design before plan writing or implementation. Confirm the bash, `read` and `external_directory` scope, the broad-allow plus small ask/deny bash policy (including `rm *` and the `ssh*` family as asks and `git push*` and `sudo*` as denies), the narrow lane-metadata read allows, the targeted `external_directory` allows, the per-agent overrides (which roles the shared bash rules bind, and which roles keep a blanket allow), and the documented matching limits, or request revisions.
