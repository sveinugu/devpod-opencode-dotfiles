FROM mcr.microsoft.com/devcontainers/python:3

# Prevent prompts during installation
ENV DEBIAN_FRONTEND=noninteractive

ARG OPENCODE_VERSION=1.19.6
ARG OPENCODE_LINUX_X64_SHA256=47734e08968b30cc22a0bffb6d9feeed76ad4aa743213a12122040392d09a057
ARG OPENCODE_LINUX_ARM64_SHA256=5b68c1f4c5e75b4134e664cc8f36d634d64208d4fcfe5bcf3b48bab699c2dbac
ARG GLOW_VERSION=3.1.0
ARG GLOW_AMD64_SHA256=807c393ccb39b79bbb8e6ae4b6940854ac93d692f8b45a4eccd65ff5a53488c3
ARG GLOW_ARM64_SHA256=3bb6574ff9144dbe92085b813b27872485a2cd4deb3c2205eff92b9cdd5ec526
ARG LEAF_VERSION=1.29.3
ARG LEAF_AMD64_SHA256=4037cbe69a24820921ad56f2c43595c52563ec57ffce80e9b9cf53d2e2c40cf7
ARG LEAF_ARM64_SHA256=f07a87be4c6ccbabd2864bc61c1d72aa249d832cf1b2a01bed980529b19ef125
ARG HUB_ALLOW_VSCODE_SUDO_NOPASSWD_ALL=0

RUN printf 'HUB_ALLOW_VSCODE_SUDO_NOPASSWD_ALL=%s\n' "${HUB_ALLOW_VSCODE_SUDO_NOPASSWD_ALL}"

# 1. Install dependencies
# 2. Add NodeSource GPG key and repository
# 3. Install Node.js
RUN apt-get update \
    && mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://nodesource.com | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg \
    && mkdir -p /etc/apt/extra-sources.list.d \
    && echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://nodesource.com nodistro main" | tee /etc/apt/extra-sources.list.d/nodesource.list \
    && apt-get update && apt-get install -y nodejs npm \
    && apt-get clean -y \
    && rm -rf /var/lib/apt/lists/*

# Install additional packages
RUN apt-get update \
    && export DEBIAN_FRONTEND=noninteractive \
    && apt-get -y install --no-install-recommends acl direnv emacs gh ripgrep locales-all nscd mkcert \
    && apt-get clean -y \
    && rm -rf /var/lib/apt/lists/*

# Start the Name Service Cache Daemon (nscd) as a workaround for https://github.com/nolabs-ai/nono/issues/1827.
RUN service nscd start

# Install the pinned Glow package for the image architecture.
RUN set -eux; \
    glow_arch="$(dpkg --print-architecture)"; \
    case "$glow_arch" in \
      amd64) glow_sha256="$GLOW_AMD64_SHA256" ;; \
      arm64) glow_sha256="$GLOW_ARM64_SHA256" ;; \
      *) echo "Unsupported architecture for pinned Glow install: $glow_arch" >&2; exit 1 ;; \
    esac; \
    curl -fsSL "https://github.com/charmbracelet/glow/releases/download/v${GLOW_VERSION}/glow_${GLOW_VERSION}_${glow_arch}.deb" -o /tmp/glow.deb; \
    printf '%s  %s\n' "$glow_sha256" /tmp/glow.deb | sha256sum -c -; \
    dpkg -i /tmp/glow.deb; \
    rm /tmp/glow.deb

# Install the pinned Leaf binary for the image architecture.
RUN set -eux; \
    case "$(dpkg --print-architecture)" in \
      amd64) leaf_asset=leaf-linux-x86_64; leaf_sha256="$LEAF_AMD64_SHA256" ;; \
      arm64) leaf_asset=leaf-linux-arm64; leaf_sha256="$LEAF_ARM64_SHA256" ;; \
      *) echo "Unsupported architecture for pinned Leaf install" >&2; exit 1 ;; \
    esac; \
    curl -fsSL "https://github.com/RivoLink/leaf/releases/download/${LEAF_VERSION}/${leaf_asset}" -o /tmp/leaf; \
    printf '%s  %s\n' "$leaf_sha256" /tmp/leaf | sha256sum -c -; \
    install -o root -g root -m 0755 /tmp/leaf /usr/local/bin/leaf; \
    rm /tmp/leaf

# Trust only workspace-managed repositories across shared runtime users.
RUN git config --system --add safe.directory /workspaces/dotfiles/*

# Install 'uv' globally
COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /bin/

# Stage preparatory reusable helper surface for future privileged harness operations.
COPY scripts/lib/run-with-sudo-nono.sh /usr/local/libexec/dotfiles-run-helper
RUN chmod 0755 /usr/local/libexec/dotfiles-run-helper

ENV SHELL="/usr/bin/zsh"

# Create dedicated non-sudo runtime identity for sandboxed agent/OpenCode workloads
RUN if ! id -u agent >/dev/null 2>&1; then useradd --create-home --shell /usr/bin/zsh agent; fi
RUN install -d -o agent -g agent -m 0755 /home/agent/.config \
    && install -d -o agent -g agent -m 0700 /home/agent/.config/glow

# The agent's primary group can traverse this operator-owned root, but cannot
# list or write it. Sandboxes need separate grants to child directories.
RUN install -d -o vscode -g agent -m 0710 /var/lib/vscode-agent-shared-tmp
RUN install -d -o vscode -g agent -m 0710 /var/lib/vscode-agent-shared-tmp/tests

# Install pinned root-owned OpenCode raw binary (versioned path + stable symlink)
RUN set -eux; \
    opencode_version="v${OPENCODE_VERSION#v}"; \
    case "$(dpkg --print-architecture)" in \
      amd64) opencode_archive="opencode-linux-x64.tar.gz"; opencode_sha256="$OPENCODE_LINUX_X64_SHA256" ;; \
      arm64) opencode_archive="opencode-linux-arm64.tar.gz"; opencode_sha256="$OPENCODE_LINUX_ARM64_SHA256" ;; \
      *) echo "Unsupported architecture for pinned OpenCode install: $(dpkg --print-architecture)" >&2; exit 1 ;; \
    esac; \
    tmp_dir="$(mktemp -d)"; \
    curl -fsSL "https://github.com/anomalyco/opencode/releases/download/${opencode_version}/${opencode_archive}" -o "${tmp_dir}/opencode.tar.gz"; \
    printf '%s  %s\n' "$opencode_sha256" "${tmp_dir}/opencode.tar.gz" | sha256sum -c -; \
    mkdir -p "/usr/local/libexec/opencode/${OPENCODE_VERSION}"; \
    tar -xzf "${tmp_dir}/opencode.tar.gz" -C "$tmp_dir"; \
    install -m 0755 "$tmp_dir/opencode" "/usr/local/libexec/opencode/${OPENCODE_VERSION}/opencode"; \
    ln -sfn "/usr/local/libexec/opencode/${OPENCODE_VERSION}/opencode" /usr/local/bin/opencode-raw; \
    chown -R root:root /usr/local/libexec/opencode; \
    chown -h root:root /usr/local/bin/opencode-raw; \
    rm -rf "$tmp_dir"

# Set the existing non-root 'ubuntu' user as the default user
USER vscode

# Set the working directory to the user's home folder
WORKDIR /home/vscode

# Set ZSH as default shell for the user
RUN sudo chsh -s /usr/bin/zsh vscode

# Stage secure nono profile from build context for root-owned install
COPY .config/nono/profiles/devspace-opencode-secure.jsonc /tmp/devspace-opencode-secure.jsonc
COPY scripts/lib/generate-nono-profile.py /tmp/generate-nono-profile.py
COPY scripts/lib/launch-opencode-nono.sh /tmp/launch-opencode-nono.sh
COPY scripts/lib/chatgpt-headers.py /tmp/chatgpt-headers.py

# Install nono at image build time (slow step; isolated for caching)
RUN curl -fsSL https://nono.sh/install.sh -o /tmp/install-nono.sh \
    && sudo env NONO_INSTALL_DIR=/usr/local/bin sh /tmp/install-nono.sh \
    && rm -f /tmp/install-nono.sh \
    && sudo chown root:root /usr/local/bin/nono \
    && sudo chmod 0755 /usr/local/bin/nono

# Install root-owned generated profile writer helper
RUN sudo install -m 0755 /tmp/generate-nono-profile.py /usr/local/libexec/dotfiles-generate-nono-profile \
    && sudo chown root:root /usr/local/libexec/dotfiles-generate-nono-profile \
    && sudo rm -f /tmp/generate-nono-profile.py

# Install root-owned launch helper for constrained sudoers handoff
RUN sudo install -m 0755 /tmp/launch-opencode-nono.sh /usr/local/libexec/dotfiles-launch-opencode-nono \
    && sudo chown root:root /usr/local/libexec/dotfiles-launch-opencode-nono \
    && sudo rm -f /tmp/launch-opencode-nono.sh

# Install root-owned ChatGPT header helper that nono runs as a cmd:// credential
RUN sudo install -m 0755 /tmp/chatgpt-headers.py /usr/local/libexec/dotfiles-chatgpt-headers \
    && sudo chown root:root /usr/local/libexec/dotfiles-chatgpt-headers \
    && sudo rm -f /tmp/chatgpt-headers.py

# Install root-owned nono profile template and runtime profile directory
RUN sudo mkdir -p /etc/nono/profiles \
    && sudo cp /tmp/devspace-opencode-secure.jsonc /etc/nono/profiles/devspace-opencode-secure.jsonc \
    && sudo chown root:root /etc/nono/profiles/devspace-opencode-secure.jsonc \
    && sudo chmod 0644 /etc/nono/profiles/devspace-opencode-secure.jsonc \
    && sudo mkdir -p /etc/nono/profiles/runtime \
    && sudo chown root:root /etc/nono/profiles/runtime \
    && sudo chmod 0755 /etc/nono/profiles/runtime \
    && sudo rm -f /tmp/devspace-opencode-secure.jsonc

# Prepare root-owned nono runtime state/cache surfaces
RUN sudo mkdir -p /var/lib/nono/state /var/lib/nono/cache \
    && sudo chown -R agent:agent /var/lib/nono \
    && sudo chmod 0700 /var/lib/nono /var/lib/nono/state /var/lib/nono/cache

# Constrained sudoers contract for secure non-interactive nono/opencode launch path
RUN printf '%s\n' \
    'Defaults:vscode env_keep += "OPENAI_CHATGPT_SESSION ANTHROPIC_API_KEY COPILOT_GITHUB_TOKEN GPT_UIO_YELLOW_API_KEY GPT_UIO_RED_API_KEY"' \
    'vscode ALL=(root) NOPASSWD: /bin/cat /var/run/secrets/nono/providers/*' \
    'vscode ALL=(agent) NOPASSWD: /usr/bin/mkdir -p /home/agent/.config' \
    'vscode ALL=(agent) NOPASSWD: /usr/bin/rm -rf /home/agent/.config/opencode' \
    'vscode ALL=(agent) NOPASSWD: /usr/bin/ln -sfn /workspaces/dotfiles/main/.config/opencode /home/agent/.config/opencode' \
    'vscode ALL=(agent) NOPASSWD: /usr/bin/ln -sfn /workspaces/dotfiles/work/*/.config/opencode /home/agent/.config/opencode' \
    'vscode ALL=(root) NOPASSWD: /usr/local/libexec/dotfiles-generate-nono-profile --template * --runtime * --output-dir /etc/nono/profiles/runtime' \
    'vscode ALL=(root) NOPASSWD: /usr/bin/rm -rf --one-file-system --preserve-root=all -- /var/lib/vscode-agent-shared-tmp/.cleanup' \
    'vscode ALL=(root) NOPASSWD: /usr/local/libexec/dotfiles-launch-opencode-nono --setpriv-binary * --nono-binary * --profile * --agent-uid * --agent-gid * --runtime-home * --runtime-xdg-config-home * --runtime-xdg-cache-home * --runtime-xdg-data-home * --runtime-xdg-state-home * --opencode-xdg-state-home * --runtime-path * --runtime-bash-env * --opencode-config-content * --raw-opencode-binary * -- *' \
    'vscode ALL=(root) NOPASSWD: /usr/local/libexec/dotfiles-launch-opencode-nono --setpriv-binary * --nono-binary * --profile * --agent-uid * --agent-gid * --runtime-home * --runtime-xdg-config-home * --runtime-xdg-cache-home * --runtime-xdg-data-home * --runtime-xdg-state-home * --opencode-xdg-state-home * --runtime-path * --runtime-bash-env * --opencode-config-content * --raw-opencode-binary * --' \
    > /tmp/99-dotfiles-nono \
    && sudo install -o root -g root -m 0440 /tmp/99-dotfiles-nono /etc/sudoers.d/99-dotfiles-nono \
    && sudo visudo -cf /etc/sudoers.d/99-dotfiles-nono \
    && sudo rm -f /tmp/99-dotfiles-nono \
    && if [ "${HUB_ALLOW_VSCODE_SUDO_NOPASSWD_ALL:-0}" = "1" ]; then \
         printf '%s\n' 'vscode ALL=(ALL) NOPASSWD:ALL' > /tmp/99-dotfiles-vscode-debug; \
         sudo install -o root -g root -m 0440 /tmp/99-dotfiles-vscode-debug /etc/sudoers.d/99-dotfiles-vscode-debug; \
         sudo visudo -cf /etc/sudoers.d/99-dotfiles-vscode-debug; \
         sudo rm -f /tmp/99-dotfiles-vscode-debug; \
         sudo rm -f /etc/sudoers.d/vscode; \
       else \
         sudo rm -f /etc/sudoers.d/vscode /etc/sudoers.d/99-dotfiles-vscode-debug; \
       fi

# Unbuffered Python outputs for e.g. Kubernetes
ENV PYTHONUNBUFFERED=1
