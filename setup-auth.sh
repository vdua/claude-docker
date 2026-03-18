#!/bin/bash
# setup-auth.sh — One-time OAuth login for Claude Max / Pro subscriptions.
#
# Runs a temporary container with:
#   - network host  → OAuth localhost callback works
#   - writable ~/.claude → credentials saved back to your host
#
# After this runs successfully, ~/.claude/.credentials.json will exist
# and run-claude.sh will mount it automatically on every subsequent run.

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
IMAGE_NAME="claude-sandbox"

if ! docker image inspect "$IMAGE_NAME" &>/dev/null; then
  echo "Building $IMAGE_NAME..."
  docker build -t "$IMAGE_NAME" "$SCRIPT_DIR"
fi

CLAUDE_DIR="$HOME/.claude"
mkdir -p "$CLAUDE_DIR"

# Create .claude.json placeholder in script dir so the bind mount target exists.
# Claude will populate it during login; run-claude.sh mounts it on subsequent runs.
CLAUDE_JSON="$SCRIPT_DIR/.claude.json"
if [ ! -f "$CLAUDE_JSON" ]; then
  touch "$CLAUDE_JSON"
  echo "Config: Created empty $CLAUDE_JSON (will be populated during login)"
fi

echo ""
echo "Starting auth setup container..."
echo "  1. Run 'claude' inside the shell to complete browser login."
echo "  2. Once logged in, exit the shell (Ctrl+D or 'exit')."
echo "  3. ~/.claude.json will be saved to $CLAUDE_JSON"
echo ""

docker run -it --rm \
  --name claude-sandbox-auth \
  --network host \
  -v "$CLAUDE_DIR":/home/claudeuser/.claude \
  -v "$CLAUDE_JSON":/home/claudeuser/.claude.json \
  --tmpfs /tmp \
  "$IMAGE_NAME"

echo ""
if [ -f "$CLAUDE_DIR/.credentials.json" ]; then
  echo "Auth successful — credentials saved to $CLAUDE_DIR/.credentials.json"
else
  echo "Warning: No credentials file found. Complete browser login by running 'claude' inside the container."
fi

if [ -s "$CLAUDE_JSON" ]; then
  echo ".claude.json saved to $CLAUDE_JSON ($(wc -c < "$CLAUDE_JSON") bytes)"
else
  echo "Note: .claude.json is empty — Claude may prompt for onboarding on first run."
fi
echo ""
echo "You can now run: ./run-claude.sh /path/to/repo"
