#!/bin/bash
# entrypoint.sh — Runs setup then launches Claude.
# For interactive bash debugging, source setup-env.sh directly:
#   source ~/setup-env.sh && claude

source /home/claudeuser/setup-env.sh

echo ""
read -rp "Press Enter to launch Claude (or Ctrl+C to abort)..." _

exec claude "$@"
