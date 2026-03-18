#!/bin/bash
# setup-env.sh — Prepares ~/.claude for use inside the sandbox.
# Source this from bash before running claude:
#   source ~/setup-env.sh
#
# entrypoint.sh sources this automatically.

CLAUDE_DIR="/home/claudeuser/.claude"
DEFAULT_DIR="/home/claudeuser/.claude-default"
HOST_DIR="/home/claudeuser/.claude-host"
WORKSPACE_SETTINGS="/workspace/.claude/settings.json"
MERGE_SCRIPT="$DEFAULT_DIR/hooks/merge_settings.js"

# ---------------------------------------------------------------------------
# Step 1: Populate ~/.claude from baked-in defaults (it's a fresh tmpfs)
# ---------------------------------------------------------------------------

echo "[setup] Copying baked-in defaults to ~/.claude"
cp -r "$DEFAULT_DIR/." "$CLAUDE_DIR/"
chmod +x "$CLAUDE_DIR/hooks/"*.sh 2>/dev/null || true

# ---------------------------------------------------------------------------
# Step 2: Overlay host config from ~/.claude-host if mounted
# ---------------------------------------------------------------------------

if [ -d "$HOST_DIR" ] && [ "$(ls -A "$HOST_DIR" 2>/dev/null)" ]; then
  echo "[setup] Overlaying host config from ~/.claude-host"

  if [ -f "$HOST_DIR/settings.json" ]; then
    # Docker deny list and hooks win; host config adds to allow list etc.
    node "$MERGE_SCRIPT" \
      "$CLAUDE_DIR/settings.json" \
      "$HOST_DIR/settings.json" \
      "/tmp/host-merged.json"
    cp "/tmp/host-merged.json" "$CLAUDE_DIR/settings.json"
  fi

  # Copy any extra hooks from host (appended, not replacing docker hooks)
  if [ -d "$HOST_DIR/hooks" ]; then
    cp "$HOST_DIR/hooks/"* "$CLAUDE_DIR/hooks/" 2>/dev/null || true
    chmod +x "$CLAUDE_DIR/hooks/"*.sh 2>/dev/null || true
  fi
fi

# ---------------------------------------------------------------------------
# Step 3: Copy credentials if mounted
# ---------------------------------------------------------------------------

if [ -f "/home/claudeuser/.credentials.json" ]; then
  cp "/home/claudeuser/.credentials.json" "$CLAUDE_DIR/.credentials.json"
  echo "[setup] Credentials installed"
fi

# ---------------------------------------------------------------------------
# Step 4: Merge workspace settings if present
# ---------------------------------------------------------------------------

if [ -f "$WORKSPACE_SETTINGS" ]; then
  echo "[setup] Merging workspace .claude/settings.json"
  echo "[setup] Docker deny list and hooks will take precedence"

  node "$MERGE_SCRIPT" \
    "$CLAUDE_DIR/settings.json" \
    "$WORKSPACE_SETTINGS" \
    "/tmp/merged-settings.json"

  export CLAUDE_SETTINGS_PATH="/tmp/merged-settings.json"
  echo "[setup] Using merged settings at $CLAUDE_SETTINGS_PATH"
else
  echo "[setup] No workspace settings — using global settings only"
fi
