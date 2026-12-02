# Semi-YOLO Permissions Implementation Plan

> **For agentic workers:** Maestro delegates this executable plan to the senior implementer after plan approval. Implement task by task with the TDD and refactor checkpoints in `delivery-workflow`. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the ask-first shared bash policy with an allow-first policy that has a small ask and deny set. Add narrow `read` and `external_directory` allows, and make the per-agent bash frontmatter match the approved binding choices.

**Architecture:** Change one shared configuration file and the bash-related frontmatter of eleven agent files. Verify the result with one runtime contract test. The test resolves each agent's real rule list with the pinned OpenCode binary against an isolated copy of this checkout's configuration. It then evaluates sample permission requests with a last-match evaluator that mirrors OpenCode 1.19.6. The human confirms prompts and denials in fresh sessions after deployment.

**Tech Stack:** OpenCode 1.19.6 (`opencode-raw debug agent`), JSONC configuration, Markdown agent frontmatter, Bash and Python 3 test scripts.

**Spec:** [Semi-YOLO OpenCode bash, read and external-directory permissions](../specs/2026-12-01-semi-yolo-permissions-design.md), revision `87d486d`. The user approved this revision ("approve", relayed in the planning packet). The spec's status line still reads "Proposed"; the spec owner can update it.

## Global Constraints

- The shared bash block order is: baseline `"*": "allow"`, then the asks `git rebase*`, `git reset*`, `git revert*`, `rm *`, `ssh*`, `scp*`, `sftp*`, `ftp*`, then the denies `git push*`, `sudo*`. Remove all other shared bash rules.
- The shared `read` block is `"*.env": "ask"`, `"*state/hub/etc/install.env": "allow"`, `"*state/*/lane-binding.env": "allow"`, in that order.
- `external_directory` keeps `"**": "ask"` and the six current allows, and adds `/home/agent/.cache/opencode/**` and `/home/agent/.config/nono/**`. Do not add `/*`, `/home/agent/**`, `/workspace-storage/**` or other generic host roots.
- Agent frontmatter changes are exactly those in the spec's "Agent overrides" table. No agent keeps `tools: bash: true`. Do not change reviewer write or edit denials, Maestro's `task` allows, `model`, `temperature` or any other key.
- Do not change `opencode-loop-local`. It is an installer-generated file and is not tracked in this repository.
- Do not change the bash tool-description commit instruction or its plugin.
- These rules reduce friction. They are not a security boundary. Do not add patterns for wrapped commands or flag-in-the-middle forms (for example `git -C <dir> rebase`).
- Runtime evidence for the human's OpenCode runtime comes from the human. A sandbox run is not proof for a different runtime.

## Files

| File | Change |
| --- | --- |
| `.config/opencode/opencode.jsonc` | Replace the `permission` block (Task 1). |
| `.config/opencode/agents/*.md` (11 files) | Change the bash-related `tools:` and `permission:` entries (Task 2). |
| `tests/pod-inside-nono/test_opencode_permission_policy_contract.sh` | New runtime contract test (Tasks 1 and 2). |
| `tests/run.sh` | Register the new test in `pod-inside-nono`. Remove the retired static test (Task 2). |
| `tests/static/test_general_agent_permissions_contract.sh` | Delete (Task 2). Its contract ("general equals senior equals `bash: allow`") is the opposite of the approved spec. The new test replaces it. |
| `docs/superpowers/change-records/manual-additions-log.md` | Add a short pointer entry (Task 2). |

## Test design

One test file holds all automated checks: `tests/pod-inside-nono/test_opencode_permission_policy_contract.sh`. Model it on `tests/pod-inside-nono/test_opencode_config_precedence_regression.sh`:

- Start with `require_pod_inside_nono_test`. Create the temporary root with `context_resolve_temp_root_workspace_or_fail` and `context_make_test_tmpdir`, and remove it in an `EXIT` trap.
- Copy this checkout's `.config/opencode/opencode.jsonc` and `.config/opencode/agents/*.md` into `<tmp>/config/opencode/`. Run `opencode-raw debug agent <name> --pure` for each agent, with `OPENCODE_CONFIG_CONTENT`, `OPENCODE_CONFIG` and `OPENCODE_CONFIG_DIR` unset and all four `XDG_*_HOME` variables inside the fixture. Parse the JSON `permission` array. A parse or launch failure fails the test, which also checks that the configuration loads.
- Fail with a clear message if `opencode-raw --version` is not `1.19.6`. The evaluator mirrors that version only. On an upgrade, check the matcher again and then update the pinned version.

The resolved rule lists come from the real binary. Only the last step is mirrored: the matcher (`Wildcard.match`, confirmed in the 1.19.6 binary) and last-match evaluation (`findLast`). Explain this in the test header. The evaluator does not reproduce how OpenCode builds the request pattern, such as shell parsing or relative read paths. The fresh-session checks in Task 3 cover that.

Plan example of the evaluator interface:

```python
def wildcard_match(text, pattern):
    # Mirrors OpenCode 1.19.6 Wildcard.match.
    text = text.replace("\\", "/")
    regex = re.sub(r"[.+^${}()|\[\]\\]", lambda m: "\\" + m.group(0), pattern.replace("\\", "/"))
    regex = regex.replace("*", ".*").replace("?", ".")
    if regex.endswith(" .*"):
        regex = regex[:-3] + "( .*)?"
    return re.fullmatch(regex, text, re.S) is not None

def decide(rules, permission, pattern):
    # Last matching rule wins. No match means ask.
    action = "ask"
    for rule in rules:
        if wildcard_match(permission, rule["permission"]) and wildcard_match(pattern, rule["pattern"]):
            action = rule["action"]
    return action
```

Write the cases as data tables of `(agent, permission, pattern, expected)`. Report every failing row with its agent, input, expected and actual decision, not only the first. The tables below are the acceptance contract for review before implementation.

## User Check-in — Before implementation

Approve this plan before implementation dispatch. In particular, review these points:

- The case tables in Tasks 1 and 2. They define the observable behavior.
- The test approach: real rule resolution plus a mirrored, version-pinned evaluator.
- The deletion of `tests/static/test_general_agent_permissions_contract.sh`. After this change, agent permission checks run only in the `pod-inside-nono` suite. Host-only runs of the static suite no longer check them.

## Task 1: Shared semi-YOLO permission block

**Files:** create the test, register it in `tests/run.sh` under `pod-inside-nono`, modify `.config/opencode/opencode.jsonc`.

Use `build` as the probe agent. It has no agent-level permission rules, so its decisions show the shared rules.

- [ ] Write the test with the fixture, evaluator and the shared cases below. Run `bash tests/pod-inside-nono/test_opencode_permission_policy_contract.sh`. Record the red result. Against the current configuration, at least the `git commit`, `bin/new-worktree`, `rm`, `scp`, `sudo`, `read` and `.cache/opencode` rows must fail.
- [ ] Replace the `permission` block in `.config/opencode/opencode.jsonc` with the shapes in the spec ("Bash policy", "Ask set", "Deny set", "Read policy", "External-directory policy"), in the order given in Global Constraints. Keep the other content of the file, including comments, unchanged.
- [ ] Run the test to green. Do the refactor checkpoint on the test and the configuration block, record the result, and run the test again.
- [ ] Run `bash tests/run.sh static` and `git diff --check`. Commit, for example `feat: adopt semi-YOLO shared permissions`.

Shared bash cases (agent `build`):

| Input | Expected |
| --- | --- |
| `git status --short --branch` | allow |
| `git add -A` | allow |
| `git commit -m x` | allow |
| `git worktree add ../x` | allow |
| `sed -i s/a/b/ file` | allow |
| `bin/new-worktree x` | allow |
| `bash tests/run.sh static` | allow |
| `git rebase main` | ask |
| `git reset --hard HEAD~1` | ask |
| `git revert HEAD` | ask |
| `rm --help` | ask |
| `rm -rf /tmp/x` | ask |
| `ssh host` | ask |
| `scp --help` | ask |
| `sftp host` | ask |
| `ftp host` | ask |
| `git push origin main` | deny |
| `sudo true` | deny |
| `sudo -n true` | deny |

Shared `read` cases (agent `build`). The paths are relative to a worktree at each managed depth:

| Input | Expected |
| --- | --- |
| `../state/hub/etc/install.env` | allow |
| `../../state/hub/etc/install.env` | allow |
| `../../../../state/hub/etc/install.env` | allow |
| `../../state/hub/work/semi-yolo-permissions/lane-binding.env` | allow |
| `../../../../state/repos/x/work/y/lane-binding.env` | allow |
| `.env` | ask |
| `config/app.env` | ask |
| `../../state/hub/etc/other.env` | ask |
| `README.md` | allow |

Shared `external_directory` cases (agent `build`). The input is the directory glob that OpenCode checks:

| Input | Expected |
| --- | --- |
| `/home/agent/.cache/opencode/packages/superpowers/skills/*` | allow |
| `/home/agent/.config/nono/packages/*` | allow |
| `/workspaces/dotfiles/state/hub/etc/*` | allow |
| `/tmp/x/*` | allow |
| `/etc/*` | ask |
| `/home/agent/*` | ask |
| `/home/agent/.cache/uv/*` | ask |
| `/home/agent/.npm/*` | ask |
| `/workspace-storage/x/*` | ask |
| `/proc/1/*` | ask |

Structural case: the ordered list of `(pattern, action)` for `bash` rules in the resolved list of `build` equals the Global Constraints order exactly.

## Task 2: Agent bash overrides

**Files:** modify the eleven agent files in `.config/opencode/agents/`, extend the test, delete `tests/static/test_general_agent_permissions_contract.sh` and remove it from `tests/run.sh`, and update the manual additions log.

- [ ] Add the per-agent cases and the structural cases below to the test. Run the test. Record the red result. Against the Task 1 configuration, at least these rows must fail: the reviewers' `git push` and `rm`, Maestro's `git rebase`, and `general`'s `rm`.
- [ ] Change the agent frontmatter exactly as in the spec's "Agent overrides" table. Delete the static test and its `tests/run.sh` entry.
- [ ] Run the test to green. Do the refactor checkpoint and record the result. Run `bash tests/run.sh static`, `bash tests/pod-inside-nono/test_opencode_config_precedence_regression.sh` and `git diff --check`. Commit, for example `feat: bind agent bash rules to shared policy`.
- [ ] After that commit, add a short pointer entry to `docs/superpowers/change-records/manual-additions-log.md`. It records that this spec/plan cycle supersedes the general-agent Bash equivalence in the `2026-11-19 · 8adb747, 1d147e8` entry. Link the spec and this plan, and use the real implementation commit hashes. Do not duplicate the design. Do not claim deployment or runtime verification. Commit, for example `docs: log semi-YOLO permission transition`.

Per-agent decision cases:

| Agents | Input | Expected |
| --- | --- | --- |
| `brainstormer`, `planner`, `docs-writer` | bash `git add -A` | allow |
| `brainstormer`, `planner`, `docs-writer` | bash `git commit -m x` | allow |
| `brainstormer`, `planner`, `docs-writer` | bash `git rebase main` | ask |
| `maestro` | bash `git rebase main` | allow |
| `maestro` | bash `git worktree add ../x` | allow |
| `maestro` | bash `git push origin main` | deny |
| `maestro` | bash `rm -rf /tmp/x` | ask |
| `general` | bash `git rebase main` | ask |
| `general` | bash `rm -rf /tmp/x` | ask |
| `code-reviewer`, `docs-reviewer-gpt`, `docs-reviewer-claude` | bash `rm -rf /tmp/x` | ask |
| `code-reviewer`, `docs-reviewer-gpt`, `docs-reviewer-claude` | bash `git push origin main` | deny |
| `code-reviewer`, `docs-reviewer-gpt`, `docs-reviewer-claude` | bash `uv run pytest` | allow |
| `policy-implementer`, `senior-implementer`, `junior-implementer` | bash `rm -rf /tmp/x` | allow |
| `maestro`, the three reviewers | edit `foo.md` | deny |
| `brainstormer`, `planner`, `docs-writer`, `general`, the three implementers | edit `foo.md` | allow |

Structural cases, from each resolved rule list:

- `build`, `plan`, `brainstormer`, `planner`, `docs-writer`, `general` and the three reviewers: the ordered `bash` rules equal the shared list exactly. No agent-level bash rule follows it.
- `maestro`: the ordered `bash` rules equal the shared list followed by one `git rebase*` allow.
- The three implementers: the ordered `bash` rules equal the shared list followed by one `*` allow.
- The three reviewers still have a `write` rule with pattern `*` and action `deny`.

## Task 3: Deployment and fresh-session verification

The agent configuration at `~/.config/opencode` is a symlink to `/workspaces/dotfiles/main/.config/opencode`. Deployment therefore happens when Maestro merges this branch into `main`. Running sessions keep their current permissions until OpenCode restarts.

- [ ] After review and the merge, ask the human to restart OpenCode.
- [ ] Run `opencode-raw debug agent <name>` against the installed configuration (no fixture) for `maestro`, `code-reviewer`, `senior-implementer` and `opencode-loop-local`. Confirm that the first three resolve as in Task 2, and that `opencode-loop-local` still ends with its `*` deny, so bash `git status`, read `README.md` and edit `foo.md` all resolve to deny. This is a read-only check in the agent's own context.

### User Check-in — Fresh-session evidence

- [ ] Ask the human to run the spec's fresh-session checks and return the results. Recommend this setup so that a wrong `allow` cannot cause damage:
  - Run the git and `rm` samples in a scratch Git repository under `TMPDIR`. Give it one commit, a `main` branch and an `origin` remote that points to a local bare repository in the same scratch directory.
  - Run the `read` samples from `/workspaces/dotfiles/main` and from a `work/<branch>` worktree.
  - When a prompt appears, the human rejects it.
- [ ] The checklist is the spec's "Verification" list. It includes the compound line `git status --short && git rebase main` (expected: ask). Only a real session can check this line, because the test does not reproduce shell parsing. The per-agent checks use fresh sessions of `brainstormer`, `planner`, `docs-writer`, `maestro`, `general`, one reviewer and `senior-implementer`.
- [ ] Record which runtime and user produced each result. If a check fails, stop and report it. Do not weaken the test or the configuration to make it pass.

Rollback: revert the implementation commits on `main` and restart OpenCode. Then use `opencode-raw debug agent` against the installed configuration to confirm that the active rule list is the previous one. Do not assume the previous behavior returned.

## Completion

Before handback, run the pragmatic-programmer diagnostic and the clean-code review on the changed test and configuration. Report the results as `review-completion.md` requires. Report `bash tests/run.sh static`, the new test and the precedence regression test as agent-run evidence. Report the Task 3 session checks as human-supplied evidence, or as not yet run.

## Spec coverage

| Spec section | Covered by |
| --- | --- |
| Bash policy, ask set, deny set, configuration shape | Task 1 shared bash cases and order check |
| Pattern and matching limits | Global Constraints (no extra patterns). Task 3 compound-line check. |
| Read policy | Task 1 `read` cases; Task 3 session reads |
| External-directory policy | Task 1 `external_directory` cases |
| Agent overrides | Task 2 decision and structural cases |
| Verification: fresh-session list | Task 3 User Check-in |
| Verification: structural list | Tasks 1 and 2 structural cases. Task 3 installed-config check, including `opencode-loop-local`. |
| Deployment and rollback | Task 3 |
| Risks and limits | Global Constraints. No task widens the scope. |
