# Claude Code Docker Sandbox

A sandboxed Docker environment for running Claude Code CLI with deterministic safety enforcement — filesystem isolation, command chaining prevention, and full tool call logging.

→ **New here? Start with [Quickstart.md](Quickstart.md)**

---

## Repository structure

```
claude-sandbox/
├── Dockerfile                        # Container definition
├── entrypoint.sh                     # Startup — sources setup-env.sh then launches Claude
├── setup-env.sh                      # Environment setup (sourceable from bash for interactive use)
├── setup-auth.sh                     # One-time OAuth login for Claude Max / Pro (run once per host)
├── run-claude.sh                     # Launch script
├── .env                              # Git identity config (never commit)
└── docker-claude/                    # Default Claude config baked into the image
    ├── settings.json                 # Permissions, deny list, hooks
    └── hooks/
        ├── log_tool_call.sh          # PreToolUse/PostToolUse hook — logs all tool calls
        ├── detect_chaining.js        # Quote-aware && / || chaining detector
        └── merge_settings.js         # Merges workspace settings with Docker global settings
```

---

## What lives where (inside the container)

| Path | Contents | Writable? |
|------|----------|-----------|
| `/workspace` | Your repo (mounted from host) | ❌ Read-only |
| `/workspace/<subdir>` | Writable subfolder (if specified as 2nd arg) | ✅ Yes |
| `/home/claudeuser/.claude` | Claude config + runtime state | ✅ tmpfs (fresh each session) |
| `/home/claudeuser/.claude-default` | Baked-in defaults (source for setup) | ❌ Read-only |
| `/home/claudeuser/.claude-host` | Host config override (if `~/.docker-claude` exists) | ❌ Read-only |
| `/home/claudeuser/.ssh` | SSH keys (mounted from host) | ❌ Read-only |
| `/tmp` | Scratch space, merged settings, credentials staging | ✅ tmpfs |
| `/tmp/claude-logs/<session-id>/` | Tool call logs (bind-mounted to host) | ✅ Yes |

---

## Config resolution order

At startup, `setup-env.sh` builds `~/.claude` in this order:

```
1. Copy ~/.claude-default → ~/.claude        (baked-in defaults, always applied)
2. If ~/.claude-host is mounted:
     merge ~/.claude-host/settings.json      (docker deny list wins)
     copy  ~/.claude-host/hooks/*            (appended after docker hooks)
3. If /workspace/.claude/settings.json exists:
     merge into ~/.claude/settings.json      (docker deny list wins)
     result written to /tmp/merged-settings.json
     CLAUDE_SETTINGS_PATH=/tmp/merged-settings.json
4. Launch Claude
```

### Overriding baked-in config without rebuilding

Create `~/.docker-claude` on your host. If it exists, it is mounted as `/home/claudeuser/.claude-host` and merged on top of the baked-in defaults:

```
~/.docker-claude/
├── settings.json       # merged with docker defaults (docker deny list always wins)
└── hooks/              # extra hooks appended after docker hooks
```

---

## Settings merge rules

| Field | Strategy |
|-------|----------|
| `permissions.deny` | **Union** — Docker denies always preserved, workspace cannot remove them |
| `permissions.allow` | Union — workspace can add commands |
| `hooks` | Docker hooks run first, workspace hooks appended |
| `systemPrompt` | Docker prompt prepended, workspace prompt appended |
| Everything else | Workspace wins |

---

## Safety enforcement

### Deterministic (OS / hook level)

| Rule | How enforced |
|------|-------------|
| Workspace read-only by default | `:ro` bind mount |
| No writes outside designated paths | `--read-only` Docker flag |
| No privilege escalation | `--cap-drop ALL` + `--security-opt no-new-privileges` |
| Runs as non-root | `claudeuser` |
| `rm` blocked | `permissions.deny` |
| `sudo` blocked | `permissions.deny` |
| `xargs rm/mv/chmod` blocked | `permissions.deny` |
| `-exec rm/mv` blocked | `permissions.deny` |
| `curl/wget` piped to shell blocked | `permissions.deny` |
| Command chaining (`&&`, `\|\|`) blocked | `PreToolUse` hook via `detect_chaining.js` |
| SSH keys read-only | `:ro` mount |

### Best-effort (system prompt only)

| Rule | Why not deterministic |
|------|----------------------|
| Pipe safety (e.g. `find \| wc`) | Glob patterns can't parse shell quoting |
| `sed -i` prevention | Pattern matching too coarse |

### Why `&&` / `||` is in the hook, not the deny list

A deny-list pattern like `Bash(* && *)` would falsely block:
```bash
git commit -m "fix: handle && operator in parser"
```
`detect_chaining.js` uses a quote-aware parser that correctly ignores `&&` / `||` inside quoted strings and heredocs.

---

## Logs

Tool call logs are written to `$CLAUDE_LOG_DIR` on the host (default: `/tmp/claude-sandbox-logs`).

Log format:

```
[2025-03-08T10:22:01Z] [PreToolUse] [Bash]
  => git status

[2025-03-08T10:22:01Z] [PostToolUse] [Bash]
  => git status
  exit_code: 0

[2025-03-08T10:22:05Z] [BLOCKED] [Bash] command chaining detected
  => git add -A && git commit -m "feat"
```

---

## Interactive / debugging mode

The container currently drops into `/bin/bash`. Before running `claude`, source the setup script:

```bash
source ~/setup-env.sh
claude
```

When ready to share with other teams, uncomment `ENTRYPOINT` in the Dockerfile and remove `/bin/bash` from the end of the `docker run` command in `run-claude.sh`.

---

## Rebuilding

Required after changes to `docker-claude/`, `entrypoint.sh`, or `setup-env.sh`:

```bash
docker build -t claude-sandbox .
```

Not required after changes to `~/.docker-claude` — it is mounted at runtime.
