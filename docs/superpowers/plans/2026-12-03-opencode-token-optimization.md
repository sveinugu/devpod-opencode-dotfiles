# OpenCode Token Optimization Implementation Plan

> **For agentic workers:** Maestro delegates this plan after user approval. Follow the test-first and refactor checkpoints in `delivery-workflow` for executable changes. Keep evaluation and deployment separate. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reduce unnecessary context in long OpenCode sessions without losing information needed to finish work or weakening security.

**Architecture:** Measure the unchanged secure launch first. Compare one native setting or third-party candidate at a time in isolated opt-in sessions. Use the results to propose the smallest useful change, which can be native-only or no change.

**Tech Stack:** OpenCode 1.19.6, JSONC, the existing nono launcher, and the repository's guarded test suites. Third-party binaries, plugins, and provisioning are conditional on the evaluation.

**Spec:** [OpenCode token optimization design](../specs/2026-12-02-opencode-token-optimization-design.md), revision `1065acf`, approved by the user (`approve`, relayed in the planning packet).

## Global Constraints

- `.config/opencode/` is the source for installed global workspace configuration. Record effective project overrides. Leave the existing models, plugins, permissions, isolation, execution identities, and workflow unchanged unless a separately approved change permits otherwise.
- Confirm the deployed OpenCode version against the image pin, `1.19.6`. Verify setting semantics and plugin hooks against that version's source or schema and runtime. Do not assume current V2 compaction settings or a handover's DCP configuration apply.
- Use pinned, reproducible dependencies with a documented update path. Reject broad installers that silently modify shared configuration. Assess network access, telemetry, and automatic updates before enabling them.
- Keep candidate code and data in an isolated evaluation checkout and disposable fixtures. Use synthetic data; do not retain provider credentials, raw requests, or unnecessary transcripts or output copies. Do not widen permission rules or substitute a candidate's sandbox for nono.
- Agents must not perform work designated `pod-outside-nono` or run as `vscode`. Ask the human to run required checks in the designated context and return redacted results. Do not bypass guards, switch identities, or reproduce those operations indirectly.
- Do not send credentials or requests to a different upstream. Keep proxies off until routing and credential handling have been verified for **every** enabled provider. If a proxy needs a change to the existing boundary, stop for a scope decision rather than weakening the boundary.

## Files and evidence

| Path | Responsibility |
| --- | --- |
| `docs/superpowers/explorations/2026-12-03-opencode-token-optimization-evaluation.md` | Evaluation protocol, version and risk matrix, baseline and candidate results, gaps, and recommendation. Keep only redacted evidence and aggregate measurements. |
| `.config/opencode/opencode.jsonc`, `.config/opencode/package.json` | Inspect the existing configuration and OpenCode plugin SDK pin. Change shared runtime configuration or dependency metadata only if needed for the approved selection; preserve unrelated entries. |
| `Dockerfile`, `scripts/lib/launch-opencode-nono.sh`, `scripts/lib/opencode-config-content.py` | Inspect the image pin, secure launch and overlay precedence. Keep any necessary evaluation build changes in the isolated checkout. A deployed integration or provisioning change belongs in the reviewed follow-on slice. |
| `tests/static/`, `tests/pod-inside-nono/`, `tests/run.sh` | Put persistent repository-only checks in `static`; put real pinned-runtime checks in the appropriate guarded suite. Register new persistent cases in the runner. Do not test the wording of the plan or the evaluation record. |
| `docs/superpowers/runbooks/opencode-token-optimization.md` | Only if a setting or tool is adopted: record activation, full-output recovery, data retention and purge, updates, disable, rollback, and deployed verification. |

The evaluation must identify the exact settings, candidate versions, activation mechanism, workload fixtures, and affected files before proposing a durable runtime change. Do not add an installer, shared switch, or comparison framework just to run the evaluation.

## User Check-in — Before implementation

Review and approve this plan before evaluation work starts. Review the observable cases below. If the evaluation identifies a new launch interface or provisioning change, offer its interface-defining tests for review before writing that code. Pause for material plan divergence or work outside the approved spec.

## Task 1: Define the fixtures and capture the baseline

- [ ] Confirm the deployed version and active configuration using the existing launch path. If the deployed version differs from the pin, record the mismatch and resolve the evaluation target before comparing variants. Inspect the confirmed runtime's settings for compaction, output limits, and configuration precedence. Read-only probes in an already sandboxed test context can validate the parser, but they are not evidence that the secure wrapper starts a live session with the intended configuration. Record image, binary, nono, repository revision, effective settings, installed plugins or overrides, provider, model, and context.
- [ ] Run the cases below on the existing configuration without adding a tool or changing ordinary sessions. Use fresh sessions with a fixed benign workload and matched provider, model, inputs, agent roles, and cache conditions where practical. Keep the fixture version and expected results in the evaluation record. Keep the workload small enough to reproduce; make the long case cross a real compaction boundary and record evidence that it did.
- [ ] Record success against the expected results, exit status, retained diagnostic details, recovery, retries, and continuity. Record input and cache-read tokens separately and metered cost only where available. Include work in delegated sessions and compaction calls when counters permit, without double counting; document missing counters and differences in cache conditions. Separate agent-run results, human-supplied results, estimates, and vendor claims. Do not treat cache-read tokens as billed spend for flat-rate providers.

| Case | Observable result |
| --- | --- |
| Output-heavy work | Use a reproducible verbose command and bounded reads of a synthetic fixture. Place known results at different offsets or pages. The agent completes the same task from the output or documented retrieval path. The operator can recover the complete original output or content. |
| Failed command | Emit routine output and one actionable diagnostic on stderr, then exit with a known nonzero status (for example, `23`). The session reports failure, preserves the real status and enough detail to diagnose it, and can recover the original output. |
| Delegation and post-compaction continuation | Give a fixture task a user constraint, an explicit decision, an active plan item, required skill guidance, a delegated work item, and an unresolved error. Trigger compaction, then continue the original task. Check that the session preserves these facts and the correct delegation context, does not repeat completed work, and does not treat an approval as implied. |

**Deliverable:** A baseline run sheet with fixture inputs, expected and observed results, and evidence sources. If the baseline or the compaction boundary cannot be established, record the gap and do not claim comparable savings or continuity for that case.

## Task 2: Screen candidates and run opt-in comparisons

- [ ] Screen native compaction and native output limits, RTK, `opencode-snip` with its `snip` binary, Tokenade, Context Mode, DCP, and Headroom. Record other credible alternatives found during evaluation. Distinguish shell-output filtering, read or indexed retrieval, conversation pruning, and provider proxying. Do not add overlapping published savings together. For each candidate, document a version or revision, compatibility evidence, dependency and license terms, configuration and update method, network and telemetry behavior, what data it retains and who can read it, retention and purge, failure behavior, and rollback. Explain why any candidate is not run.
- [ ] Verify an opt-in probe before a live comparison. Confirm that the resolved configuration changes only the intended session and that normal sessions still use the baseline. For command rewriting or added execution tools, test the same permission and isolation outcomes through each new path with harmless fixtures, including one baseline ask or denial. A candidate must not turn an ask or denial into execution. Verify that an index or cache does not retain output beyond its documented lifecycle. Reject a candidate that cannot satisfy these checks without relaxing the baseline.
- [ ] For proxy candidates, first inspect pinned source and effective routing configuration. Then verify routing and credential boundaries without real credentials or provider requests, using synthetic inputs in an authorized fixture. For each enabled provider, confirm the expected upstream, the point where credentials are attached, which process can see them, and the failure behavior for missing credentials or an invalid route. Confirm that the proxy does not log, store, or forward credentials or requests elsewhere. Leave it disabled if any route cannot be verified or only works by changing the existing credential boundary.
- [ ] Run screened variants one at a time through the Task 1 cases with unchanged baseline conditions, except for the option under test. Compare native compaction and output limits independently before considering a combination. Do not stack output compressors in the initial comparison. Do not impose a summary length at the expense of continuity. Repeat matched comparisons where practical and report variability, retries, and missing or noncomparable data. For each candidate considered for adoption, disable it and verify that a fresh session restores the baseline path. Verify recovery and purge using that candidate's actual mechanisms.

**Deliverable:** A per-candidate record with a compatibility, security, continuity, and reversibility disposition and measured results where available. Incompatibility, missing evidence, or lack of useful savings can all justify no adoption.

## User Check-in — Evaluation results and proposed selection

Present the comparison, trade-offs, limitations, unevaluated candidates, and exact proposed configuration or no-change decision. Explain the opt-in mechanism, needed provisioning, expected affected files, and the tests that define any new behavior. Do not promise a token reduction or convergence to the historical median. Wait for the user before proceeding with a proposed change to normal sessions. Approval of the selection does not by itself approve automatic third-party activation.

## Task 3: Verify and deliver the approved selection, if any

- [ ] For an approved runtime change, write the smallest behavioral contract first. Verify red for the new behavior, make the minimal change, verify green, record a standalone refactor checkpoint, and verify green again. Check that the pinned parser accepts the configuration and resolves the intended variant without changing models, permissions, or unrelated plugins. Check both paths: a normal launch with no opt-in stays on baseline until a default change is separately authorized; a selected launch activates the intended behavior while preserving baseline security, failure diagnostics, full-output recovery, and continuity. Test a disable followed by a fresh launch. For an adopted third-party tool, check reproducible installation of the selected version only if provisioning is needed.
- [ ] Run `bash tests/run.sh static` and `git diff --check`. Validate machine-consumed configuration or dependency metadata with its parser; do not treat a static check as startup or policy evidence. In an actual `pod-inside-nono` context, run the new guarded runtime contract and the relevant existing contracts through `bash tests/run.sh pod-inside-nono` or directly in that context. In particular, use `test_opencode_config_precedence_regression.sh` for overlay behavior, `test_opencode_permission_policy_contract.sh` for permission resolution, and `test_opencode_secure_wrapper_contract.sh` and `test_nono_identity_integration_contract.sh` if the launch path changes. A `--pure` parser fixture does not exercise plugin hooks or real provider routing.
- [ ] Ask the human to verify fresh sessions in the intended deployed context with the candidate still opt-in. Give the steps and expected results for normal startup, existing identity and isolation, permission checks, the failed command, continuation through compaction, output recovery, and disable or rollback. If the launch, image, or routing changes, include the relevant guarded checks from `bash tests/run.sh pod-outside-nono` in the operator request: the nono blocking matrix for isolation and the applicable provider checks for each enabled route. Record human-run checks separately, including the runtime and context for each result.
- [ ] Document restart after configuration changes, the precise reversal of the supported configuration or image, recovery of original output, and the candidate's retention and purge procedure. Verify the rollback with a fresh normal session. If no change is adopted, leave the live configuration and image untouched and hand back the evaluation record with the reason.

### User Check-in — Automatic third-party activation, only if proposed

Obtain explicit, separate approval before enabling any third-party tool automatically for all new workspace sessions. If compatibility, security, or continuity checks fail or cannot run, report the gap and keep the tool opt-in or disabled. After an approved default change, verify a fresh normal launch and confirm that disabling the tool restores the baseline path.

**Deliverable:** A reviewed selection with verified activation and rollback, or a documented no-change decision. Approval of this evaluation plan does not approve automatic third-party activation.

At implementation handback, report available and missing evidence. Include the pragmatic-programmer diagnostic and clean-code review for executable changes.
