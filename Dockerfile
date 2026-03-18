FROM node:20-slim

# Install system dependencies
RUN apt-get update && apt-get install -y \
    git \
    curl \
    bash \
    ca-certificates \
    openssh-client \
    jq \
    && rm -rf /var/lib/apt/lists/*

# Install Claude Code CLI
RUN npm install -g @anthropic-ai/claude-code

# Create a non-root user for safety (node:20-slim already has uid 1000, so use 1001)
# RUN useradd -m -u 1001 -g 1001 -s /bin/bash claudeuser

# Set up workspace directory
RUN mkdir -p /workspace && chown claudeuser:claudeuser /workspace

USER claudeuser
WORKDIR /workspace

# Git config
RUN git config --global user.email "vdua@adobe.com" && \
    git config --global user.name "vdua via Claude Sandbox"

# Pre-trust common git hosts
RUN mkdir -p /home/claudeuser/.ssh && chmod 700 /home/claudeuser/.ssh
RUN ssh-keyscan github.com >> /home/claudeuser/.ssh/known_hosts 2>/dev/null || true && \
    ssh-keyscan gitlab.com >> /home/claudeuser/.ssh/known_hosts 2>/dev/null || true && \
    ssh-keyscan bitbucket.org >> /home/claudeuser/.ssh/known_hosts 2>/dev/null || true && \
    chmod 600 /home/claudeuser/.ssh/known_hosts

# Bake in default claude config (rules, settings, hooks)
RUN mkdir -p /home/claudeuser/.claude/hooks \
             /home/claudeuser/.claude-host   # mount point for optional host config override
COPY --chown=claudeuser:claudeuser docker-claude/settings.json /home/claudeuser/.claude/settings.json
COPY --chown=claudeuser:claudeuser docker-claude/hooks/         /home/claudeuser/.claude/hooks/
COPY --chown=claudeuser:claudeuser docker-claude/rules/         /home/claudeuser/.claude/rules/
RUN chmod +x /home/claudeuser/.claude/hooks/*.sh

# Store defaults separately — entrypoint copies these into the writable tmpfs ~/.claude at runtime
RUN cp -r /home/claudeuser/.claude /home/claudeuser/.claude-default

COPY --chown=claudeuser:claudeuser setup-env.sh  /home/claudeuser/setup-env.sh
COPY --chown=claudeuser:claudeuser entrypoint.sh /home/claudeuser/entrypoint.sh
RUN chmod +x /home/claudeuser/setup-env.sh /home/claudeuser/entrypoint.sh

# ENTRYPOINT ["/home/claudeuser/entrypoint.sh"]