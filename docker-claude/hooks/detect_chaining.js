#!/usr/bin/env node
/**
 * detect_chaining.js
 *
 * Reads a bash command from argv[2] and exits with:
 *   0 — safe, allow
 *   1 — unsafe chaining detected, block
 *
 * Rules:
 *   ALLOW : && or || inside single or double quoted strings
 *   ALLOW : heredocs (<< or <<') — I/O redirection, not chaining
 *   ALLOW : chains where every segment starts with a safelisted command (e.g. git)
 *   BLOCK : chains where any segment starts with a denylisted command (e.g. rm, curl)
 *   BLOCK : chains involving unknown/arbitrary commands (conservative default)
 */

const cmd = process.argv[2] ?? "";

// Commands that are always safe to chain — read-only or well-understood writes
const CHAIN_ALLOWLIST = new Set([
  "git",
  "npm",
  "node",
  "npx",
  "echo",
  "mkdir",
  "touch",
  "cp",
  "mv",
  "cat",
  "ls",
  "find",
  "grep",
  "sed",
  "awk",
  "test",
  "true",
  "false",
  "cd",
]);

// Commands that must never appear in a chain
const CHAIN_DENYLIST = new Set([
  "rm",
  "rmdir",
  "sudo",
  "curl",
  "wget",
  "chmod",
  "chown",
  "dd",
  "mkfs",
  "shutdown",
  "reboot",
  "kill",
  "killall",
]);

/**
 * Split a command string into top-level segments separated by && or ||.
 * Correctly ignores && and || inside quoted strings and heredocs.
 * Returns null if a heredoc is detected (heredocs are always allowed).
 */
function splitTopLevel(cmd) {
  const segments = [];
  let current = "";
  let inSingle = false;
  let inDouble = false;
  let i = 0;

  while (i < cmd.length) {
    const c = cmd[i];
    const two = cmd.slice(i, i + 2);

    // Heredoc — always safe, no need to parse further
    if (!inSingle && !inDouble && two === "<<") {
      return null;
    }

    // Track single-quote context
    if (c === "'" && !inDouble) {
      inSingle = !inSingle;
      current += c;
      i++;
      continue;
    }

    // Track double-quote context
    if (c === '"' && !inSingle) {
      if (inDouble && cmd[i - 1] === "\\") {
        current += c;
        i++;
        continue;
      }
      inDouble = !inDouble;
      current += c;
      i++;
      continue;
    }

    // Inside quotes — accumulate as-is
    if (inSingle || inDouble) {
      current += c;
      i++;
      continue;
    }

    // Top-level && or || — segment boundary
    if (two === "&&" || two === "||") {
      segments.push(current.trim());
      current = "";
      i += 2;
      continue;
    }

    current += c;
    i++;
  }

  segments.push(current.trim());
  return segments;
}

/**
 * Extract the base command name from a segment, ignoring leading env vars.
 * e.g. "NODE_ENV=prod node app.js" → "node"
 *      "git commit -m 'msg'"       → "git"
 */
function baseCommand(segment) {
  const tokens = segment.trim().split(/\s+/);
  for (const token of tokens) {
    // Skip env var assignments like KEY=value
    if (/^[A-Z_][A-Z0-9_]*=/.test(token)) continue;
    return token;
  }
  return "";
}

// --- Main ---

const segments = splitTopLevel(cmd);

// Heredoc detected — always allow
if (segments === null) {
  process.exit(0);
}

// Single segment — no chaining at all
if (segments.length === 1) {
  process.exit(0);
}

// Multiple segments — validate each one
for (const segment of segments) {
  if (!segment) continue;
  const base = baseCommand(segment);

  if (CHAIN_DENYLIST.has(base)) {
    // Dangerous command in chain — block
    process.stderr.write(`Blocked: '${base}' is not allowed in a chained command.\n`);
    process.exit(1);
  }

  if (!CHAIN_ALLOWLIST.has(base)) {
    // Unknown command in chain — block conservatively
    process.stderr.write(`Blocked: '${base}' is not in the chain allowlist. Run it as a separate command.\n`);
    process.exit(1);
  }
}

// All segments are safelisted — allow
process.exit(0);