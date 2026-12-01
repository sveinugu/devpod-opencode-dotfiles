# Semi-YOLO OpenCode bash permissions

Date: 2026-12-01
Status: Proposed; direction agreed, written design pending review

## Goal and scope

Reduce routine permission prompts in this repository's OpenCode setup without moving to full trust. The design changes the shared `permission.bash` policy in `.config/opencode/opencode.jsonc` from an ask-first baseline to an allow-first baseline with a small explicit ask and deny set.

This design applies only to the shared bash permission rules. It does not widen reviewer write or edit permissions, does not change `opencode-loop-local`'s deny-all policy, does not change `external_directory` rules, and does not modify the separate bash tool-description commit instruction.

The intent is operational, not security-hardening. OpenCode's shell permission matching is literal and pattern-based. It can reduce accidental dangerous commands and user interruption, but it is not a complete boundary against wrapped or generated shell behavior.

## Evidence and rationale

Post-`77fbe4972cffad155c88eb99f640a97d52180b83` log data shows that the current ask-first baseline still creates frequent low-value prompts after the recent policy refactor. In the observed window, OpenCode recorded 81 bash asks, 43 `external_directory` asks, 27 read asks and 4 edit asks, while overall evaluated actions were 16,445 allow, 196 ask and 1 deny.

The most common bash asks were routine commands such as `git status --short --branch`, `git diff --check`, `bash tests/run.sh static`, `git status --short`, `git log --oneline -10` and `git rebase main`. This indicates that the current baseline still interrupts common review and verification work.

OpenCode source at v1.19.6 shows two matching details that matter for this design:

- Permission rule order is significant. Evaluation uses `findLast(...)`, so the last matching rule wins.
- The shell tool parses a command line into shell `command` nodes and checks each command node separately.

Those behaviors support a broad allow rule with later narrow ask and deny overrides. They also mean a plain `git rebase*` rule already catches the `git rebase ...` part of a compound line such as `git status && git rebase main`.

## Proposed behavior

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

## Configuration shape

Keep the shared bash permission block simple:

- one broad baseline allow rule
- a small deny section after it
- a small ask section after that, or otherwise ordered so the intended later override wins

Do not preserve the existing long allow list once the broad allow baseline exists. Keeping both would add maintenance noise without changing behavior.

Do not change the existing `external_directory` policy in this design. Its asks should continue to protect access outside the approved workspace paths.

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
- The separate bash tool-description commit instruction remains a distinct control. This design does not by itself authorize commits.

## User Check-in

Review this written design before plan writing or implementation. Confirm the scope, the broad-allow plus small ask/deny policy, and the documented matching limits, or request revisions.
