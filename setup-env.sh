#!/bin/bash
# setup-env.sh — Merges workspace settings with baked-in Docker settings.
# Sourced by entrypoint.sh at startup.

CLAUDE_DIR="/home/claudeuser/.claude"
HOST_DIR="/home/claudeuser/.claude-host"
WORKSPACE_SETTINGS="/workspace/.claude/settings.json"
MERGE_SCRIPT="$CLAUDE_DIR/hooks/merge_settings.js"

# ---------------------------------------------------------------------------
# Step 1: Check credentials
# ---------------------------------------------------------------------------

CREDS="$CLAUDE_DIR/.credentials.json"
if [ -f "$CREDS" ] && [ -s "$CREDS" ]; then
  echo "[setup] Credentials present ($(wc -c < "$CREDS") bytes) at $CREDS"
elif [ -f "$CREDS" ]; then
  echo "[setup] WARNING: Credentials file exists but is empty — re-run ./setup-auth.sh"
else
  echo "[setup] WARNING: No credentials file found — run ./setup-auth.sh on the host first"
fi

CLAUDE_JSON="/home/claudeuser/.claude.json"
CLAUDE_JSON_SRC="/home/claudeuser/.claude.json.src"

# Copy from staging mount so each container gets its own writable copy
if [ -f "$CLAUDE_JSON_SRC" ] && [ -s "$CLAUDE_JSON_SRC" ]; then
  cp "$CLAUDE_JSON_SRC" "$CLAUDE_JSON"
  echo "[setup] .claude.json copied from host ($(wc -c < "$CLAUDE_JSON") bytes)"
elif [ -f "$CLAUDE_JSON" ] && [ -s "$CLAUDE_JSON" ]; then
  echo "[setup] .claude.json present ($(wc -c < "$CLAUDE_JSON") bytes)"
else
  echo "[setup] WARNING: .claude.json not found — Claude may prompt for onboarding (run setup-auth.sh)"
fi

# ---------------------------------------------------------------------------
# Step 2: Merge host config overlay if mounted
# ---------------------------------------------------------------------------

if [ -d "$HOST_DIR" ] && [ "$(ls -A "$HOST_DIR" 2>/dev/null)" ]; then
  echo "[setup] Overlaying host config from ~/.claude-host"

  if [ -f "$HOST_DIR/settings.json" ]; then
    node "$MERGE_SCRIPT" \
      "$CLAUDE_DIR/settings.json" \
      "$HOST_DIR/settings.json" \
      "/tmp/host-merged.json"
    export CLAUDE_SETTINGS_PATH="/tmp/host-merged.json"
  fi

  if [ -d "$HOST_DIR/hooks" ]; then
    cp "$HOST_DIR/hooks/"* "$CLAUDE_DIR/hooks/" 2>/dev/null || true
    chmod +x "$CLAUDE_DIR/hooks/"*.sh 2>/dev/null || true
  fi
fi

# ---------------------------------------------------------------------------
# Step 3: Merge workspace settings if present
# ---------------------------------------------------------------------------

if [ -f "$WORKSPACE_SETTINGS" ]; then
  echo "[setup] Merging workspace .claude/settings.json"
  BASE="${CLAUDE_SETTINGS_PATH:-$CLAUDE_DIR/settings.json}"

  node "$MERGE_SCRIPT" \
    "$BASE" \
    "$WORKSPACE_SETTINGS" \
    "/tmp/merged-settings.json"

  export CLAUDE_SETTINGS_PATH="/tmp/merged-settings.json"
  echo "[setup] Using merged settings at $CLAUDE_SETTINGS_PATH"
else
  echo "[setup] No workspace settings — using global settings only"
fi
