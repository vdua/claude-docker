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

IMAGE_NAME="claude-sandbox"

if ! docker image inspect "$IMAGE_NAME" &>/dev/null; then
  echo "Building $IMAGE_NAME..."
  docker build -t "$IMAGE_NAME" "$(dirname "$0")"
fi

CLAUDE_DIR="$HOME/.claude"
mkdir -p "$CLAUDE_DIR"

echo ""
echo "Starting auth setup container..."
echo "Claude will open a browser login URL — complete the login, then return here."
echo ""

docker run -it --rm \
  --name claude-sandbox-auth \
  --network host \
  -v "$CLAUDE_DIR":/home/claudeuser/.claude \
  --tmpfs /tmp \
  "$IMAGE_NAME" /bin/bash -c "claude --dangerously-skip-permissions 2>/dev/null || claude"

if [ -f "$CLAUDE_DIR/.credentials.json" ]; then
  echo ""
  echo "Auth successful — credentials saved to $CLAUDE_DIR/.credentials.json"
  echo "You can now run: ./run-claude.sh /path/to/repo --auth oauth"
else
  echo ""
  echo "No credentials file found after login."
  echo "If you completed the browser login, Claude may be storing tokens in the macOS Keychain."
  echo "Try running 'claude' directly on your host to ensure a full login cycle completes."
fi
