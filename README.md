# DevPod OpenCode Dotfiles

Dotfiles, bootstrap scripts, and agent policy for a DevSpace-managed bare-git workspace hub. Use this repo to provision the workspace, apply the in-pod shell/OpenCode setup, and work safely from explicit checkouts such as `/workspaces/dotfiles/main` or `/workspaces/dotfiles/work/<branch>`.

## Start here

Choose the first command based on where you are:

- **Inside the workspace pod:** run `bash install.sh` from `/workspaces/dotfiles/main` or another explicit worktree to apply the dotfiles into `$HOME`.
- **On the host or DevSpace operator side:** run `devspace run-pipeline provision` to create or rebuild the workspace before opening a shell.
- **When the workspace already exists:** use `devspace run-pipeline doctor` for read-only health checks and `devspace run-pipeline repair` for non-destructive structural recovery.

Important guardrails:

- Never work directly from `/workspaces/dotfiles`; it is the bare hub manager root, not a normal checkout.
- Use `/workspaces/dotfiles/main` for the default checkout and `/workspaces/dotfiles/work/<branch>` for feature worktrees.
- Prefer `bin/new-worktree` and `bin/clone-repo` over manual `git worktree add` or `git clone` in the managed workspace.

## Backup: future work

Workspace backup is not implemented. The persistent volume is not an independent backup; loss of the volume or cluster can also mean loss of workspace data. Preserve important data separately, including unpushed work and local state.

The [workspace design](docs/superpowers/specs/2026-05-23-devspace-bare-hub-workspace-design.md#backup-and-export-architecture) describes a future host-pull backup and export flow. It is a design, not an available backup or restore procedure.

In the current Colima environment, the nono AppArmor rule is installed at `/etc/apparmor.d/dotfiles-nono-loopback` and the `dotfiles-nono-loopback-test` profile is loaded. The supplied profile is:

```apparmor
abi <abi/4.0>,
include <tunables/global>

profile dotfiles-nono-loopback-test /usr/local/bin/nono flags=(unconfined) {
  userns,
  include if exists <local/nono>
}
```

The profile permits user namespace creation for `/usr/local/bin/nono` and uses the `unconfined` flag. It affects the Colima VM's AppArmor policy, not only this pod; see [nono Policy](docs/superpowers/runbooks/nono-policy.md#isolated-loopback). The file was reported as owned by `root:root` with mode `644`.

Verification that the rule reloads after a Colima restart is deferred until PVC backup is available. A restart stops the cluster and ends active sessions; it does not itself request PVC deletion, but PVC survival has not been verified here. The `destroy` pipeline explicitly deletes the PVC.

## Main runbooks

- [DevSpace Bare Hub Usage](docs/superpowers/runbooks/devspace-bare-hub-usage.md) — day-to-day pod usage, install flow, navigation helpers, child repo onboarding, and managed worktree commands.
- [DevSpace Workspace Lifecycle](docs/superpowers/runbooks/devspace-workspace-lifecycle.md) — host-side lifecycle commands such as `provision`, `doctor`, `repair`, `destroy`, and `verify-ssh`.
- [Host Bare-Hub Bootstrap](docs/superpowers/runbooks/host-bare-hub-bootstrap.md) — first-time host bootstrap for the bare-hub + worktree layout before the workspace is mounted into DevPod.

## Key commands

### Host / operator

```bash
devspace run-pipeline provision
devspace run-pipeline doctor
devspace run-pipeline repair
devspace run-pipeline destroy
devspace run-pipeline login --provider <chatgpt|copilot|uio-yellow|uio-red>
devspace deploy
devspace dev
devspace enter -- zsh
```

Workspace image build variants:

```bash
devspace build
devspace build --var HUB_ALLOW_VSCODE_SUDO_NOPASSWD_ALL=1
```

`HUB_ALLOW_VSCODE_SUDO_NOPASSWD_ALL` is a DevSpace variable sourced from environment with default `0`; using `--var` is the explicit, documented override path.

Optional project-local defaults can be set in `.env` (loaded via `DEVSPACE_ENV_FILE`):

```bash
cp .env.example .env
```

- default build keeps constrained sudoers-only behavior.
- override build keeps broad `vscode` sudo (`/etc/sudoers.d/vscode`) for temporary local debugging.

### In-pod setup and navigation

```bash
bash install.sh
bash install.sh --dry-run
dhub
dre <repo>
dwt <branch>
bin/new-worktree --repo hub feature/example
bin/clone-repo https://github.com/<owner>/<repo>.git
```

### Agent / verification

```bash
bash tests/run.sh static
bash tests/pod-inside-nono/test_devspace_command_surface.sh
bash tests/pod-outside-nono/test_install_local_source_contract.sh
```

## Repo layout

- `/workspaces/dotfiles` — bare hub manager root; not an editable checkout
- `/workspaces/dotfiles/main` — default editable checkout
- `/workspaces/dotfiles/work/<branch>` — top-level hub feature worktrees
- `/workspaces/dotfiles/repos/<name>/<default-branch>` — child repo default checkout
- `/workspaces/dotfiles/repos/<name>/work/<branch>` — child repo feature worktrees
- `/workspaces/dotfiles/state/hub/etc/install.env` — persisted install-branch metadata used by shell/workspace helpers

## Agent docs

- [Canonical policy: `.config/opencode/AGENTS.md`](.config/opencode/AGENTS.md)
- [Maestro orchestrator: `.config/opencode/agents/maestro.md`](.config/opencode/agents/maestro.md)
- [Agent configuration directory: `.config/opencode/`](.config/opencode/)
