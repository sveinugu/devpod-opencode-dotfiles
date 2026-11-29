# Delegation Context Implementation Plan

> **For agentic workers:** The policy-implementer uses `executing-plans` after the user approves the plan and Maestro delegates it. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Require Maestro to check that the recipient has enough context for each new delegation without changing the user's words or expanding the assignment.

**Architecture:** Put the check in the `opencode-dispatch` packet preparation procedure. Use the existing packet and Annex for context, and keep preview, launch, and session routing under their existing rules.

**Tech Stack:** Markdown policy, Git, and the existing static harness check.

**Spec:** [Context for new delegations](../specs/2026-11-29-delegation-context-design.md), approved at `a68c4cc`.

## Global Constraints

- Preserve the user's words and the existing packet schema. The Annex remains non-authoritative and cannot introduce requirements, expand scope, or replace binding artifacts.
- Preserve recipient verification, role and lane boundaries, session continuity, and the existing preview, exact-token, and payload identity rules, including the limited workflow-continuation exception and its conditions.
- Observe access and disclosure restrictions. Include only context needed for the recipient's scoped work.
- Make a policy-only change. Do not add a validator, change runtime behavior, or add tests that freeze prose.

## User Check-in — Before implementation

Review and approve this plan before Maestro delegates policy implementation. No runtime change or deployment is part of this plan.

## Task 1: Add and verify the context check

**Modify:** [`.config/opencode/skills/opencode-dispatch/SKILL.md`](../../../.config/opencode/skills/opencode-dispatch/SKILL.md).

**Review for conflicts:** `.config/opencode/agents/maestro.md`, `.config/opencode/skills/opencode-sessions/SKILL.md`, `.config/opencode/skills/managed-worktrees/SKILL.md`, `.config/opencode/skills/delivery-workflow/references/review-completion.md`, and `docs/superpowers/templates/subagent-handoff-templates.md`. Update cross-references only where needed. Do not duplicate the procedure in those files.

**Review design provenance:** Check the revised policy against the skill's [packet and Annex contract](../specs/2026-05-26-delegation-packet-annex-and-verbatim-contract-design.md), [preview identity design](../specs/2026-06-13-maestro-preview-dispatch-identity-design.md), and [workflow authority design](../specs/2026-11-26-dispatch-workflow-authority-design.md). Assess whether the skill needs a reference to the new approved spec. Leave the earlier designs unchanged.

- [ ] In packet preparation, require Maestro to check every new delegation for the information the intended recipient needs to understand and perform the work. Check references in the request, established decisions, relevant constraints and corrections, and applicable artifacts. Do not require an Annex if the recipient already has enough context.
- [ ] When context is needed, use the existing packet and Annex fields. Give established facts with their sources in the appropriate Annex fields, including verbatim evidence where appropriate. Identify uncertainty without turning an inference into a decision. Use a pointer only if the recipient can access it and it supplies the needed context. A pointer does not make its target binding.
- [ ] If necessary context is missing, uncertain, inaccessible, restricted, or cannot be conveyed without changing the request's meaning, stop before dispatch. Resolve the gap from authorized sources when possible. Ask the user if it cannot be resolved reliably. Do not invent context, disclose restricted material, or ask the user to repeat facts already available.
- [ ] Walk through the cases below against the revised policy. Compare the diff with the current skill and confirm that the preamble, fields, verbatim rules, recipient checks, approval and launch conditions, and role, lane, and session rules retain their meaning. Record the intended obligation change and report any unintended removal or conflict.
- [ ] Check field names against the current packet and Annex schema. Check that links and cross-references in the edited material resolve and still point to the correct authority. Run `git diff --check HEAD` and `bash tests/static/test_harness_structure.sh` in the verified worktree. Report semantic and structural checks separately. Neither establishes that an agent follows the policy.
- [ ] Commit the verified policy change only under applicable commit authority. After the implementation commit and before handoff, assess whether the change alters behavior recorded in the [manual additions log](../change-records/manual-additions-log.md). Check the 2026-11-25 “Delegation recipient context” entry in particular. If the change affects an earlier logged addition, normally add only a pointer to the approved spec, as described in the [authoring guide](../AGENTS.md). Use actual commit references and do not duplicate the design or acceptance criteria. This step does not authorize a separate commit.
- [ ] Return the diff, revision, and verification results to Maestro for the user's first review. Report the log assessment so Maestro can verify it. Flag any unresolved scope or policy conflict before dependent work.

| Review case | Expected result |
| --- | --- |
| The user says “here”; earlier conversation identifies the target and constraints. | Keep “here” in the verbatim request. Supply the relevant established context and its source in the existing fields without expanding the work. |
| The request is self-contained. | Perform the check without adding an Annex solely to show that it happened. Other preview triggers still apply. |
| A necessary target or prior decision is uncertain or unavailable. | Resolve it from authorized sources or ask before dispatch. Do not present a guess as fact. |
| An artifact contains needed context. | A pointer is sufficient only if it is accessible and contains the needed information. It does not confer authority or replace a binding artifact. |
| Necessary context is sensitive or cannot be disclosed. | Preserve access and disclosure restrictions. If they prevent sharing enough context, resolve the gap through an authorized source or ask before dispatch without disclosing restricted material. |
| The packet includes an Annex, or its payload changes after preview. | An Annex triggers preview unless every existing continuation condition holds. For an altered payload, apply the existing revalidation, preview, and approval rules. Confirm that only a direct `ok` for that preview counts after trimming whitespace and ignoring case. The launched payload must match the approved text except for allowed router metadata. |
