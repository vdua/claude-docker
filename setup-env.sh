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
# Step 2: Configure plugins
# The plugins dir is mounted read-only at plugins.host/. We symlink the large
# data dirs and rewrite the small JSON files that contain host-absolute paths.
# ---------------------------------------------------------------------------

PLUGINS_HOST="/home/claudeuser/.claude/plugins.host"
PLUGINS_DIR="/home/claudeuser/.claude/plugins"

if [ -d "$PLUGINS_HOST" ] && [ -n "${HOST_HOME:-}" ]; then
  mkdir -p "$PLUGINS_DIR"

  # cache/ must be writable so Claude can install/update plugins during the session
  if [ -d "$PLUGINS_HOST/cache" ]; then
    cp -r "$PLUGINS_HOST/cache" "$PLUGINS_DIR/cache"
  fi

  # Symlink read-only dirs — no copying needed
  for dir in marketplaces data; do
    if [ -d "$PLUGINS_HOST/$dir" ]; then
      ln -sfn "$PLUGINS_HOST/$dir" "$PLUGINS_DIR/$dir"
    fi
  done

  # Symlink files that contain no host-absolute paths
  for f in blocklist.json install-counts-cache.json; do
    [ -f "$PLUGINS_HOST/$f" ] && ln -sf "$PLUGINS_HOST/$f" "$PLUGINS_DIR/$f"
  done

  # Rewrite host-absolute paths in JSON metadata files
  for f in installed_plugins.json known_marketplaces.json; do
    if [ -f "$PLUGINS_HOST/$f" ]; then
      sed "s|${HOST_HOME}/.claude|/home/claudeuser/.claude|g" \
        "$PLUGINS_HOST/$f" > "$PLUGINS_DIR/$f"
    fi
  done

  PLUGIN_COUNT=$(jq '.plugins | keys | length' "$PLUGINS_DIR/installed_plugins.json" 2>/dev/null || echo "?")
  echo "[setup] Plugins configured ($PLUGIN_COUNT plugins)"
else
  echo "[setup] No plugins mounted — skills unavailable"
fi

# ---------------------------------------------------------------------------
# Step 3: Merge host config overlay if mounted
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
    

# ---------------------------------------------------------------------------
# Step 4: Check Chrome installation (required for chrome-devtools MCP)
# ---------------------------------------------------------------------------

CHROME_PATH="/opt/google/chrome/chrome"
if [ -f "$CHROME_PATH" ] || [ -L "$CHROME_PATH" ]; then
  # Binary check
  CHROME_VERSION=$("$CHROME_PATH" --version 2>/dev/null || echo "unknown")
  echo "[setup] Chrome binary: $CHROME_VERSION ($(readlink -f "$CHROME_PATH"))"

  # Headless smoke test — launches and exits cleanly
  if "$CHROME_PATH" --headless --dump-dom about:blank > /tmp/chrome-test.out 2>&1; then
    echo "[setup] Chrome smoke test: OK"
  else
    echo "[setup] Chrome smoke test: FAILED — output: $(cat /tmp/chrome-test.out)"
  fi

  # Start virtual display so headful Chrome works without a real X server
  Xvfb :99 -screen 0 1280x720x24 > /tmp/xvfb.log 2>&1 &
  export DISPLAY=:99
  echo "[setup] Xvfb started on DISPLAY=:99"

  # Start Chromium with remote debugging for chrome-devtools MCP
  "$CHROME_PATH" \
    --headless \
    --disable-gpu \
    --remote-debugging-port=9222 \
    --remote-debugging-address=0.0.0.0 \
    --disable-dev-shm-usage \
    > /tmp/chromium.log 2>&1 &
  CHROME_PID=$!
  echo "[setup] Chromium started on CDP port 9222 (pid $CHROME_PID)"

  # Wait up to 5s for CDP to be ready
  for i in 1 2 3 4 5; do
    if curl -sf http://localhost:9222/json/version > /tmp/chrome-cdp.out 2>&1; then
      BROWSER=$(jq -r '.Browser' /tmp/chrome-cdp.out 2>/dev/null || echo "unknown")
      echo "[setup] CDP port 9222: reachable ($BROWSER)"
      break
    fi
    sleep 1
    if [ "$i" -eq 5 ]; then
      echo "[setup] CDP port 9222: not reachable after 5s — check /tmp/chromium.log"
    fi
  done
else
  ALT_CHROME=$(command -v google-chrome 2>/dev/null || command -v google-chrome-stable 2>/dev/null || command -v chromium 2>/dev/null || echo "")
  if [ -n "$ALT_CHROME" ]; then
    echo "[setup] WARNING: Chrome not at $CHROME_PATH, found at $ALT_CHROME instead"
  else
    echo "[setup] ERROR: Chrome not installed — chrome-devtools MCP will not work"
  fi
fi

# Register chrome-devtools MCP in .claude.json (remove first to avoid duplicates)
claude mcp remove chrome-devtools 2>/dev/null || true
claude mcp add chrome-devtools --scope user \
  -e CDP_URL=http://localhost:9222 \
  -e DISPLAY=:99 \
  -e CHROME_PATH=/opt/google/chrome/chrome \
  -- /home/claudeuser/.claude/bin/chrome-devtools-mcp.sh
echo "[setup] chrome-devtools MCP registered"