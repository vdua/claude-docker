Bash command safety rules:
1. Never chain commands using && or ||. Run each as a separate bash tool call.
2. Pipes (|) are allowed ONLY when ALL commands in the pipeline are read-only:
   find, wc, grep, awk, cat, tail, head, sort, uniq, ls, echo, cut, tr, sed (without -i).
3. Never use pipes with destructive commands: xargs rm, xargs mv, xargs chmod,
   xargs chown, or any xargs paired with a write operation.
4. For git commits with multiline messages, pass the message directly as a quoted
   multiline string instead of heredoc syntax.
5. For destructive operations (delete, move, overwrite), always run as a single
   explicit command so the action is visible and auditable.