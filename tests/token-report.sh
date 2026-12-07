#!/usr/bin/env bash
# Tests for bin/token-report on synthetic transcripts (the JSONL lines Claude Code writes: one line per content
# block of a response, all with the same message id and usage). Throwaway folder; reads nothing real.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"   # physical path: macOS temp dirs sit behind the /var -> /private/var link
trap 'rm -rf "$TMP"' EXIT
TR="$ROOT/bin/token-report"
fail=0
ko() { echo "FAIL: $1"; fail=1; }

line() { # $1 session, $2 message id, $3 model, $4 content type, $5 sidechain (true|false) + usage i o cr cc
  jq -nc --arg s "$1" --arg m "$2" --arg mo "$3" --arg ct "$4" --argjson side "$5" \
    --argjson i "$6" --argjson o "$7" --argjson cr "$8" --argjson cc "$9" \
    '{type: "assistant", sessionId: $s, isSidechain: $side, cwd: "/home/u/code/my-repo", timestamp: "2026-12-01T10:00:00Z",
      message: {id: $m, model: $mo, usage: {input_tokens: $i, output_tokens: $o, cache_read_input_tokens: $cr, cache_creation_input_tokens: $cc},
                content: [{type: $ct, text: "SECRET-CONVERSATION-TEXT"}]}}'
}
P="$TMP/projects/-home-u-code-my-repo"; mkdir -p "$P/s1/subagents"
{
  line s1 m1 claude-opus text false 10 100 1000 50
  line s1 m1 claude-opus tool_use false 10 100 1000 50        # same response, second block: usage once, tool counted
  line s1 m2 claude-opus tool_use false 5 50 2000 0
  echo '{"type":"user","message":{"content":"hello"}}'
  line s1 m9 '<synthetic>' text false 999 999 999 999         # synthetic: never counted
} > "$P/s1.jsonl"
line s1 a1 claude-haiku tool_use false 1 10 300 20 > "$P/s1/subagents/agent-x.jsonl"   # subagent file
line s2 m3 claude-sonnet tool_use false 2 20 400 0 > "$P/s2.jsonl"

OUT="$("$TR" --dir "$TMP/projects" --json)" || ko "exit status"
j() { jq -r "$1" <<<"$OUT"; }
[ "$(j .sessions)" = 2 ] || ko "sessions: $(j .sessions)"
[ "$(j .responses)" = 4 ] || ko "responses (message id deduplicated, synthetic dropped): $(j .responses)"
[ "$(j .tokens.total)" = $((1160 + 2055 + 331 + 422)) ] || ko "total tokens: $(j .tokens.total)"
[ "$(j '.by_model[] | select(.model == "claude-haiku") | .subagents')" = 331 ] || ko "subagent tokens of haiku"
[ "$(j '.by_model[] | select(.model == "claude-opus") | .main')" = 3215 ] || ko "main tokens of opus"
[ "$(j '.top_sessions[] | select(.sid == "s1") | .tools')" = 2 ] || ko "tool calls of s1 (main agent only, both blocks of m1 and m2)"
[ "$(j '.top_sessions[] | select(.sid == "s1") | .turns')" = 2 ] || ko "turns of s1 exclude the subagent"
[ "$(j .tool_calls_per_session.max)" = 2 ] || ko "max tool calls per session"
[ "$(j .budget_guard_suggestion.hard)" = 100 ] || ko "hard suggestion floor of 100"
TXT="$("$TR" --dir "$TMP/projects")"
case "$TXT" in *"2 sessions"*"Subagents:"*"budget-guard from this data: IAH_BUDGET_SOFT="*) ;; *) ko "text report: $TXT" ;; esac
case "$TXT$OUT" in *SECRET-CONVERSATION-TEXT*) ko "the conversation text leaked into the report" ;; esac

# Old transcripts outside --days are left out; bad arguments and empty folders
touch -t 2001010000 "$P/s2.jsonl"   # YYMMDDhhmm: GNU and BSD touch
[ "$("$TR" --dir "$TMP/projects" --json --days 30 | jq .sessions)" = 1 ] || ko "--days did not leave out an old transcript"
"$TR" --days x >/dev/null 2>&1; [ "$?" = 2 ] || ko "--days x not refused"
"$TR" --dir "$TMP/nope" >/dev/null 2>&1; [ "$?" = 2 ] || ko "missing folder not refused"
mkdir -p "$TMP/empty"; OUT="$("$TR" --dir "$TMP/empty")" || ko "empty folder: exit status"
case "$OUT" in *"no responses"*) ;; *) ko "empty folder: $OUT" ;; esac

if [ "$fail" = 0 ]; then echo "token-report: all tests passed"; else echo "token-report: tests FAILED"; exit 1; fi
