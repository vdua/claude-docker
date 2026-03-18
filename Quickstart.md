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

> **Never commit `.env`** — add it to `.gitignore`.

---

## 2. Authenticate

Run the one-time auth helper. It opens a browser login and saves your credentials to `~/.claude/.credentials.json` on the host:

```bash
./setup-auth.sh
```

Complete the login in your browser. You only need to do this once — subsequent runs pick up the credentials file automatically.

---

## 3. Build the image

```bash
docker build -t claude-sandbox .
```

---

## 4. Run

```bash
# Current directory as workspace (prompts for auth method if not auto-detected)
./run-claude.sh

# Specific repo
./run-claude.sh /path/to/repo

# With a writable subfolder (everything else is read-only)
./run-claude.sh /path/to/repo output

```

Inside the container, run:

```bash
source ~/setup-env.sh
claude
```

---

## 5. Monitor tool call logs

Logs are written to `/tmp/claude-sandbox-logs` on your host (change via `CLAUDE_LOG_DIR`):

```bash
# List sessions
ls /tmp/claude-sandbox-logs/

# Tail live
tail -f /tmp/claude-sandbox-logs/<session-id>/logs.txt
```

---

See [Readme.md](Readme.md) for full configuration reference.
