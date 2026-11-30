# Clear Agent Communication Implementation Plan

> **For agentic workers:** The policy-implementer uses `executing-plans` after the user approves the plan and Maestro delegates it. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make agent messages easier to understand without losing useful detail or precise technical terms.

**Architecture:** Keep the shared rule for when to load `asd-ste100` in `.config/opencode/AGENTS.md`. Make `delivery-workflow` point to that rule, and align the `asd-ste100` description and guidance with it.

**Tech Stack:** Markdown, Git, and the existing static harness check.

**Spec:** [Clear agent communication](../specs/2026-11-29-clear-agent-communication-design.md), revision `b8a101e`.

## Global Constraints

- Use plain English. Keep useful detail and established technical terms that a technically savvy reader can understand.
- Preserve exact quotes, relayed requests, commands, code, identifiers, paths, protocol tokens, and required formats. Explain difficult output separately when useful. Do not rewrite raw test output or review evidence that must stay verbatim.
- Keep workflow authority, role ownership, approval rules, and verification requirements unchanged.
- Change policy prose only. Do not change runtime configuration, rewrite historical records, add a prose linter, or add tests that freeze prose.

## User Check-in — Before implementation

Review and approve this plan before Maestro delegates policy implementation.

## Task 1: Align and verify the communication policy

**Modify:**

- [`.config/opencode/AGENTS.md`](../../../.config/opencode/AGENTS.md): Shared rule for when agents must load and apply `asd-ste100`.
- [`.config/opencode/skills/delivery-workflow/SKILL.md`](../../../.config/opencode/skills/delivery-workflow/SKILL.md): Reference to the shared rule.
- [`.config/opencode/skills/asd-ste100/SKILL.md`](../../../.config/opencode/skills/asd-ste100/SKILL.md): Skill description and guidance for applying the rule to authored prose.

**Work and checks:**

- [x] Require agents to load and apply `asd-ste100` to all communication they author, whether they write to the user or another agent. Remove the exemptions for brief conversation, routing notices, and exact-token prompts. Keep the existing triggers for technical documentation, specifications, plans, agent instructions, all policy changes, review outputs, and responses to review.
- [x] Remove conflicting exemptions in `delivery-workflow` and `asd-ste100`. Make the skill description match its broader scope. Distinguish code itself from prose about code. Keep the skill's existing guidance on preserving meaning and required review details.
- [x] Review the diff against the cases below and the approved spec. Identify what the policy retains, changes, and removes. Check that the three files agree. In particular, check that the broader rule does not allow an agent to change exact content or add prose where a protocol forbids it.
- [x] Check the links and cross-references in the edited sections. From the verified worktree, run `git diff --check HEAD` and `bash tests/static/test_harness_structure.sh`. Report semantic review and structural checks separately. Neither shows that agents follow the revised policy in practice.
- [x] Commit the verified policy change under the applicable commit rules. After the implementation commit, assess the [manual additions log](../change-records/manual-additions-log.md) before handoff. This change affects the `88205a1` writing and review guidance entry. Follow the [authoring guide](../AGENTS.md): normally add only a pointer to the approved spec, without rewriting the entry or restating the design.
- [x] Return the policy diff, revision, check results, and log assessment to Maestro for the user's first review. Report any unresolved conflicts or limits. Do not start dependent work without the required approval.

| Review case | Expected policy |
| --- | --- |
| An agent writes a short progress update, routing notice, or handoff. | The skill applies to the agent's prose, including messages to another agent. Any required handoff format stays unchanged. |
| Maestro previews a task dispatch with a relayed request and an `ok / edit / cancel` prompt. | The skill applies to the prose Maestro writes. The relayed request, exact tokens, wrapper, and approved payload stay unchanged. The preview and approval rules still apply. |
| An agent writes a review or explains a test result. | The prose keeps the technical detail, confidence, and verification limits. A review also keeps its severity, locations, supporting evidence, and approval status. Raw output and review evidence that must stay verbatim remain unchanged. |
| An agent makes a small policy edit, substantially revises a plan, or writes only code. | The policy edit and plan revision still require the skill. Code itself is outside the prose rule. Any message about the code is in scope. |
