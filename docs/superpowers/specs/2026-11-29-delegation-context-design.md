# Context for new delegations

Date: 2026-11-29
Status: Design direction approved; written specification pending user review

## Problem and goal

Maestro has dispatched specialists with verbatim requests that depended on earlier conversation, without providing the context needed to understand them. The existing Annex permits supporting context but does not require a check for its absence. The goal is to prevent that omission without changing the user's words or expanding the assignment.

## Design

For every new delegation, Maestro must check whether the recipient has the context needed to understand and perform the scoped work. The check includes references in the request, established decisions, relevant constraints and corrections, and applicable artifacts. Supply only context relevant to the recipient's work. A self-contained request does not require an Annex solely for this check.

When context is needed, use the existing packet and Annex fields. Give established facts with their sources in an appropriate existing Annex field, including verbatim evidence where appropriate. Identify uncertainty and do not present an inference as a confirmed decision. A pointer is sufficient only when the recipient can access it and it supplies the necessary context; a pointer does not make its target a binding artifact. Observe access and disclosure restrictions.

If necessary context is missing, uncertain, inaccessible, or cannot be conveyed without changing the request's meaning, stop and resolve the gap before dispatch. Ask the user when the gap cannot be resolved reliably from authorized sources. Do not invent context or ask the user to repeat facts that are already available.

Preserve the user's words and the existing packet schema. The Annex remains non-authoritative and cannot introduce requirements, expand scope, or replace binding artifacts. Preserve recipient verification, role and lane boundaries, session continuity, and the existing preview, exact-token, and payload identity rules, including the limited workflow-continuation exception and its conditions. This design does not create a runtime validator or change those rules.

## Policy surface and verification

The follow-on policy change belongs in `.config/opencode/skills/opencode-dispatch/SKILL.md`. Review related policy and references for conflicts and update cross-references only where needed. This is a policy-only change; it does not authorize implementation of a validator or changes to runtime behavior.

Review the policy semantically against these cases:

- A request says “here” and earlier conversation identifies the target and constraints: include the relevant established context and its source without changing the request.
- A self-contained request needs no additional context: do not require an Annex just to satisfy the check.
- A target or prior decision is uncertain or unavailable: resolve the gap or ask before dispatch; do not assert a guess as fact.
- An artifact contains needed context: a pointer is usable only if accessible and sufficient, and does not itself confer authority.
- Necessary context is sensitive or cannot be disclosed: preserve access restrictions and resolve the gap before dispatch.
- A packet with an Annex triggers the existing preview rules, except where the existing limited continuation exception applies. A changed payload still follows the applicable approval and identity rules.

Check field names, links, cross-references, and retained obligations. Policy prose needs semantic review and relevant structural validation, not tests that freeze wording. Such checks do not prove that an agent follows the policy.

## Risks and scope

Too little context leaves the recipient unable to work; too much can expose unrelated material or obscure the assignment. Select what is needed, preserve source and uncertainty, and respect disclosure boundaries. Context is evidence, not a new source of authority.

## User Check-in

Review this written specification before planning or implementing the policy change. Approve it or request revisions.
