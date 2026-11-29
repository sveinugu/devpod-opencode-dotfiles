# Clear agent communication

## Goal

Make agent communication easier for the user to understand. Keep the detail and precise technical terms that a technically savvy reader needs.

## Scope

Require agents to load and apply `asd-ste100` to the communication they author. This includes short messages, reviews, task dispatches, handoffs and explanations of test results. It also includes messages between agents, because the user can read them.

Update the shared skill trigger and the related guidance in `delivery-workflow` and `asd-ste100` so that they agree. Remove the current exemptions for brief conversation, routing notices and exact-token prompts. Keep the existing requirements to use the skill for documentation, policy and review work. Code itself is not prose and is outside this communication requirement.

## Preserve meaning and evidence

Use plain English without removing useful detail. Keep established technical terms when they are precise and understandable to a technically savvy audience.

Preserve exact quotes, relayed requests, commands, code, identifiers, paths, protocol tokens and required formats. Do not rewrite raw test output or review evidence that must be relayed verbatim. Explain difficult output in agent-authored prose when useful, without changing the evidence.

This change does not alter workflow authority, role ownership, approval requirements or verification requirements. It does not require rewriting historical records or introducing a prose linter.

## Review and verification

Review the changed policy and skill guidance for consistent scope and for retained, changed and removed obligations. Check affected references and applicable document structure. Do not add tests that freeze prose. Structural checks alone cannot prove that agents follow the policy.

## User Check-in

Ask the user to review the committed spec before planning or implementing the policy change. Revise the spec if the user requests changes.
