#!/bin/bash
# entrypoint.sh — Runs setup then launches Claude.
# For interactive bash debugging, source setup-env.sh directly:
#   source ~/setup-env.sh && claude

source /home/claudeuser/setup-env.sh

exec claude "$@"
