FROM node:20-slim

# Install system dependencies
RUN apt-get update && apt-get install -y \
    git \
    curl \
    bash \
    ca-certificates \
    openssh-client \
    jq \
    python3 \
    python3-pip \
    python3-venv \
    gnupg \
    wget \
    && rm -rf /var/lib/apt/lists/*

# Install Chromium (arm64-compatible) and wrap it at the path chrome-devtools MCP expects,
# injecting --no-sandbox so it works inside Docker (no kernel namespace support)
RUN apt-get update \
    && apt-get install -y chromium xvfb \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /opt/google/chrome \
    && printf '#!/bin/sh\nexec chromium --no-sandbox --disable-dev-shm-usage "$@"\n' \
         > /opt/google/chrome/chrome \
    && chmod +x /opt/google/chrome/chrome

# Install Claude Code CLI
RUN npm install -g @anthropic-ai/claude-code

# Create a non-root user for safety (node:20-slim already has uid 1000, so use 1001)
RUN useradd -m -u 1001 -s /bin/bash claudeuser

# Set up workspace directory
RUN mkdir -p /workspace && chown claudeuser:claudeuser /workspace

USER claudeuser
WORKDIR /workspace

# Git config (build-time defaults; override at runtime via run-claude.sh env vars)
ARG GIT_USER_EMAIL=claude@sandbox.local
ARG GIT_USER_NAME=Claude Sandbox
RUN git config --global user.email "${GIT_USER_EMAIL}" && \
    git config --global user.name "${GIT_USER_NAME}"

# Pre-trust common git hosts
RUN mkdir -p /home/claudeuser/.ssh && chmod 700 /home/claudeuser/.ssh
RUN ssh-keyscan github.com >> /home/claudeuser/.ssh/known_hosts 2>/dev/null || true && \
    ssh-keyscan gitlab.com >> /home/claudeuser/.ssh/known_hosts 2>/dev/null || true && \
    ssh-keyscan bitbucket.org >> /home/claudeuser/.ssh/known_hosts 2>/dev/null || true && \
    chmod 600 /home/claudeuser/.ssh/known_hosts

# Bake in Claude config (settings, hooks, rules)
RUN mkdir -p /home/claudeuser/.claude/hooks \
             /home/claudeuser/.claude/plugins.host \
             /home/claudeuser/.claude-host
COPY --chown=claudeuser:claudeuser docker-claude/settings.json /home/claudeuser/.claude/settings.json
COPY --chown=claudeuser:claudeuser docker-claude/hooks/         /home/claudeuser/.claude/hooks/
COPY --chown=claudeuser:claudeuser docker-claude/bin/           /home/claudeuser/.claude/bin/
RUN chmod +x /home/claudeuser/.claude/hooks/*.sh \
          /home/claudeuser/.claude/bin/*.sh

# Placeholders for bind mounts (files must exist in image for overlay to work)
RUN touch /home/claudeuser/.claude/.credentials.json \
          /home/claudeuser/.claude.json

COPY --chown=claudeuser:claudeuser setup-env.sh  /home/claudeuser/setup-env.sh
COPY --chown=claudeuser:claudeuser entrypoint.sh /home/claudeuser/entrypoint.sh
RUN chmod +x /home/claudeuser/setup-env.sh /home/claudeuser/entrypoint.sh

ENTRYPOINT ["/home/claudeuser/entrypoint.sh"]
