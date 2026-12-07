#!/usr/bin/env bash
# work-context.sh — keeps the work an agent is on across a compaction, so the summary does not depend on
# the agent remembering a rule ("save before compacting"). Three modes, one per hook event:
#   track    PostToolUse on Read: when the agent reads work/<context>/<id>/README.md, that work becomes the
#            active work of the session (one small state file per session id).
#   compact  PreCompact: prints instructions for the summary (Claude Code uses a PreCompact hook's stdout as
#            compaction instructions): the active work, its In progress items and what must survive.
#   restore  SessionStart, matcher "compact": adds the active work's In progress, Next steps and Traps
#            back as context right after the compaction.
# Not a guard: it never blocks and fails open (exit 0, no output) on anything it cannot read.
# State: ${IAH_STATE_DIR:-~/.local/state/infra-agent-harness}/sessions/<session id>.work (mode 600, 30 days).
# Tests: tests/work-context.sh
set -uo pipefail

MODE="${1:-}"
command -v jq >/dev/null 2>&1 || exit 0
INPUT="$(cat)"
STATE="${IAH_STATE_DIR:-$HOME/.local/state/infra-agent-harness}/sessions"
SID="$(printf '%s' "$INPUT" | jq -r '.session_id // ""' 2>/dev/null | tr -cd 'A-Za-z0-9_-')" || exit 0
[ -n "$SID" ] || exit 0
SFILE="$STATE/$SID.work"

# section <readme> <heading> <max chars>: the lines of "## <heading>" (blank lines and comments dropped)
section() {
  awk -v h="## $2" '/^## /{s=($0==h); next} s && NF && !/^<!--/' "$1" 2>/dev/null | cut -c1-400 | head -c "$3"
}

active_work() { # prints the active work dir when it still has a README
  local d
  [ -f "$SFILE" ] || return 1
  d="$(head -1 "$SFILE")"
  [ -n "$d" ] && [ -f "$d/README.md" ] || return 1
  printf '%s' "$d"
}

case "$MODE" in
  track)
    f="$(printf '%s' "$INPUT" | jq -r '.tool_input.file_path // ""' 2>/dev/null)" || exit 0
    case "$f" in
      */work/*/*/README.md|work/*/*/README.md) ;;
      *) exit 0 ;;
    esac
    case "$f" in /*) ;; *) f="$(printf '%s' "$INPUT" | jq -r '.cwd // "."' 2>/dev/null)/$f" ;; esac
    d="$(cd "$(dirname "$f")" 2>/dev/null && pwd -P)" || exit 0
    [ -f "$d/README.md" ] || exit 0
    mkdir -p "$STATE" 2>/dev/null && chmod 700 "$STATE" 2>/dev/null
    ( umask 077 && printf '%s\n' "$d" > "$SFILE" ) 2>/dev/null
    find "$STATE" -name '*.work' -mtime +30 -exec rm -f {} + 2>/dev/null
    exit 0 ;;

  compact)
    d="$(active_work)" || d=""
    echo "Compaction instructions from infra-agent-harness. Keep, word for word where it is an id or a path:"
    if [ -n "$d" ]; then
      echo "- The active work: $d (task ids as N.M with their short name)."
      ip="$(section "$d/README.md" "In progress" 1500)"
      [ -z "$ip" ] || printf -- '- Its README "In progress" before this session:\n%s\n' "$ip"
    else
      echo "- The work loaded in this session, if any (work/<context>/<id>/), and the task ids being worked on."
    fi
    echo "- Every task marked [~] or struck in this session, and every decision or finding not yet written as a record: list them as \"not yet recorded\"."
    echo "- Any open checkpoint (CP) waiting for the user, and anything delegated to an executor or a subagent."
    echo "- Whether read-only mode was on and which profile or context ro was limited to; commands a guard blocked and why."
    echo "- The next concrete step. Drop tool output that is already saved in files: keep the path instead."
    exit 0 ;;

  restore)
    d="$(active_work)" || exit 0
    ctx="Active work (infra-agent-harness, kept across the compaction): $d"
    for h in "In progress" "Next steps" "Traps"; do
      s="$(section "$d/README.md" "$h" 1200)"
      [ -z "$s" ] || ctx="$ctx"$'\n'"$h:"$'\n'"$s"
    done
    ctx="$ctx"$'\n'"Re-read the README or the current ROADMAP only if the task needs more than this."
    jq -n --arg c "$ctx" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $c}}'
    exit 0 ;;
esac
exit 0
