# Managed Git identity

## Goal and scope

Use the identity selected from the host as the global Git default in both the human and agent environments. Managed repositories inherit that default unless a repository has a local override. This design replaces the earlier proposal to copy the hub's local identity into managed children and automatically repair those children.

The existing host identity source-selection rules remain in effect. Do not derive the identity from `gh`. Existing commits are not rewritten. This work changes identity selection for future commits only.

## Evidence and investigation

The hub's local `user.name` has been observed with a literal backslash before the space. Its source is not confirmed. The resolver emits shell-escaped assignments, and the provision pipeline evaluates and forwards them. Resolver tests cover names with spaces but do not establish what happens across the full DevSpace pipeline boundary. The host global configuration could also contain the incorrect value.

Trace the selected identity from its host source through the actual provision path to the hub. Identify and fix the source of the malformed value. Reproduce the failure at the responsible boundary where possible. If the host source is already malformed, report that finding and correct the source through the appropriate user-controlled process rather than claiming a pipeline defect. Do not strip backslashes: an intended identity can contain one.

The user reported that Omnipy's child-local identity override has already been removed. Do not assume that other children have no intentional overrides.

## Design

- Provision the selected host name and email as global Git defaults for both the human and agent environments. Verify the effective configuration in each environment; do not assume they share a home directory or configuration file. Provisioning must not write hub-local name or email entries, including on repeated runs.
- Preserve unrelated global settings and existing managed-child local overrides. The hub-local identity migration is the exception described below. New managed children must not receive copied local identity entries by default. Repository-local identity continues to take precedence over global identity.
- Migrate the hub away from its local identity only after the intended global values have been verified in both environments and the hub's local override has been identified. Remove the hub-local name and email so they no longer mask the global defaults; then verify the hub's effective identity. Preserve unrelated hub configuration. Do not propagate the observed malformed value.
- Report existing managed-child local name and email entries for user review. The report is read-only and identifies each affected child and value. Identify managed children safely; report invalid or ambiguous repositories without modifying unrelated configuration.
- Child-local removal is a one-off manual operation by the user, only after review. Provisioning and repair must not remove or replace those entries. Do not add an automated child-removal command as part of this design.
- If the selected identity is incomplete, do not silently invent a missing field or remove a working local hub identity in reliance on an incomplete global identity. Preserve the existing source-selection behavior and report the problem before migration.

## Behavioral acceptance

1. Investigation identifies the source of the observed malformed name, or reports what could not be verified and why. A regression test exercises the responsible boundary when the failure is reproduced.
2. The full applicable provision path preserves a name with spaces, an intentional backslash, and an email exactly from the selected host source to both environments. It does not derive identity from `gh`.
3. Both environments resolve the intended global name and email. Unrelated global settings remain intact. Missing identity fields do not cause the hub-local identity to be removed prematurely.
4. After verified hub migration, the hub resolves the intended global identity without local name or email entries. New managed children inherit the global identity without copied local identity entries. An intentional local override still takes precedence.
5. The child report shows existing local fields and values without changing them. Provision and repair preserve child-local overrides. Invalid or ambiguous managed children are reported without changing unrelated repositories.
6. After hub migration, repeated provisioning does not recreate hub-local name or email entries, and the hub still resolves the intended global identity. It is safe for unrelated configuration and does not silently remove child-local identity values.

Use behavioral tests at the appropriate host, pod-inside-nono, or DevSpace boundary. Run each check only in its designated context. Ask the user to run checks or live changes that require a host, outside-nono, or vscode context that the agent cannot access. Distinguish user-supplied evidence from agent-run checks.

## Open question for planning

Who performs the live hub-local identity removal after global identity verification: the user manually, or an agent in an authorized execution context? The decision for manual child-local removal does not resolve this question.

## User Check-in

The user reviews this spec before implementation planning. Before interface-defining tests are implemented, offer them for user review. After the provision fix is verified in the proper context, the user applies it and confirms both global identities before live hub-local removal. Verify the hub's effective identity after removal. Present the child-local report for review; the user decides which entries to remove manually.
