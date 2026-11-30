# Managed Git identity

## Goal and scope

Use the identity selected from the host as the global Git default in the human environment. Synchronize it to the agent's global Git configuration before each new OpenCode session. Managed repositories inherit that default unless a repository has a local override. This design replaces the earlier proposal to copy the hub's local identity into managed children and automatically repair those children. It also replaces the earlier requirement that provisioning itself configure the agent global identity.

The existing host identity source-selection rules remain in effect. Do not derive the identity from `gh`. Existing commits are not rewritten. This work changes identity selection for future commits only.

## Evidence and investigation

The hub's local `user.name` has been observed with a literal backslash before the space. Its source is not confirmed. The resolver emits shell-escaped assignments, and the provision pipeline evaluates and forwards them. Resolver tests cover names with spaces but do not establish what happens across the full DevSpace pipeline boundary. The host global configuration could also contain the incorrect value.

Trace the selected identity from its host source through the actual provision path to the hub. Identify and fix the source of the malformed value. Reproduce the failure at the responsible boundary where possible. If the host source is already malformed, report that finding and correct the source through the appropriate user-controlled process rather than claiming a pipeline defect. Do not strip backslashes: an intended identity can contain one.

The user reported that Omnipy's child-local identity override has already been removed. Do not assume that other children have no intentional overrides.

## Design

- Provision the selected host name and email as global Git defaults for the human environment. Provisioning must not write hub-local name or email entries, including on repeated runs.
- Before each OpenCode launch, obtain the human-global name and email from a trusted source and pass them as literal data to an authorized, narrowly scoped pre-sandbox step. That step updates only the agent-global `user.name` and `user.email` and verifies the resulting pair before the session starts. Preserve unrelated settings and existing ownership and permissions. Do not grant the sandbox write access to the agent's global Git configuration or broaden sudo into a general-purpose write capability. The changed launch authority requires security review.
- If the source pair is incomplete, an update fails, or verification fails, stop the launch with a clear error. Do not start an agent session with an unverified pair. Rely on ordinary Git config write failures and verification; do not introduce a separate locking or transaction mechanism unless a small fix is clearly needed. A failed attempt can leave one field updated; do not claim an atomic two-field update.
- Synchronization occurs at launch, not necessarily when provisioning completes. Existing sessions and agent processes outside the OpenCode launch chain are not guaranteed to synchronize. Verify the effective configuration in each environment without assuming they share a home directory or configuration file.
- Preserve unrelated global settings and existing managed-child local overrides. The hub-local identity migration is the exception described below. New managed children must not receive copied local identity entries by default. Repository-local identity continues to take precedence over global identity.
- Migrate the hub away from its local identity only after the intended global values have been verified in both environments and the hub's local override has been identified. Remove the hub-local name and email so they no longer mask the global defaults; then verify the hub's effective identity. Preserve unrelated hub configuration. Do not propagate the observed malformed value.
- Report existing managed-child local name and email entries for user review. The report is read-only and identifies each affected child and value. Identify managed children safely; report invalid or ambiguous repositories without modifying unrelated configuration.
- Child-local removal is a one-off manual operation by the user, only after review. Provisioning and repair must not remove or replace those entries. Do not add an automated child-removal command as part of this design.
- If the selected identity is incomplete, do not silently invent a missing field or remove a working local hub identity in reliance on an incomplete global identity. Preserve the existing source-selection behavior and report the problem before migration.

## Behavioral acceptance

1. Investigation identifies the source of the observed malformed name, or reports what could not be verified and why. A regression test exercises the responsible boundary when the failure is reproduced.
2. The applicable provision and OpenCode launch paths preserve a name with spaces, an intentional backslash, and an email exactly from the selected host source to the human global configuration and then to the agent global configuration. They do not derive identity from `gh`.
3. After a successful launch-time synchronization, both environments resolve the intended global name and email. Unrelated global settings and agent config ownership and permissions remain intact. Missing identity fields do not cause the hub-local identity to be removed prematurely. An incomplete source, failed write, or failed verification stops the launch with a clear error.
4. After verified hub migration, the hub resolves the intended global identity without local name or email entries. New managed children inherit the global identity without copied local identity entries. An intentional local override still takes precedence.
5. The child report shows existing local fields and values without changing them. Provision and repair preserve child-local overrides. Invalid or ambiguous managed children are reported without changing unrelated repositories.
6. After hub migration, repeated provisioning does not recreate hub-local name or email entries. The hub resolves the intended human-global identity after provisioning and the intended agent-global identity after the next successful OpenCode launch. Provisioning is safe for unrelated configuration and does not silently remove child-local identity values.

Use behavioral tests at the appropriate host, pod-inside-nono, DevSpace, or deployed launch boundary. Verify the sandbox retains read-only access and that the changed launch authority is narrowly scoped. Run each check only in its designated context. Ask the user to run checks or live changes that require a host, outside-nono, or vscode context that the agent cannot access. Distinguish user-supplied evidence from agent-run checks.

## Hub-local removal

The approved implementation plan assigns live hub-local identity removal to the user in their own authorized shell, after global identity verification. Provision, repair, and agents do not perform this live removal.

## User Check-in

The user reviews this revised spec before the implementation plan is revised and dependent implementation resumes. Before interface-defining tests are implemented, offer them for user review. Obtain security review of the changed launch authority before dependent implementation. After the provision and launch changes are verified in the proper contexts, the user applies them and confirms both global identities after a new OpenCode launch before live hub-local removal. Verify the hub's effective identity after removal. Present the child-local report for review; the user decides which entries to remove manually.
