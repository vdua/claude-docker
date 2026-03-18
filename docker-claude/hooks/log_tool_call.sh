#!/bin/bash
# log_tool_call.sh — logs every tool call and blocks unsafe command chaining

INPUT=$(cat)

SESSION_ID=$(echo "$INPUT" | jq -r '.session_id // "unknown"')
HOOK_EVENT=$(echo "$INPUT" | jq -r '.hook_event_name // "UnknownEvent"')
TOOL_NAME=$(echo "$INPUT"  | jq -r '.tool_name // "unknown"')
TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

LOG_DIR="/tmp/claude-logs/$SESSION_ID"
LOG_FILE="$LOG_DIR/logs.txt"
mkdir -p "$LOG_DIR"

HOOKS_DIR="$(dirname "$0")"

# ---------------------------------------------------------------------------
# PreToolUse: block command chaining via quote-aware parser
# ---------------------------------------------------------------------------

if [ "$HOOK_EVENT" = "PreToolUse" ] && [ "$TOOL_NAME" = "Bash" ]; then
  COMMAND=$(echo "$INPUT" | jq -r '.tool_input.command // ""')

  node "$HOOKS_DIR/detect_chaining.js" "$COMMAND" 2>/dev/null
  CHAIN_EXIT=$?

  if [ $CHAIN_EXIT -ne 0 ]; then
    {
      echo "[$TIMESTAMP] [BLOCKED] [$TOOL_NAME] command chaining detected"
      echo "  => $COMMAND"
      echo ""
    } >> "$LOG_FILE"

    echo "Command chaining using && or || is not allowed. Please run each command as a separate tool call."
    exit 2
  fi
fi

# ---------------------------------------------------------------------------
# Build a readable log entry per tool type
# ---------------------------------------------------------------------------

case "$TOOL_NAME" in
  Bash)
    DETAIL=$(echo "$INPUT" | jq -r '.tool_input.command // ""')
    ;;
  Write|Edit|MultiEdit)
    DETAIL=$(echo "$INPUT" | jq -r '.tool_input.file_path // ""')
    ;;
  Read|Glob|Grep)
    DETAIL=$(echo "$INPUT" | jq -r '.tool_input.file_path // .tool_input.pattern // ""')
    ;;
  WebSearch)
    DETAIL=$(echo "$INPUT" | jq -r '.tool_input.query // ""')
    ;;
  TodoWrite)
    DETAIL=$(echo "$INPUT" | jq -r '.tool_input.todos | length | tostring + " todo(s)"' 2>/dev/null || echo "")
    ;;
  *)
    DETAIL=$(echo "$INPUT" | jq -r '.tool_input | to_entries | map("\(.key)=\(.value)") | join(", ")' 2>/dev/null || echo "")
    ;;
esac

# ---------------------------------------------------------------------------
# Append to log
# ---------------------------------------------------------------------------

{
  echo "[$TIMESTAMP] [$HOOK_EVENT] [$TOOL_NAME]"
  [ -n "$DETAIL" ] && echo "  => $DETAIL"

  if [ "$HOOK_EVENT" = "PostToolUse" ]; then
    EXIT_CODE=$(echo "$INPUT" | jq -r '.tool_response.exit_code // ""')
    ERROR=$(echo "$INPUT"     | jq -r '.tool_response.stderr // "" | select(. != "")')
    [ -n "$EXIT_CODE" ] && echo "  exit_code: $EXIT_CODE"
    [ -n "$ERROR" ]     && echo "  stderr: $ERROR"
  fi

  echo ""
} >> "$LOG_FILE"