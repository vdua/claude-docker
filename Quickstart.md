# Quickstart

## 1. Configure git identity

Copy `.env.example` to `.env` and fill in your details:

```bash
cp .env.example .env
```

```bash
# .env
GIT_AUTHOR_NAME="Your Name"
GIT_AUTHOR_EMAIL="you@example.com"
```

> **Never commit `.env`** — it is in `.gitignore`.

---

## 2. Authenticate

Run the one-time auth helper. It opens a shell inside a temporary container where you can complete browser login:

```bash
./setup-auth.sh
```

Inside the container shell, run:

```bash
claude
```

Complete the browser login, then exit the shell (`Ctrl+D` or `exit`). This saves:
- `~/.claude/.credentials.json` — OAuth credentials (on your host)
- `./claude.json` — Claude session state (in this repo directory, gitignored)

You only need to do this once. Subsequent runs mount both files automatically.

---

## 3. Build the image

```bash
docker build -t claude-sandbox .
```

---

## 4. Run

```bash
# Current directory as workspace (read-only)
./run-claude.sh

# Specific repo
./run-claude.sh /path/to/repo

# With a writable subfolder (everything else is read-only)
./run-claude.sh /path/to/repo output

# Pass flags through to Claude
./run-claude.sh /path/to/repo output --dangerously-skip-permissions
```

The container launches Claude directly. `setup-env.sh` runs first and prints a status summary before handing off.

---

## 5. Run multiple in parallel

Each invocation gets a unique container name (`claude-sandbox-<pid>`), so you can run as many as you need simultaneously:

```bash
./run-claude.sh /path/to/repo-a output &
./run-claude.sh /path/to/repo-b output &
```

---

## 6. Monitor tool call logs

Logs are written to `/tmp/claude-sandbox-logs/<container-name>/` on your host (change the base via `CLAUDE_LOG_DIR`). Inside the container they live at `/home/claudeuser/claude-logs/` to avoid conflicts with the `/tmp` tmpfs.

```bash
# List containers
ls /tmp/claude-sandbox-logs/

# Tail a specific container live
tail -f /tmp/claude-sandbox-logs/claude-sandbox-<pid>/logs.txt
```

---

See [Readme.md](Readme.md) for full configuration reference.
