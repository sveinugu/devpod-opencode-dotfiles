# OpenCode token optimization design

## Goal and scope

Reduce unnecessary context and token usage in long OpenCode sessions across the workspace, without weakening security or losing information needed to complete work. The repository's `.config/opencode/` is the source for the installed global workspace configuration. Project-specific overrides may still apply.

Compare native OpenCode settings with RTK, `opencode-snip` and its `snip` binary, Tokenade, Context Mode, DCP, and Headroom. Also record other credible alternatives discovered during evaluation. Image or provisioning changes are in scope when needed for a selected tool. Preserve existing models, plugins, permissions and workflow behavior unless a separately approved change requires otherwise.

## Design

Establish a baseline before changing normal sessions. Evaluate each candidate separately and initially opt in to test sessions. Do not stack output compressors during the initial comparison. Examine pinned candidate versions and their configuration, dependencies, licenses, update behavior, data storage, network access, supported OpenCode version, failure behavior and rollback. Treat the candidates' published benchmarks as vendor evidence, not as measured workspace results.

The workspace image pins OpenCode 1.19.6. Verify settings and plugin support against the version actually deployed before relying on current upstream documentation. In particular, do not assume that V2 compaction settings or the handover's DCP configuration apply to that version. Assess native compaction and output limits alongside third-party tools. Preserve plan progress, active work, decisions, required guidance and unresolved errors across compaction; do not impose a summary length that discards necessary information.

RTK and snip primarily filter shell output. Tokenade also advertises read and context optimization. Context Mode indexes output and offers code execution and retrieval tools. DCP changes conversation context. Headroom can route provider traffic through a local proxy. Assess these different mechanisms and their overlap instead of assuming their savings add together. Assess proxy-based alternatives separately for credential handling and provider routing. The evaluation may select no third-party tool if none meets the requirements.

## Security and operational constraints

- Keep existing nono isolation, execution identities and permission rules intact. Do not treat a tool's own sandbox as a substitute for nono or assume that a plugin's execution tool preserves OpenCode's command permissions.
- Do not send a provider credential or request to a different upstream. Verify each enabled provider's routing before enabling any proxy.
- Use reproducible, pinned dependencies and a documented update path. Do not use a broad installer that silently changes shared runtime configuration. Evaluate telemetry and automatic updates before enabling them.
- Document retained data, access, retention and purge behavior. Avoid introducing unnecessary persistent copies of sensitive tool output.
- Provide a disable and rollback path. Full output or original content must be accessible when required for diagnosis; verify each selected tool's recovery mechanism rather than assuming it works.
- Agents must not execute `pod-outside-nono` work or run as `vscode`. Ask the human to run required checks in the designated context and return their output. Do not bypass guards or reproduce those operations indirectly.

## Evaluation and acceptance

Use representative output-heavy and long-session tasks, including a failed command and a workflow that continues after compaction. Compare baseline and candidate runs for task success, meaningful failure details, exit status, output recovery, continuity of user instructions and decisions, delegation and skill context, retries, input and cache-read tokens, and metered cost when available. Record provider, model, versions, workload and execution context. Separate estimated savings, vendor claims, human-supplied results and agent-run evidence; do not treat cache-read tokens as billed spend for flat-rate providers.

Behavioral checks for any proposed runtime configuration or integration must establish that normal startup works, existing permissions and isolation remain effective, failures remain observable, and disabling the tool restores the baseline path. Verify provider routing and credential handling before a proxy is used. Validate structured configuration using the relevant pinned runtime's supported schema or parser. Use tests in their designated contexts and preserve their guards. Include appropriate static checks and human-run deployed checks in the implementation plan.

Select the smallest useful configuration from the evidence. Document trade-offs, limitations and any candidate not evaluated. Do not promise a particular token reduction or that average usage will converge to the historical median. Keep selected third-party tools opt-in during evaluation and until the relevant compatibility, security and continuity checks pass.

## User Check-in

The user reviews this specification before planning or implementation. After opt-in evaluation, present the results and proposed selected configuration to the user. Obtain separate approval before enabling any selected third-party tool automatically for all new workspace sessions. If the checks cannot be run or do not pass, keep that tool opt-in or disabled and report the limitation.

## Sources and open decisions

- [OpenCode configuration](https://opencode.ai/docs/config/) and [compaction guide](https://opencode.ai/docs/compaction/) describe current upstream behavior; confirm version applicability.
- [RTK](https://github.com/rtk-ai/rtk), [opencode-snip](https://github.com/VincentHardouin/opencode-snip), [Tokenade](https://github.com/pi-infected/tokenade), [Context Mode](https://github.com/mksglu/context-mode), [DCP](https://github.com/Tarquinen/opencode-dynamic-context-pruning), and [Headroom](https://github.com/headroomlabs-ai/headroom) are candidate sources.
- Candidate versions, exact native settings, opt-in mechanism, workload fixtures, required provisioning and the final selection remain open until evaluated. Any choice that changes the approved scope requires a user check-in.
