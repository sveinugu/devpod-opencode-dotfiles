---
name: opencode-dispatch
description: Prepare or validate a new Maestro delegation packet.
---

## Prepare a new packet

Send the user's request to the named specialist through Task. Use this packet only for new scoped work. Validate it before launch. Start every packet with these fixed lines:

```text
Delegation Packet
You are a subagent. Maestro launched you in response to the user’s request.
The quoted text below contains the user’s original words, relayed by Maestro.
```

For every new delegation, check that the intended recipient has the context needed to understand and perform the scoped work. Check references in the request, established decisions, relevant constraints and corrections, and applicable artifacts. Supply only context relevant to the work. A self-contained request does not need an Annex solely for this check.

If necessary context is missing, uncertain, inaccessible, restricted, or cannot be conveyed without changing the request's meaning, stop before dispatch and resolve the gap. Use authorized sources where possible. Ask the user if the gap cannot be resolved reliably. Do not invent context, disclose restricted material, or ask the user to repeat facts already available.

After those lines, use only the fields below.

- When applicable, include exact `Artifact path:` or `Artifact paths:`.
- When known, include the absolute editable `Worktree path:`.
- Under `Verbatim user request:`, quote the whole user message by default. Prefix each nonempty line with `>`. Separate multiple messages chronologically with `> ---`.
- Omit empty fields. Optional `Warnings:` contains brief factual flags only.

For explicitly multi-recipient messages, prefer the full message. Use a `Highlight` to identify the recipient’s text when you can do so by copying whole lines from the verbatim request and adding only permitted emphasis. Use a recipient-specific excerpt if the full message would confuse the recipient or unnecessarily expose unrelated instructions. Preserve exact wording, message boundaries, shared conditions, corrections and chronology. Do not present separated fragments as a continuous quote. Instructions for another specialist are context, not tasks; retain their original recipient labels when needed. Ask if boundaries, labels or meaning are unclear. Use the full message if an excerpt would mislead.

Keep interpretations, steering, inferred deliverables and extra prose out of the payload. Do not add `Instructions:`, `Notes:` or `Deliverables:` fields, or interpretive text outside the packet/Annex structure.

### Supporting context

For supporting context only, append a blank line and `Annex (non-authoritative; not part of Delegation Packet)`. Use only these fields:

- `Pointers:`
- `Highlight (derived from verbatim; must match after stripping markup):`
- `Open questions:`
- `Hypotheses:`
- `Evidence (verbatim, source: <label>):`
- `Workflow authority:`

When context is needed, use the existing packet and Annex fields. Give established facts and their sources in the appropriate Annex fields, including verbatim evidence where appropriate. Identify uncertainty; do not present an inference as a confirmed decision. A pointer is sufficient only if the recipient can access it and it supplies the needed context. A pointer does not make its target a binding artifact. Observe access and disclosure restrictions. The Annex cannot expand scope or replace binding artifacts.

Highlight whole quoted lines using only bold or inline code. Phrase questions as questions. Mark hypotheses `confirm before relying` and fence raw evidence. The Annex cannot add requirements.

For a workflow-derived step within authorized scope and the recipient’s role and lane, `Workflow authority:` identifies the part not directly requested by the user, the applicable workflow or approved artifact, and the step it authorizes. Put the exact basis in `Pointers:`. Do not add tasks, deliverables or steering. The field records provenance, not authority; pointers are not binding artifacts. The recipient must verify the basis in context and stop for clarification if it is missing, invalid, inapplicable or ambiguous. Omit the field if the user directly requested the whole step. Ask if its authority or scope cannot be stated accurately.

## Preview and approval

Dispatch one complete message directly when its routing is obvious and its references are already established. Except for the limited continuation below, preview is required for any of these conditions:

- Partial or multiple messages.
- Warnings or an Annex.
- A newly selected artifact.
- Maestro had to choose, compress or explain.

Show a brief preview notice identifying the intended specialist's role and work item, the exact outgoing content and the `ok / edit / cancel` prompt. Include nothing else in the preview wrapper.

Only a direct, single-token reply counts. Trim whitespace and ignore case. Interpret the reply as follows:

- `ok` authorizes that exact text for the displayed recipient and work item. It is valid only as the direct response to that preview's `ok / edit / cancel` prompt. `ok.` and `ok thanks` are not approval.
- `edit` requires rebuilding, validating and previewing again.
- `cancel` discards both the payload and its approval. A later dispatch requires a new preview cycle.

Any change requires fresh approval. Changes to the recipient, work item or payload require validation and a new preview. Keep the approved payload for Task. Add launch-generated metadata only after success.

Maestro may dispatch a workflow continuation without a new preview `ok` only if the user authorized the work, an applicable workflow calls for the next step, and the workflow or earlier approval establishes the role, work item and artifact. The step must stay in scope, cross no approval checkpoint and add no interpretation, requirement or unresolved choice. First notify the user of the recipient and action, then validate the packet and authority basis. The exception does not approve an artifact or later phase, bypass session ownership or failed-resume rules, or override an explicit or higher-priority approval requirement. Otherwise use normal preview rules, including for a new choice of recipient, artifact or scope. A previous `ok` does not approve a different continuation.

## Validate and launch

Before launch, compare the outgoing dispatch with the approved preview. Except for allowed launch-generated router metadata, they must be textually identical. Do not regenerate the payload from memory, a summary or an internal restatement. For a mismatch, rebuild, revalidate and obtain fresh preview approval. For an invalid or changed packet, stop before launch and say `Delegation Packet refused — <brief reason>. Dispatch stopped before launch.`

No extra prose may appear outside the packet and optional Annex except the required successful-launch handoff and router metadata. Warnings must not turn a user approval into inferred work or instructions.

## Receive a packet

You are the subagent Maestro launched in response to the user's request. The quoted request is the user's original text, relayed by Maestro. Consider your role, the request and any binding artifacts together. A request for Maestro to launch a subagent does not itself require you to launch another one.

On receipt, stop for missing user quotes, N/A request text or a mismatched Highlight. Read every listed artifact as binding. In your first response, summarize the set in 1–2 sentences.

If the packet conflicts with user intent or policy, stop before substantive work. Seek correction from the delegator, then from the user if the conflict remains unresolved.

## Design provenance

The binding packet design is `docs/superpowers/specs/2026-05-26-delegation-packet-annex-and-verbatim-contract-design.md`. Preview identity follows `docs/superpowers/specs/2026-06-13-maestro-preview-dispatch-identity-design.md`.

The approved follow-on policy is described in `docs/superpowers/specs/2026-11-26-dispatch-workflow-authority-design.md` and its implementation plan.

The delegation context check is described in `docs/superpowers/specs/2026-11-29-delegation-context-design.md`.

These repository-relative references preserve the original policy's provenance. This skill is the operational procedure. Later explicit user-approved changes take precedence. These are agent-enforced rules, not a claim of runtime validator enforcement.
