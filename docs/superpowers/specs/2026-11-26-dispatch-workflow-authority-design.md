# Workflow authority and recipient-specific delegation

Date: 2026-11-26
Status: Proposed; design direction approved, written specification pending review

## Problem and scope

The delegation contract preserves the user's words. A required workflow step might not appear in those words, however. A packet can then fail to explain why a specialist has authority to act.

A user message can address more than one specialist. A packet that quotes the whole message can expose a specialist to instructions meant for another. A summary of a review can omit material findings. A clear workflow can also stall while Maestro waits for the user to restate its next step.

This policy-only design addresses those cases. It does not implement a packet validator, change specialist ownership, or authorize implementation work. It clarifies selection and highlighting for multi-recipient messages. It also adds a narrow provenance statement and a limited preview exception for workflow continuations. It preserves the safeguards below.

## Workflow-derived authority

Maestro may delegate a step that the user did not directly request if an applicable workflow or approved artifact authorizes or requires it. The step must remain within the user's authorized scope. The recipient must have the appropriate role and lane. The packet must quote the relevant user request. It must not present a workflow instruction as the user's words.

Add a narrowly constrained `Workflow authority:` field to the non-authoritative Annex. The field must state that the user did not directly request the step. It must identify the applicable workflow or approved artifact and the step it authorizes. Use `Pointers:` for the exact paths or references needed to inspect that basis.

The field records the basis for an assignment. It does not grant authority or add requirements. It must not contain free-form tasks, deliverables, implementation steering or an expanded interpretation of the user's request. The recipient must verify the cited basis in context before acting. If the basis is missing, invalid, inapplicable or ambiguous, stop and seek clarification.

This change extends the closed Annex field list. It does not permit arbitrary packet or Annex fields. Retain the packet's verbatim field and its other existing fields. The Annex remains non-authoritative. Authority comes from the user, applicable policy and approved artifacts, within their respective limits. A pointer is not automatically a binding artifact. The existing `Artifact path:` semantics remain unchanged.

The new field is not required when the user directly requests the step. A request can be partially explicit. In that case, identify only the workflow-derived part; do not misleadingly describe the whole step as unstated. If the field cannot accurately state the authority or scope, stop and ask.

## Multi-recipient messages

When a user explicitly addresses separate instructions to different specialists in one message, prefer the full verbatim message and use the existing Annex `Highlight` to identify the recipient's relevant text. A highlight is required in this case when it can identify that text under the existing whole-line matching rules. The highlight does not make another specialist's instructions into the recipient's work.

Use a recipient-specific excerpt when including the full message would confuse the recipient or expose unrelated instructions unnecessarily. Include shared or surrounding user text needed to preserve meaning, conditions, corrections and chronology. Do not silently omit a condition or correction that changes the recipient's scope. Preserve exact wording and message boundaries. Do not splice fragments in a way that suggests a continuous quote where material was omitted. Follow the existing format for multiple user messages.

Do not treat instructions addressed only to another specialist as tasks for the recipient. If those instructions are necessary context, quote them verbatim with their original recipient labels. Make their contextual role clear without rewriting the user's words. If labels, shared instructions, boundaries or intended recipients are unclear, ask the user before dispatch.

A full message remains the default when it is not explicitly multi-recipient. It also remains the default when an excerpt would be misleading. Partial messages and Annexes continue to trigger preview, except for the limited workflow continuation below. The other existing preview triggers remain in effect outside that exception.

## Recipient in a delegation preview

Include the intended specialist's role and work item in the preview notice. This notice is outside the outgoing packet and Annex. It must not introduce instructions or invent session metadata. The preview must still show the exact outgoing payload and the `ok / edit / cancel` prompt.

The user's `ok` authorizes dispatch of that exact payload to the displayed recipient for the displayed work item. If Maestro changes the recipient, work item or payload, Maestro must validate and preview the new selection and obtain a fresh `ok` before launch. A changed recipient must not receive a payload approved for another recipient without that new preview. Keep the existing exact-token and launch-generated metadata rules.

This proposal changes the preview notice, not the closed packet schema. It does not change session ownership or authorize a new session where an existing owner must be resumed.

## Limited workflow continuation without preview approval

Maestro may continue to a new workflow-derived delegation without a preview `ok` only when all of these conditions hold:

- The user has authorized the work, and an applicable workflow calls for the next step.
- The workflow or earlier approval establishes the recipient's role, work item and relevant artifact.
- The step stays within the authorized scope and does not cross a user approval checkpoint.
- The delegation adds no new interpretation, requirement or unresolved choice.

Before dispatch, tell the user the intended recipient and action. Do not wait for another `ok` solely because the packet contains a workflow-authority Annex, a highlight or a partial message. Validate the packet and its authority basis before launch. This exception does not approve an artifact or later phase, and it does not change session ownership or bypass a failed-resume rule.

If any condition is not met, use the normal preview and approval rules. This includes a new choice of recipient, artifact or scope, or a packet that adds material interpretation. An explicit user instruction or another applicable higher-priority requirement for approval still applies. A prior preview `ok` authorizes only its exact displayed recipient, work item and payload; it does not itself approve a different continuation packet.

## Review feedback and proactive continuation

When routing review feedback to its author, supply the complete review report verbatim. Include its source and the artifact or revision reviewed. A summary can accompany the report, but must not replace it. Preserve findings, severity, uncertainty, verdict and limitations. If the full report cannot be supplied, disclose the omission. Provide a reliable complete reference or ask how to proceed. Do not imply that a summary is the full report. Apply the existing packet and session routing rules. This requirement does not create a new free-form packet field.

For a new dispatch, the existing Annex `Evidence (verbatim, source: <label>):` field can carry the full report in a fenced block. For an existing-author session, route the report in the resume payload. Preserve a user-supplied session token and its payload verbatim; do not insert or rewrite text in that payload.

When the next workflow step and its authority are clear, Maestro should proceed without asking the user to restate it. For example, route a revised artifact for rereview when the applicable workflow calls for that step. Do not skip the user's first-review opportunity, a required preview, an approval checkpoint, a scope decision, or role and lane checks. When the workflow or authorization is unclear, ask. A preview `ok` authorizes only dispatch of the exact previewed payload to the displayed recipient for the displayed work item. It does not approve the artifact or a later phase.

## Workflow commit authority

The desired end state changes the tool-level explicit-commit rule itself. When an approved workflow clearly requires a commit for an authorized artifact, the responsible author may commit without a separate explicit request for each commit. This requires an authorized change to the higher-priority tool or harness instructions that currently require an explicit request. Repository policy alone cannot achieve this end state. This design does not change runtime or tool instructions.

Under the proposed changed rule, the author must respect role ownership and required checkpoints. The author must inspect the status, diff and recent commit style, stage only intended files, and perform applicable verification. If the work or commit scope is unclear, ask before committing. A direct user instruction not to commit overrides workflow permission. Workflow commit authority does not authorize amending, pushing, merging or creating a pull request.

Until the higher-priority instruction is changed by the authority that controls it, the current explicit-request requirement remains binding.

## Clear language for policy and explanations

Require authors to use `asd-ste100` for all authored policy documents and policy changes, including small revisions. Apply its guidance to the new or changed prose. Check that the wording preserves the intended obligations, exceptions, scope and uncertainty.

Require the skill for substantive explanations to the user. This includes recommendations, decisions, limitations and review feedback. Brief routing notices and exact-token prompts remain exempt from this additional trigger. Other applicable triggers still apply.

Preserve verbatim user text, required formats, technical identifiers and distinctions. The skill supports clear wording; it does not change policy authority or approval requirements. Do not add a prose lint gate or claim formal STE compliance. Loading the skill alone does not establish that the author applied its guidance; review the resulting prose for meaning and clarity.

## Comparison with existing rules

| Existing rule | Effect of this design |
| --- | --- |
| `opencode-dispatch` quotes the whole user message by default; partial and multiple messages require preview. | Prefer the full message with a highlight for explicitly multi-recipient messages. Permit a context-preserving excerpt when the full message would confuse the recipient or expose unrelated instructions unnecessarily. Apply the limited continuation exception only when its conditions hold. |
| The existing Annex permits an optional `Highlight` that copies whole verbatim lines and adds only permitted emphasis. The original packet design recommends it for multi-topic messages. | Require a highlight for a full, explicitly multi-recipient message when the existing matching rules can identify the recipient's text. Preserve the matching and stop rules; a highlight is not an authority boundary. |
| The packet has a closed field list; the Annex has a fixed list and cannot add requirements. | Add only the constrained Annex `Workflow authority:` field. Keep the packet closed and Annex non-authoritative. |
| Annexes and newly selected artifacts require preview; `ok / edit / cancel` and preview-to-dispatch identity control the exact payload. | Add the limited continuation exception above. Otherwise preserve preview triggers, exact-token semantics, re-preview on change and refusal on mismatch. A workflow-authority statement alone does not satisfy the exception. |
| The preview wrapper permits a brief notice, the exact payload and an `ok / edit / cancel` prompt. | Require the notice to identify the intended role and work item. Bind approval to that recipient and work item as well as the payload; re-preview if any changes. |
| Recipients stop on missing quotes, mismatched highlights, or conflict with user intent or policy; listed artifacts are binding. | Preserve these checks and add verification of the cited workflow basis. Do not make ordinary pointers binding artifacts. |
| `opencode-sessions` routes a leading session token and payload verbatim, preserves owner continuity, and requires direction after failed delivery. | Do not replace or weaken token routing, existing-owner resumption, failure handling or session metadata. Recipient-specific packet selection applies to new dispatches; do not alter a token-routed payload. If a token targets the wrong recipient, clarify rather than silently redirect or edit it. |
| `delivery-workflow` offers user review first, routes committed work to review, returns feedback to the author, and repeats review within its stated limit. | Preserve order, committed-work requirement, review ownership, iteration limit and approval boundaries. Specify full-report forwarding and proactive continuation where the workflow permits it. |
| The current higher-priority tool instruction requires an explicit request before a commit. | The desired change is to the controlling tool or harness instruction itself, allowing workflow-required commits within authorized scope without per-commit requests. Until that instruction changes, its existing rule remains binding. |
| Shared triggers require `asd-ste100` for authoring or substantially revising policy, and for review outputs. Routine conversation does not require it solely for style. | Extend the trigger to every policy change and substantive user-facing explanation. Keep the stated exemptions for brief routing notices and exact-token prompts unless another trigger applies. |

## Policy surfaces and verification

The follow-on policy work must update `.config/opencode/skills/opencode-dispatch/SKILL.md` for the packet and Annex rules and the preview continuation exception. It must also update `.config/opencode/skills/delivery-workflow/references/review-completion.md` for full feedback and workflow continuation.

Update the shared `asd-ste100` triggers in `.config/opencode/AGENTS.md` for policy changes and substantive explanations. Review the skill and delivery-workflow guidance for conflicting exclusions, and update their cross-references or wording where needed.

Review `.config/opencode/skills/opencode-sessions/SKILL.md`, Maestro's role prompt and relevant handoff templates for consistency. Update cross-references or conflicting instructions where needed. Before proposing a revision to the controlling tool or harness commit instruction, identify its owner and change mechanism. Do not assume repository policy can change it. Preserve historical design records as provenance. Make the later approved policy change discoverable from the operational procedure.

Acceptance requires semantic review of these scenarios:

- A workflow requires review but the user did not say review: the packet quotes the actual request, cites and verifies the workflow, and does not invent user wording.
- A workflow citation is irrelevant, scope exceeds authorization, or the basis is unclear: the recipient stops rather than treating the statement as authority.
- A message addresses a planner and brainstormer separately, with a shared condition: prefer the full message and a valid highlight for each recipient. Neither recipient treats the other's assignment as their own. If an excerpt is needed, preserve the shared condition and any necessary original recipient label.
- An excerpt would omit a material correction, or recipient boundaries are ambiguous: preserve the needed text or ask; never send a misleading quote.
- A review has several findings and a verdict: the author receives the complete report, not just a summary, or is told why it is unavailable and given a reliable reference or asked how to proceed.
- An existing session owns the work: route follow-up according to session continuity and preserve a leading token and its payload verbatim. A failed resume is not silently replaced.
- A required preview receives `ok.` or a changed payload: do not launch; preserve exact-token and identity rules. A clear next step proceeds only after applicable gates are met.
- A preview identifies a specialist and work item. If either changes after `ok`, do not launch under that approval; show the updated selection and payload and obtain a fresh `ok`.
- A workflow continuation meets every exception condition: notify the user of the recipient and action, validate the packet, and proceed without a new `ok`. If a recipient, artifact or scope requires a new choice, or an approval checkpoint applies, do not use the exception.
- Under the proposed changed tool rule, an approved workflow calls for a commit within authorized scope: the author may commit without a separate per-commit request unless the user prohibits it. Under the current tool rule, an explicit request remains required until the rule is actually changed.
- A small policy revision and a substantive explanation each trigger `asd-ste100`. A brief routing notice or exact-token prompt does not trigger it solely under the new explanation rule. Another applicable trigger still applies.
- Skill-guided wording preserves quoted requests, required formats, technical distinctions, uncertainty and policy obligations. No prose lint gate is introduced.

Check links, field names, cross-references and retained obligations in the changed policy surfaces. Policy prose needs semantic review and relevant structural validation, not tests that freeze wording or formatting. Any evaluation of actual agent behavior must be identified as such; structural checks do not prove compliance.

## Risks and open decisions

The new Annex field could become disguised task steering. Limit its contents to the stated provenance and require recipient verification. Recipient-specific excerpts can lose context; include shared conditions and corrections, and apply the preview rules and their limited continuation exception. Full reports can be large or contain sensitive material; existing access and disclosure boundaries still apply, and the fallback must not pretend that a summary is complete.

The exact placement and wording of the constrained authority field are proposed here for written-spec review. They must not be treated as an approved implementation until the user approves this specification. The owner, change mechanism and feasibility of revising the tool-level commit instruction remain to be established. The full-report fallback must not override a higher-priority confidentiality or access restriction.

## User Check-in

Review this written design before planning or implementing policy changes. Confirm the authority field, recipient-specific quoting, recipient preview, full-report fallback, clear-language triggers and preserved session and preview safeguards, or request revisions. In particular, confirm or reject the limited continuation exception to preview approval and the proposed change to the tool-level commit rule.
