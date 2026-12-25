# shellcheck shell=bash
# Sourced by the hooks: log_decision <hook> <command> <reason> appends one JSON line to a local log,
# outside the repo. Never fails the hook: any error is swallowed. The secret values of the command are hidden
# (hooks/lib/redact.jq) and then it is cut to 300 chars. If they cannot be hidden, the command is not written.
# Log: $IAH_HOOK_LOG or ~/.local/state/infra-agent-harness/hook-decisions.jsonl (mode 600).
# Versions up to 0.7.0 wrote the command as it was: the first block with this version cleans what they left, once
# ("<log>.redacted" says it is done).

_LOG_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log_decision() {
  local log="${IAH_HOOK_LOG:-$HOME/.local/state/infra-agent-harness/hook-decisions.jsonl}" cmd
  {
    if [ ! -e "$log" ]; then mkdir -p "$(dirname "$log")" && (umask 077 && : > "$log" && : > "$log.redacted"); fi &&
    { cmd="$(jq -rn -L "$_LOG_LIB" --arg c "${2:0:4000}" 'include "redact"; $c | redact | .[:300]')" || cmd="(not recorded)"; } &&
    jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg hook "$1" --arg cmd "$cmd" \
      --arg reason "$3" --arg cwd "$PWD" \
      '{ts: $ts, hook: $hook, decision: "block", command: $cmd, reason: $reason, cwd: $cwd}' >> "$log"
    [ -e "$log.redacted" ] || _log_clean "$log"
  } 2>/dev/null || true
}

_log_clean() { # $1 log. In the background: a long log takes seconds, and a guard that runs out of time does not block
  (
    new="$1.new"
    [ -z "$(find "$new" -mmin +10 2>/dev/null)" ] || rm -f "$new"   # left by one that was stopped half way
    (umask 077; set -o noclobber; : > "$new") || exit 0              # another session is cleaning it
    n=$(($(wc -l < "$1")))
    # What the other sessions add meanwhile is already written without secrets: it goes behind
    if head -n "$n" "$1" | jq -Rr -L "$_LOG_LIB" 'include "redact"; . as $line
        | try (fromjson | .command |= (tostring | redact) | tojson) catch ($line | redact)' >> "$new" &&
      tail -n "+$((n + 1))" "$1" >> "$new" && mv "$new" "$1"
    then : > "$1.redacted"; else rm -f "$new"; fi
  ) </dev/null >/dev/null 2>&1 &
}
