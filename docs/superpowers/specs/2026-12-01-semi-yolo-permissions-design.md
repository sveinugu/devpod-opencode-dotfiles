# Semi-YOLO OpenCode bash, read and external-directory permissions

Date: 2026-12-01
Status: Proposed; direction agreed, written design pending review

## Goal and scope

Reduce routine permission prompts in this repository's OpenCode setup without moving to full trust. The design changes the shared `permission.bash` policy in `.config/opencode/opencode.jsonc` from an ask-first baseline to an allow-first baseline with a small explicit ask and deny set, adds a narrow shared `permission.read` allow list for recurring lane metadata files, and expands the shared `permission.external_directory` allow list for recurring agent-owned runtime paths.

This design applies only to the shared bash, `read` and `external_directory` permission rules. It does not widen reviewer write or edit permissions, does not change `opencode-loop-local`'s deny-all policy, and does not modify the separate bash tool-description commit instruction.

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

Then place narrow overrides after that baseline so they win by order.

### Deny set

Keep or add a small explicit deny set for clearly dangerous commands whose accidental execution is more costly than a prompt:

- `git push*`
- `rm *`
- `ssh*`
- `scp*`
- `sftp*`
- `ftp*`
- `sudo*`

These rules are convenience protections, not complete enforcement. They match literal command strings, so wrappers such as `bash -lc 'rm -rf ...'` are outside their reliable coverage.

### Ask set

Keep a small ask set for destructive history editing where a prompt still adds value:

- `git rebase*`
- `git reset*`
- `git revert*`

Remove the current shared ask rules for `git add*`, `git commit*`, `git worktree add*` and `sed -i*`. Those prompts create friction in normal workflows and do not fit the new small destructive-history ask set.

Per-agent policy remains in force. For example, reviewer write and edit denies still apply, and the separate workflow/tool-description controls still govern commit authority.

## Pattern and matching limits

Do not use `"*git rebase*": "ask"` as the primary rebase rule.

That infix pattern is valid, but it matches only commands that contain the exact contiguous substring `git rebase`. It does not match `git -C /repo rebase main`, because that string does not contain contiguous `git rebase`. It can also overmatch wrappers such as `bash -lc "git rebase main"`.

Use `git rebase*` as the primary ask rule instead. Because OpenCode parses and evaluates shell command nodes separately, this simple rule already covers ordinary `git rebase ...` commands inside compound lines.

This design accepts that flag-in-the-middle variants such as `git -C ... rebase ...` or `git -c ... rebase ...` may bypass the ask rule unless later evidence shows that targeted extra patterns are worth the added complexity. The same class of limit applies to the deny set. Semi-YOLO is therefore a friction-optimization policy, not a complete command-classification system.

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

## Configuration shape

Keep the shared bash permission block simple:

- one broad baseline allow rule
- a small deny section after it
- a small ask section after that, or otherwise ordered so the intended later override wins

Do not preserve the existing long allow list once the broad allow baseline exists. Keeping both would add maintenance noise without changing behavior.

Keep the shared `read` block simple too:

- preserve a cautious `.env` baseline
- add only narrow allows for recurring lane metadata files
- do not broaden the policy to unrelated `.env` files

Keep the shared `external_directory` block simple too:

- one broad ask baseline
- a small allow list for approved repository-owned and agent-owned runtime roots
- no broad allow for generic host roots

## Verification

The implementation plan must use behavioral verification, not only source inspection.

At minimum, verify in a fresh OpenCode session after restart that:

- a routine command such as `git status --short --branch` runs without a permission prompt
- `git rebase main` asks before execution
- `git reset --hard HEAD~1` asks before execution
- `git revert HEAD` asks before execution
- `git push origin main` is denied before execution
- `sudo true` is denied before execution
- `rm --help` or another safe `rm ...` sample is denied before execution
- a compound line such as `git status --short && git rebase main` asks because the rebase subcommand asks
- reading `../state/hub/etc/install.env` or the equivalent path from a deeper worktree no longer asks
- reading `../state/.../lane-binding.env` or the equivalent path from a deeper worktree no longer asks
- reading an unrelated `.env` file still asks
- reading a path under `/home/agent/.cache/opencode/**` no longer asks
- reading a path under `/home/agent/.config/nono/**` no longer asks
- reading an outside path such as `/*` still asks

Also verify these structural conditions:

- the config file parses correctly
- the final rule order matches the intended precedence
- per-agent denies for reviewer write and edit access are unchanged
- `opencode-loop-local` still denies all permissions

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

## User Check-in

Review this written design before plan writing or implementation. Confirm the bash, `read` and `external_directory` scope, the broad-allow plus small ask/deny bash policy, the narrow lane-metadata read allows, the targeted `external_directory` allows, and the documented matching limits, or request revisions.
