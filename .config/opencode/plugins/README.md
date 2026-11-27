# OpenCode local plugins

## `openai-compatible-fix.ts` debug logging

The `openai-compatible-fix` plugin supports lightweight, runtime debug logs in
its `chat.params` hook.

- Logging is **off by default**.
- Enable logging by setting `OPENCODE_PLUGIN_DEBUG` to one of:
  - `1`
  - `true`
  - `yes`
  - `on`

When enabled, the plugin logs only when it actually patches request options,
including model identifier and changed keys.

The patch also clears `output.maxOutputTokens` after setting
`options.max_completion_tokens` for reasoning models. This prevents downstream
OpenAI-compatible adapters from re-adding `max_tokens` from
`maxOutputTokens`.

## Workflow commit description

The `workflow-commit-tool-description.js` plugin changes one exact sentence in
the `bash` tool description. It does not change permissions or grant authority
outside the approved workflow, scope, and agent role. It affects new sessions
only. Existing sessions retain their instructions.

After review, deploy the approved revision through the managed checkout used
by the target runtime. Restart OpenCode. In the designated shell outside nono,
resolve the config path that the normal launcher uses and record the checkout
revision and OpenCode version. For a launcher that uses the standard XDG path:

```sh
config_dir="$(readlink -f "${XDG_CONFIG_HOME:-$HOME/.config}/opencode")"
printf 'OpenCode config: %s\n' "$config_dir"
git -C "$config_dir" rev-parse --show-toplevel HEAD
opencode --version
opencode debug info
```

If the launcher sets a different config path, resolve that path instead. Run
`opencode debug info` through the normal launcher, without `--pure`. Confirm
that the listed plugin URL resolves to
`$config_dir/plugins/workflow-commit-tool-description.js` in the recorded
checkout. The list proves discovery only, not delivery of the changed text.

From the deployed checkout, run the synthetic delivery gate in the designated
shell outside nono:

```sh
bash tests/pod-outside-nono/test_chatgpt_opencode_stub_gate.sh --workflow-commit-description
```

Record the baseline, plugin, and fixture rollback results with the revision,
version, and discovery result. The gate checks a new request, not whether a
model follows the instruction. If discovery or delivery cannot be verified,
do not rely on the exception.

On a missing or duplicate source sentence, the plugin writes a fixed diagnostic
to the launch's stderr and leaves the description unchanged. Silence does not
prove that the plugin loaded. To exercise both diagnostics, run this focused
test from a session inside nono in the checkout:

```sh
bash tests/pod-inside-nono/test_workflow_commit_tool_description.sh
```

For deployment rollback, the operator reverts or removes the plugin from the
deployed source and restarts OpenCode. Confirm that the plugin no longer appears
in `opencode debug info`, then run this check from the deployed checkout in the
designated shell outside nono:

```sh
bash tests/pod-outside-nono/test_chatgpt_opencode_stub_gate.sh --workflow-commit-description=original
```

Repeat discovery and delivery checks after OpenCode upgrades. If the tool ID,
source sentence, or hook API changes, stop and review; do not broaden the match.
