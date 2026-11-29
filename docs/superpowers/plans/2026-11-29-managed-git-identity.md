# Managed Git Identity Implementation Plan

> **For agentic workers:** After the user approves this plan, Maestro delegates implementation under the delivery workflow. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Use the identity selected on the host as the Git global default in the human and agent environments, and let the user review local overrides before removing any.

**Architecture:** Trace identity through the real DevSpace provision path and fix the boundary that introduces the malformed value, if reproduced. Provision global defaults in each runtime instead of writing the hub's local identity. Keep child reporting read-only and live removal manual.

**Tech Stack:** Bash, Git, DevSpace, Kubernetes, and the existing context-specific shell tests.

**Spec:** [Managed Git identity](../specs/2026-11-26-managed-git-identity-design.md) at `589715a`.

## Global Constraints

- The existing host identity source-selection rules remain in effect. Do not derive the identity from `gh`. Existing commits are not rewritten.
- Preserve intentional backslashes. Do not strip backslashes to correct the observed name.
- Preserve unrelated global settings, unrelated hub configuration, and existing managed-child local overrides. Repository-local identity continues to take precedence over global identity.
- Provisioning must not write hub-local name or email entries, including on repeated runs. New managed children must not receive copied local identity entries by default.
- Do not invent missing identity fields. Report incomplete identity before migration. Do not remove a working hub-local identity in reliance on incomplete globals.
- Child-local removal is a one-off manual operation by the user, only after review. Do not add an automated child-removal command.
- Use the [designated test contexts](../../../tests/README.md). The user runs host, DevSpace, and outside-nono or `vscode` checks and changes that agents cannot perform. Label user-supplied evidence separately from agent-run results.

## User Check-in — Plan and test contracts

Review and approve this plan before Maestro delegates implementation. Offer the test contracts below for user review before implementing interface-defining tests. If tracing changes the proposed test boundary or exposes a material design or permission change, bring the revised contract back before dependent work.

## Task 1: Trace the malformed value and provision both global identities

**Source map:** `scripts/resolve-git-identity.sh` selects the input and emits assignments. `devspace.yaml` evaluates those assignments and forwards `HUB_GITHUB_USER_NAME` and `HUB_GITHUB_USER_EMAIL` into the pod. `scripts/provision-workspace.sh` currently writes those values into the hub's shared `.bare` config. Inspect `Dockerfile` and `k8s/devspace-bare-hub/workspace-deployment.yaml` for the runtime users, separate `/home/vscode` and `/home/agent` mounts, and existing ownership and permission boundaries. Check `scripts/setup-host-bare-hub.sh` as an alternate historical local writer if the evidence points there; it is not called by the DevSpace pipeline.

- [ ] Compare the exact selected input, resolver output, values after DevSpace evaluation, arguments received by the pod, and values Git returns with scope and origin. For the observed name, distinguish an actual backslash from escaping in a shell or Git config file. Use synthetic values for boundary tracing. Obtain narrowly scoped evidence from the user for the live host input or stages the agent cannot reach; do not dump environment variables or unrelated config.
- [ ] Record the first boundary where the value changes, or record which evidence is unavailable and why. If the selected host value is already wrong, ask the user to correct that source and verify the corrected input; do not claim a pipeline defect. If the trace reproduces a code defect, add a failing regression at the responsible boundary and fix that boundary, not the stored symptom. If evidence is inconclusive, report the limit without adding a speculative transformation.
- [ ] Use `tests/host/test_resolve_git_identity.sh` for source-selection behavior and update the identity cases in `tests/host/test_workspace_provision.sh` for observable provisioning effects. Exercise the actual DevSpace pipeline in a disposable workspace for the transport and two-user checks. A Bash evaluation or a stubbed `kubectl` can narrow the fault, but cannot establish real DevSpace or pod behavior. If the transport changes, update the affected identity checks in `tests/pod-inside-nono/test_devspace_command_surface.sh` without replacing behavioral coverage with source-text assertions.
- [ ] Replace the provisioner's local identity writes with global defaults for the two runtime users. Verify the destination, ownership, and effective value as each user, including inside nono for the agent. Preserve existing settings and the agent's read-only sandbox access to its global Git config. If the authorized provision path cannot set both defaults, stop and bring the required deployment-boundary change to the user; do not broaden sudo, sandbox write access, or silently substitute system-wide Git config.
- [ ] For each executable slice, verify the new test fails for the intended reason, make it pass, and record a separate refactor checkpoint. Re-run the affected checks after that checkpoint. Record the real pipeline result separately from host fixture results.

| Test contract | Context and expected result |
| --- | --- |
| Source selection | Host resolver tests cover explicit fields, accepted host global values, interactive missing fields, manual input, and noninteractive operation under the existing rules. Use a `gh` sentinel to detect an identity lookup rather than depending on `gh` being unavailable. |
| Exact transport | Run the real DevSpace path with separate cases for `Casey Example` and `Casey\ Example`, each with `casey@example.test`. Compare Git's returned values with the literal fixture inputs. Both runtimes must return the same name and email as the selected host source, with global scope. |
| Preserve unrelated settings | Seed different unrelated global settings in the two homes and an unrelated hub-local setting. All remain unchanged. A fresh hub has neither identity key at local scope. An existing hub-local pair survives provision unchanged until manual migration. |
| Missing input | Missing name, missing email, or neither produces no invented value. Report the incomplete selection. An existing working hub-local identity remains intact, including after a repeated run. |

## Task 2: Verify inheritance and produce a read-only child report

**Source map:** `bin/clone-repo` and its bare-repo helpers define child creation. `scripts/lib/write-managed-repo-env.sh` describes managed-child layout. Use a read-only report entry point, `scripts/report-managed-git-identity.sh`, with the existing `HUB_WORKSPACE_ROOT` convention. Keep the report separate from `scripts/provision-workspace.sh` and `bin/repair-workspace`.

- [ ] Extend `tests/pod-inside-nono/test_public_repo_clone_behavior_core.sh` to verify that a newly managed child has neither local identity key and inherits the intended global defaults. Verify that an intentional child-local override still wins. Confirm child creation does not copy even a pre-existing hub-local value; change the creation path only if a test shows it copies one.
- [ ] Add `tests/pod-inside-nono/test_report_managed_git_identity.sh` to `tests/run.sh`. Use real Git fixtures to verify the report lists each affected child's local key and value, including single-field overrides and multiple values. A child inheriting globals does not appear as an override. Distinguish a clean result from one with invalid or ambiguous candidates. Compare relevant Git config before and after the report, including an unrelated repository.
- [ ] Limit discovery to managed children under the workspace's `repos/` directory. Verify each candidate's bare repository and attachment before reading its local identity. Reject escaped, aliased, invalid, or conflicting targets rather than guessing from a directory name. Do not follow symlinks out of the managed layout or execute metadata as shell code. Report skipped targets with the reason. Read local `user.name` and `user.email` only, not credentials or unrelated settings.
- [ ] Use `tests/host/test_workspace_provision.sh` and `tests/host/test_workspace_repair.sh` to cover preservation of a fixture's existing child-local identity across provision and repair. Include a repeated provision case after fixture hub migration: the hub still resolves the verified global pair, no hub-local identity key reappears, and the child-local pair is unchanged. Use the authorized DevSpace and pod contexts for the corresponding deployed checks. Apply the same red, green, and refactor checks to new behavior; retain existing behavior checks that already pass.

## User Check-in — Apply and verify before manual hub removal

- [ ] Show the investigation result and test evidence. Wait for the user to apply the verified provision change. Confirm both intended values at global scope in the human workspace shell and in the agent's actual nono session, using `git config --global --show-origin --get` for each key. Confirm the selected host pair is complete and correct. In the verified hub checkout, use `git config --local --show-origin --get-all` to identify any masking hub-local entries and their origin. Stop if a global value is missing or mismatched, or if a hub-local entry cannot be attributed to a verified config file.
- [ ] The user removes only the identified hub-local `user.name` and `user.email` in their own authorized shell. Provision, repair, and agents do not perform this live removal. If either key is already absent, leave it absent. Preserve unrelated settings.
- [ ] Verify that neither local identity key remains and that the hub's effective name and email resolve from the intended globals in both environments. After the user repeats provisioning, verify the same result again and confirm unrelated configuration and child-local overrides remain intact.

## User Check-in — Review child overrides before any child removal

- [ ] Run the read-only report in an authorized context and present each reported child, local key, and value to the user. Mark invalid or ambiguous candidates as unresolved. The user already removed Omnipy's override; report what the live read finds, without recreating an override or treating a no-override result as a problem.
- [ ] Wait for the user's review. The user alone decides whether to remove any reported child-local entries and performs any removal manually. No removal is necessary to pass the report or inheritance checks. If the user removes an override, verify the effective identity in that child afterward.

## Review and handoff

- [ ] Match evidence to [all six acceptance criteria](../specs/2026-11-26-managed-git-identity-design.md#behavioral-acceptance). Identify which checks the agent ran, which the user supplied, and which remain unverified. Do not claim live migration or root-cause resolution without evidence.
- [ ] Offer the user first review and manual testing before independent review. At feature completion, record the pragmatic-programmer diagnostic and clean-code review. Check whether the work changes an existing entry in the [manual additions log](../change-records/manual-additions-log.md), especially the Git trust and agent config permissions entry. Follow the [authoring guide](../AGENTS.md) if a pointer is needed.
