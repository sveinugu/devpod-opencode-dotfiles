# Dispatch Workflow Authority Implementation Plan

> **For agentic workers:** The policy-implementer uses `executing-plans` after the user approves the plan and Maestro delegates it. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Clarify how Maestro delegates workflow steps and routes specialist work without weakening approval or session safeguards.

**Architecture:** Keep packet and preview rules in `opencode-dispatch`, review handoffs in `delivery-workflow`, and shared skill triggers in `AGENTS.md`. Align other surfaces only where they conflict. Track tool-level commit authority separately from repository policy.

**Tech Stack:** Markdown policy and templates, Git, and existing read-only harness checks.

**Spec:** [Workflow authority and recipient-specific delegation](../specs/2026-11-26-dispatch-workflow-authority-design.md), revision `3a8a500`.

## Global Constraints

- Keep the policy diff small and prioritize low token use. Put each rule in its owning surface; use short references instead of restating it. Do not add boilerplate or edit unrelated prose. In the review summary, report the before/after word counts of edited operational files as a token-use proxy and explain any material growth.
- Keep exact quotes and full review reports where the spec requires them. Save tokens by avoiding redundant text, not by dropping safeguards, qualifications, or evidence.
- Do not delete or consolidate existing policy text without explicit user approval, even if its meaning would remain elsewhere. Leave candidate removals out of the implementation diff until approved.
- Make no runtime, permission, or validator changes. Preserve historical designs, ownership, lane checks, and existing approval gates except for the approved narrow preview exception.

## User Check-in — Before implementation

Approve the plan before Maestro dispatches policy implementation. Confirm the spec's limited preview exception if not already approved. The proposed tool-level commit change is not part of this implementation; see Task 3. Approval of this plan alone does not approve any candidate removal below.

## Task 1: Packet authority, preview, and review handoffs

**Modify:** `.config/opencode/skills/opencode-dispatch/SKILL.md`, `.config/opencode/skills/delivery-workflow/references/review-completion.md`.

**Check for conflicts only:** `.config/opencode/skills/opencode-sessions/SKILL.md`, `.config/opencode/agents/maestro.md`, `docs/superpowers/templates/subagent-handoff-templates.md`. Update only the wording or reference needed to prevent a conflict. In particular, qualify the template's broad preview instruction so it defers to the canonical conditions.

- [ ] Add only the `Workflow authority:` Annex field. Limit it to provenance for the workflow-derived portion of a step, with `Pointers:` to the basis. Preserve the closed packet, non-authoritative Annex, verbatim request, and binding-artifact semantics. Require the recipient to verify the basis and stop if it cannot.
- [ ] Apply the spec's recipient-specific quote selection. Prefer the full message with a valid whole-line `Highlight` where possible; preserve shared conditions, corrections, chronology, and recipient labels in any excerpt. Ask if boundaries or meaning are unclear.
- [ ] Bind preview approval to the displayed recipient, work item, and exact payload. Preserve exact-token matching, pre-launch validation, and refusal on mismatch. Allow a workflow continuation without new preview approval only under all spec conditions, with an advance notice to the user. Point to the approved follow-on policy from the operational procedure without rewriting historical records.
- [ ] Require the complete sourced review report and reviewed artifact or revision. Use Annex `Evidence` for a new dispatch or the existing author's resume payload. Do not rewrite a user-supplied token or its payload. If the report cannot be supplied, disclose the omission and provide a reliable complete reference or ask how to proceed. Keep access restrictions. Continue proactively only within established authority. Preserve user-first review, committed-work review, author ownership, review limits, and resume failure handling.
- [ ] Walk through the spec's delegation and review scenarios. Include a partially explicit request; an invalid workflow citation; multi-recipient shared conditions; `ok.` and changed recipients, work items, or payloads; an eligible continuation and one with an open approval gate; and full, unavailable, and resumed review feedback. Verify that a failed resume is not silently replaced.

## Task 2: Shared clear-language triggers

**Modify:** `.config/opencode/AGENTS.md`. Check `.config/opencode/skills/asd-ste100/SKILL.md` and `.config/opencode/skills/delivery-workflow/SKILL.md`; keep them unchanged unless their guidance conflicts with the shared trigger.

- [ ] Extend `asd-ste100` to every policy change and substantive user-facing explanation. Retain the exemptions for brief routing notices and exact-token prompts unless another trigger applies.
- [ ] Check how the trigger applies to a small policy revision, a substantive recommendation, a brief routing notice, and an exact-token prompt. Confirm the examples preserve protocol formats, technical distinctions, obligations, and uncertainty. Do not add a prose lint gate.

## Task 3: Identify the owner of the tool-level commit rule

- [ ] Identify who controls the instruction that requires an explicit commit request and how that owner can change it. If either is unknown, report what remains unresolved. Check that the current rule still governs and that repository edits neither claim nor imply new commit authority.
- [ ] If the owner and change mechanism are confirmed, bring a separate proposal to the user. It must preserve commit scope, verification, required checkpoints, and user prohibitions, without extending authority to amend, push, merge, or open a PR. Do not change the controlling instruction under this plan.

## User Check-in — Optional policy removals

Consider replacing this repeated guidance in the handoff template with “Follow the preview conditions and wrapper in `opencode-dispatch`.”

> For non-trivial packets, use a separate preview wrapper. Show the exact outgoing dispatch content and explicitly ask for `ok / edit / cancel`.

The reference would lower token use and reduce drift, but the template would be less self-contained. Without explicit approval, retain the guidance and only qualify it as described in Task 1. For any other proposed removal, show the exact text, explain how the removal improves clarity, and identify where the obligation remains or what would change. Ask before applying it.

## Task 4: Verify and return for user review

- [ ] Compare the diff against every spec acceptance scenario and note the retained, changed, and removed obligations. Check references and field names. Confirm that every changed file is necessary, every removal has explicit approval, and repeated guidance is not added.
- [ ] Run `git diff --check` and `bash tests/static/test_harness_structure.sh` from the worktree. Report these as structural checks, not evidence of agent behavior. Do not add tests that freeze policy prose, headings, or formatting.
- [ ] Offer the user first review. Report the verification results, size comparison, and any deferred tool-level decision. Commit the policy change only under the currently applicable explicit-request rule.
