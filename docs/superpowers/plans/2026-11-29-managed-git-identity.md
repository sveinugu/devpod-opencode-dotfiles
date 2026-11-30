# Managed Git Identity Implementation Plan

> **For agentic workers:** After the user approves this revised plan, Maestro resumes implementation under the delivery workflow, subject to the check-ins below. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Provision the host-selected Git identity for the human environment, synchronize it to the agent at each new OpenCode launch, and keep removal of local overrides manual.

**Architecture:** DevSpace provisions only the human-global identity; it does not configure the agent or write hub-local identity. The OpenCode wrapper reads the human-global pair and passes it as literal environment data to a narrowly scoped pre-sandbox step that updates and verifies the agent-global pair before `opencode-raw` starts. Managed children inherit global defaults unless they have local overrides; the child report is read-only.

**Tech Stack:** Bash, Git, DevSpace, Kubernetes, and the existing context-specific shell tests.

**Spec:** [Managed Git identity](../specs/2026-11-26-managed-git-identity-design.md), amended at `763e75e` with check-in wording corrected at `db08654`.

## Global Constraints

- The existing host identity source-selection rules remain in effect. Do not derive the identity from `gh`. Existing commits are not rewritten.
- Preserve intentional backslashes. Do not strip backslashes to correct the observed name.
- Preserve unrelated global settings, unrelated hub configuration, and existing managed-child local overrides. Repository-local identity continues to take precedence over global identity.
- Provisioning must not write hub-local name or email entries, including on repeated runs. New managed children must not receive copied local identity entries by default.
- Synchronize at each new OpenCode launch. Existing sessions and agent processes outside the OpenCode launch chain are not guaranteed to synchronize.
- Update only agent-global `user.name` and `user.email`. Preserve config ownership and permissions. Do not grant the sandbox write access or broaden sudo into a general-purpose write capability.
- Stop the launch with a clear error if the source pair is incomplete, an update fails, or verification fails. An attempt can leave one field updated; do not claim an atomic two-field update. Do not add separate locking or a transaction unless a small fix is clearly needed.
- Do not invent missing identity fields. Report incomplete identity before migration. Do not remove a working hub-local identity in reliance on incomplete globals.
- Child-local removal is a one-off manual operation by the user, only after review. Do not add an automated child-removal command.
- Use the [designated test contexts](../../../tests/README.md). The user runs host, DevSpace, and outside-nono or `vscode` checks and changes that agents cannot perform. Label user-supplied evidence separately from agent-run results.

## User Check-in — Revised plan, test contracts, and launch authority

The user approved the spec amendment after work began on the host-to-human transport. Review and approve this revised plan before dependent implementation resumes. Offer the revised test contracts for user review before implementing interface-defining tests.

Before implementing Task 2, obtain security review of the proposed launch authority and its tests. Show the trust boundary for the source, the environment handoff, the fixed agent account and config destination, and the checks that prevent writes outside the two approved keys. The spec amendment review did not approve a launch authority. If the review exposes a material design or permission change, bring it and the revised contract back before dependent work.

## Task 1: Trace the malformed value and provision human-global identity

**Source map:** `scripts/resolve-git-identity.sh` selects the input and emits assignments. `devspace.yaml` evaluates those assignments and forwards `HUB_GITHUB_USER_NAME` and `HUB_GITHUB_USER_EMAIL` into the pod. `scripts/provision-workspace.sh` writes the provided fields to the human-global Git config. `scripts/setup-host-bare-hub.sh` is a separate host bootstrap tool: investigate it if the trace points there, but do not change its normal identity behavior as part of DevSpace provisioning.

**Inherited work:** Keep the resolver quoting and prompt-test changes at `579d4d5`, `2d0fbaf`, `8d7ac0a`, and `33df064`. They are compatible with the amended design and were outside the spec amendment review. `tests/devspace/test_git_identity_eval.sh` isolates the real DevSpace evaluator; it does not cover forwarding into the pod, the Git writes, or the origin of the live malformed value on its own.

- [ ] Compare the exact selected input, resolver output, values after DevSpace evaluation, arguments received by the pod, and values Git returns with scope and origin. For the observed name, distinguish an actual backslash from escaping in a shell or Git config file. Use synthetic values for boundary tracing. Obtain narrowly scoped evidence from the user for the live host input or stages the agent cannot reach; do not dump environment variables or unrelated config.
- [ ] Record the first boundary where the value changes, or record which evidence is unavailable and why. If the selected host value is already wrong, ask the user to correct that source and verify the corrected input; do not claim a pipeline defect. If the trace reproduces a code defect, add a failing regression at the responsible boundary and fix that boundary, not the stored symptom. If evidence is inconclusive, report the limit without adding a speculative transformation.
- [ ] Use `tests/host/test_resolve_git_identity.sh` for source selection and `tests/host/test_workspace_provision.sh` for observable Git config changes. Run `tests/devspace/test_git_identity_eval.sh` explicitly on the host; it is not part of `tests/run.sh`. The user exercises actual DevSpace provisioning in production to verify host-to-human transport and its effects. Follow the production check-in below. Keep the evaluator regression, full pipeline evidence, and host fixture results separate. If the transport changes again, update any affected checks in `tests/pod-inside-nono/test_devspace_command_surface.sh` without replacing behavioral coverage with source-text assertions.
- [ ] Verify that the provisioner writes identity only at human-global scope. Do not initialize, copy, or refresh agent-global identity in the provisioner. For each changed executable slice, verify the new test fails for the intended reason, make it pass, then record a separate refactor checkpoint and re-run the affected checks.

| Test contract | Context and expected result |
| --- | --- |
| Source selection | Host resolver tests cover explicit fields, accepted host global values, interactive missing fields, manual input, and noninteractive operation under the existing rules. Use a `gh` sentinel to detect an identity lookup rather than depending on `gh` being unavailable. |
| Exact host-to-human transport | In the real DevSpace path, use `Casey Example`, `Casey\ Example`, and `Casey O'Example` as separate fixtures, with `casey@example.test`. Query the human-global values and compare them with the literal inputs. |
| Preserve settings and scope | In fixtures, seed unrelated human-global and hub-local settings and an independent agent-global pair. Provision updates the human-global pair only. A fresh hub has neither identity key at local scope; an existing hub-local pair survives provision unchanged until manual migration. The agent-global pair does not change on provision. |
| Missing input | Missing name, missing email, or neither produces no invented value. Report the incomplete selection. An existing working hub-local identity remains intact, including after a repeated run. |

## Task 2: Synchronize agent-global identity at OpenCode launch

**Source map:** `.config/opencode/bin/opencode` is the human-side wrapper. `scripts/lib/launch-opencode-nono.sh` is installed by `Dockerfile` as `/usr/local/libexec/dotfiles-launch-opencode-nono`, the root-owned handoff to `setpriv`, nono, and `/usr/local/bin/opencode-raw`. Review `Dockerfile` and `k8s/devspace-bare-hub/workspace-deployment.yaml` for the installed authorization and separate `/home/vscode` and `/home/agent` mounts. The deployment initializes `/home/agent/.gitconfig`; `.config/nono/profiles/devspace-opencode-secure.jsonc` must keep that config read-only inside nono.

- [ ] After the launch authority review, use the human wrapper and reviewed pre-sandbox handoff for the two identity fields. The wrapper reads them fresh from trusted human-global Git config, not from a local repo, inherited identity variables, command-scope Git overrides, or `gh`. Pass only the two values as literal environment data. Do not evaluate them as shell code or let them select a command, Git config key, account, or path. Scope that data to the handoff; the synced Git config, not an identity environment override on `opencode-raw`, supplies the agent default.
- [ ] Use the reviewed, narrowly scoped pre-sandbox step to update and verify only the fixed agent's global identity. Review executable, account, config destination, and environment selection together: launch inputs must not redirect the write to another account, a caller-selected config file, or another repository. Preserve unrelated entries and existing ownership and mode. If the design cannot do this without broadening write authority, stop and bring the boundary decision back to the user.
- [ ] Keep completion and direct raw invocations that do not start a wrapped session outside the sync contract. Check `tests/lib/chatgpt-gate.sh` and existing direct launch-helper callers for impact. Adapt fixtures where needed without adding a production bypass or weakening existing provider and launch checks.
- [ ] Extend `tests/pod-inside-nono/test_opencode_secure_wrapper_contract.sh` for the wrapper handoff, and retain `tests/pod-inside-nono/test_nono_identity_integration_contract.sh` and `tests/pod-inside-nono/test_nono_profile_layout.sh` as structural checks. Add a deployed launch behavior test at `tests/pod-outside-nono/test_opencode_git_identity_sync.sh` and register it in `tests/run.sh` under `pod-outside-nono`. The user runs the authorized deployed checks in production and verifies the effective values in a newly launched nono session. Follow the production check-in below. Use real Git and the installed launch boundary; a stub of OpenCode may show whether the launch was reached, but it does not prove privilege or sandbox enforcement.
- [ ] Verify each new behavior test fails for the intended reason, make it pass, then record a separate refactor checkpoint and re-run the affected checks. Record fixture, structural, and deployed evidence separately.

| Test contract | Context and expected result |
| --- | --- |
| Exact human-to-agent transport | Continue the Task 1 synthetic cases through a new wrapped launch. The human and agent global queries return the same literal name and email. In fixtures, seed different hub-local and inherited identity values; neither is the source. Change the human-global pair and launch again without provisioning; the new session reads the changed pair. |
| Fail closed | Test missing name and missing email separately. Use controlled fixtures to force a Git write failure and a failed or mismatched read-back. Each launch exits unsuccessfully with a clear error and does not start OpenCode. A previous agent-global pair is not a fallback. A partial write does not count as successful sync; do not assert rollback or atomicity. |
| Narrow authority and sandbox access | Verify that the deployed sync preserves existing ownership, mode, and unrelated agent-global settings. Use controlled fixtures to check that caller inputs cannot redirect the update or make it write another key, path, or account. In the newly launched nono session, verify the identity is readable but the config is not writable. Confirm the config is unchanged after the denied write. Structural checks alone do not establish these results. |

## Task 3: Verify inheritance and produce a read-only child report

**Source map:** `bin/clone-repo` and its bare-repo helpers define child creation. `scripts/lib/write-managed-repo-env.sh` describes managed-child layout. Use a read-only report entry point, `scripts/report-managed-git-identity.sh`, with the existing `HUB_WORKSPACE_ROOT` convention. Keep the report separate from `scripts/provision-workspace.sh` and `bin/repair-workspace`.

- [ ] Extend `tests/pod-inside-nono/test_public_repo_clone_behavior_core.sh` to verify that a newly managed child has neither local identity key and inherits the intended global defaults. Verify that an intentional child-local override still wins. Confirm child creation does not copy even a pre-existing hub-local value; change the creation path only if a test shows it copies one.
- [ ] Add `tests/pod-inside-nono/test_report_managed_git_identity.sh` to `tests/run.sh`. Use real Git fixtures to verify the report lists each affected child's local key and value, including single-field overrides and multiple values. A child inheriting globals does not appear as an override. Distinguish a clean result from one with invalid or ambiguous candidates. Compare relevant Git config before and after the report, including an unrelated repository.
- [ ] Limit discovery to managed children under the workspace's `repos/` directory. Verify each candidate's bare repository and attachment before reading its local identity. Reject escaped, aliased, invalid, or conflicting targets rather than guessing from a directory name. Do not follow symlinks out of the managed layout or execute metadata as shell code. Report skipped targets with the reason. Read local `user.name` and `user.email` only, not credentials or unrelated settings.
- [ ] Use `tests/host/test_workspace_provision.sh` and `tests/host/test_workspace_repair.sh` to cover preservation of a fixture's existing child-local identity across provision and repair. After fixture hub migration, repeated provision must not recreate hub-local keys or change the child-local pair. Verify human-global resolution after provision and agent-global resolution after the next successful wrapped launch using the authorized DevSpace and pod contexts. Apply the same red, green, and refactor checks to new behavior; retain existing behavior checks that already pass.

## User Check-in — Production checks and restoration

- [ ] Verify the changes with the designated fixture and structural checks before the user applies them. Show those results and, for the launch change, the security review. The user runs the production checks in their authorized shell and may temporarily set or unset the live global identity fields for synthetic transport and incomplete-input cases. Do not change live permissions, sudo, or the sandbox profile to induce failures. Check forced write and read-back failures in controlled fixtures instead.
- [ ] Before temporary changes, record the intended identity and the original settings to restore, including the config origins and any absent fields. Do not make commits or change hub or child overrides while synthetic values are active. After a run, even if it fails, restore the normal human identity and any host settings changed for the run. Once launch sync is installed, start a fresh wrapped OpenCode session and confirm the agent-global identity is back to the intended pair. If recovery fails, stop the production checks and report what did not restore.

## User Check-in — Verify intended values before manual hub removal

- [ ] After production checks and restoration, show the investigation result and test evidence. Confirm the selected host pair is complete and correct. Confirm both intended values at global scope in the human workspace shell and in the agent's actual nono session after a fresh OpenCode launch, using `git config --global --show-origin --get` for each key. In the verified hub checkout, use `git config --local --show-origin --get-all` to identify any masking hub-local entries and their origin. Stop if a global value is missing or mismatched, or if a hub-local entry cannot be attributed to a verified config file.
- [ ] The user removes only the identified hub-local `user.name` and `user.email` in their own authorized shell. Provision, repair, and agents do not perform this live removal. If either key is already absent, leave it absent. Preserve unrelated settings.
- [ ] Verify that neither local identity key remains and that the hub's effective pair resolves to the intended globals in both environments. After the user repeats provisioning, check the human side and confirm that local identity keys do not reappear. Check the agent side after the next successful OpenCode launch. Confirm unrelated configuration and child-local overrides remain intact.

## User Check-in — Review child overrides before any child removal

- [ ] Run the read-only report in an authorized context and present each reported child, local key, and value to the user. Mark invalid or ambiguous candidates as unresolved. The user already removed Omnipy's override; report what the live read finds, without recreating an override or treating a no-override result as a problem.
- [ ] Wait for the user's review. The user alone decides whether to remove any reported child-local entries and performs any removal manually. No removal is necessary to pass the report or inheritance checks. If the user removes an override, verify the effective identity in that child afterward.

## Review and handoff

- [ ] Match evidence to [all six acceptance criteria](../specs/2026-11-26-managed-git-identity-design.md#behavioral-acceptance). Identify which checks the agent ran, which the user supplied, and which remain unverified. Do not claim live migration or root-cause resolution without evidence.
- [ ] Offer the user first review and manual testing before independent review. At feature completion, record the pragmatic-programmer diagnostic and clean-code review. Check whether the work changes an existing entry in the [manual additions log](../change-records/manual-additions-log.md), especially the Git trust and agent config permissions entry. Follow the [authoring guide](../AGENTS.md) if a pointer is needed.
