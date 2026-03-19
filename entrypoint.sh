#!/bin/bash
# entrypoint.sh — Runs setup then launches Claude.
# For interactive bash debugging, source setup-env.sh directly:
#   source ~/setup-env.sh && claude

source /home/claudeuser/setup-env.sh

# Log current directory and whether it is writable
echo "Current directory: $(pwd)"
if [[ -w . ]]; then
  echo "Writable: yes"
else
  echo "Writable: no"
fi
echo ""

read -rp "Start Claude? [Y/n] " response
case "${response}" in
  ""|[yY]|[yY][eE][sS]) ;;
  *) echo "Aborted."; exit 0 ;;
esac

echo ""
exec claude --dangerously-skip-permissions
