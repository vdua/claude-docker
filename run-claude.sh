#!/bin/bash
# run-claude.sh — Launch Claude Code in a sandboxed Docker container

set -e

# Load .env from same directory as this script
ENV_FILE="$(dirname "$0")/.env"
if [ -f "$ENV_FILE" ]; then
  echo "Config: Loading .env from $ENV_FILE"
  set -a
  # shellcheck source=/dev/null
  source "$ENV_FILE"
  set +a
else
  echo "Config: No .env file found at $ENV_FILE, using defaults"
fi

IMAGE_NAME="claude-sandbox"
CONTAINER_NAME="claude-sandbox-$$"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_PATH="${1:-$(pwd)}"   # Pass repo path as arg, or use current dir
shift 1 2>/dev/null || true

# Next positional arg is writable subdir — only if it doesn't start with --
if [[ "${1:-}" != --* ]] && [[ -n "${1:-}" ]]; then
  WRITABLE_SUBDIR="${1}"
  shift 1
else
  WRITABLE_SUBDIR=""
fi
# Remaining args: parse --workdir for docker -w, forward everything else to claude
WORK_DIR=""
CLAUDE_ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --workdir|-w)
      WORK_DIR="/workspace/${2#/}"
      shift 2
      ;;
    --workdir=*)
      WORK_DIR="/workspace/${1#--workdir=}"
      WORK_DIR="/workspace/${WORK_DIR#/workspace/}"
      shift
      ;;
    *)
      CLAUDE_ARGS+=("$1")
      shift
      ;;
  esac
done

# ---------------------------------------------------------------------------
# Auth — OAuth only (Claude Max / Pro)
# Run ./setup-auth.sh first if ~/.claude/.credentials.json does not exist.
# ---------------------------------------------------------------------------

CLAUDE_CREDENTIALS="$HOME/.claude/.credentials.json"
if [ ! -f "$CLAUDE_CREDENTIALS" ]; then
  echo "Warning: No credentials.json found — run ./setup-auth.sh first to complete browser login"
fi

# ---------------------------------------------------------------------------
# Claude config — use ~/.docker-claude if it exists, otherwise use baked-in defaults
# ---------------------------------------------------------------------------

CLAUDE_CONFIG_FLAGS=""
DOCKER_CLAUDE_DIR="$HOME/.docker-claude"

# Host config mounts to ~/.claude-host (not ~/.claude) so the entrypoint can
# overlay it onto the writable tmpfs at ~/.claude
if [ -d "$DOCKER_CLAUDE_DIR" ]; then
  echo "Config: Will overlay host config from ~/.docker-claude"
  CLAUDE_CONFIG_FLAGS="-v $DOCKER_CLAUDE_DIR:/home/claudeuser/.claude-host:ro"
else
  echo "Config: Using baked-in defaults (no ~/.docker-claude found)"
fi

# Mount credentials file directly into ~/.claude (placeholder file exists in image)
if [ -f "$HOME/.claude/.credentials.json" ]; then
  CLAUDE_CONFIG_FLAGS="$CLAUDE_CONFIG_FLAGS \
    -v $HOME/.claude/.credentials.json:/home/claudeuser/.claude/.credentials.json"
fi

# Mount plugins to a staging path; setup-env.sh symlinks data dirs and rewrites
# path-containing JSON files so host-absolute installPaths resolve in the container.
if [ -d "$HOME/.claude/plugins" ]; then
  echo "Config: Mounting plugins from ~/.claude/plugins"
  CLAUDE_CONFIG_FLAGS="$CLAUDE_CONFIG_FLAGS \
    -v $HOME/.claude/plugins:/home/claudeuser/.claude/plugins.host:ro"
fi

# Mount .claude.json read-only at a staging path; setup-env.sh copies it to home
# so each container gets its own independent writable copy
if [ -f "$SCRIPT_DIR/.claude.json" ]; then
  echo "Config: Mounting .claude.json from $SCRIPT_DIR/.claude.json"
  CLAUDE_CONFIG_FLAGS="$CLAUDE_CONFIG_FLAGS \
    -v $SCRIPT_DIR/.claude.json:/home/claudeuser/.claude.json.src:ro"
else
  echo "Config: No .claude.json found — Claude may prompt for onboarding (run setup-auth.sh)"
fi


# ---------------------------------------------------------------------------
# Build image if needed, then run
# ---------------------------------------------------------------------------

if ! docker image inspect "$IMAGE_NAME" &>/dev/null; then
  echo "Building $IMAGE_NAME..."
  docker build -t "$IMAGE_NAME" "$(dirname "$0")"
fi

LOG_DIR="${CLAUDE_LOG_DIR:-/tmp/claude-sandbox-logs}/$CONTAINER_NAME"
mkdir -p "$LOG_DIR"

# Whole workspace writable: use single rw mount to avoid duplicate mount point
if [[ "$WRITABLE_SUBDIR" == "." ]]; then
  WORKSPACE_MOUNT=(-v "$REPO_PATH:/workspace")
elif [[ -n "$WRITABLE_SUBDIR" ]]; then
  WORKSPACE_MOUNT=(-v "$REPO_PATH:/workspace:ro" -v "$REPO_PATH/$WRITABLE_SUBDIR:/workspace/$WRITABLE_SUBDIR")
else
  WORKSPACE_MOUNT=(-v "$REPO_PATH:/workspace:ro")
fi

# Absolute paths for logging
WORKSPACE_ABS="$(cd "$REPO_PATH" && pwd)"
if [[ -n "$WORK_DIR" ]]; then
  WORKDIR_ABS="$WORK_DIR"
else
  WORKDIR_ABS="/workspace"
fi
if [[ "$WRITABLE_SUBDIR" == "." ]]; then
  WRITABLE_SUBDIR_ABS="$WORKSPACE_ABS"
elif [[ -n "$WRITABLE_SUBDIR" ]]; then
  WRITABLE_SUBDIR_ABS="$(cd "$REPO_PATH/$WRITABLE_SUBDIR" 2>/dev/null && pwd)" || WRITABLE_SUBDIR_ABS="$WORKSPACE_ABS/$WRITABLE_SUBDIR"
else
  WRITABLE_SUBDIR_ABS="(none, read-only)"
fi

echo "Workspace dir: $WORKSPACE_ABS"
echo "Workdir:       $WORKDIR_ABS"
echo "Subdirectory:  $WRITABLE_SUBDIR_ABS"
echo "Container:     $CONTAINER_NAME (logs: $LOG_DIR)"
echo ""
echo "docker run -it --rm \
  --name "$CONTAINER_NAME" \
  "${WORKSPACE_MOUNT[@]}" \
  -v "$HOME/.ssh":/home/claudeuser/.ssh:ro \
  -v "$LOG_DIR":/home/claudeuser/claude-logs \
  $CLAUDE_CONFIG_FLAGS \
  -e TERM="${TERM:-xterm-256color}" \
  -e HOST_HOME="$HOME" \
  -e GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-Claude Sandbox}" \
  -e GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-claude@sandbox}" \
  -e GIT_COMMITTER_NAME="${GIT_AUTHOR_NAME:-Claude Sandbox}" \
  -e GIT_COMMITTER_EMAIL="${GIT_AUTHOR_EMAIL:-claude@sandbox}" \
  ${WORK_DIR:+-w "$WORK_DIR"} \
  --tmpfs /tmp \
  --cap-drop ALL \
  --security-opt no-new-privileges \
  "$IMAGE_NAME" /bin/bash"
docker run -it --rm \
  --name "$CONTAINER_NAME" \
  "${WORKSPACE_MOUNT[@]}" \
  -v "$HOME/.ssh":/home/claudeuser/.ssh:ro \
  -v "$LOG_DIR":/home/claudeuser/claude-logs \
  $CLAUDE_CONFIG_FLAGS \
  -e TERM="${TERM:-xterm-256color}" \
  -e HOST_HOME="$HOME" \
  -e GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-Claude Sandbox}" \
  -e GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-claude@sandbox}" \
  -e GIT_COMMITTER_NAME="${GIT_AUTHOR_NAME:-Claude Sandbox}" \
  -e GIT_COMMITTER_EMAIL="${GIT_AUTHOR_EMAIL:-claude@sandbox}" \
  ${WORK_DIR:+-w "$WORK_DIR"} \
  --tmpfs /tmp \
  --cap-drop ALL \
  --security-opt no-new-privileges \
  "$IMAGE_NAME" /bin/bash