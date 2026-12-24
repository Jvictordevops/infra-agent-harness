#!/usr/bin/env bash
# Tests for hooks/pause-notice: one line when a big conversation comes back after a long pause; silent with a small one,
# after a short pause, the second time, and with anything it cannot read. It never blocks. Throwaway HOME.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$TMP"' EXIT
HOOK="$ROOT/hooks/pause-notice/pause-notice.sh"; H=""; LOG="$TMP/log.jsonl"
fail=0; homes=0
ko() { echo "FAIL: $1"; fail=1; }
unset XDG_STATE_HOME IAH_PAUSE_SECONDS IAH_PAUSE_TOKENS

new() { homes=$((homes + 1)); H="$TMP/home$homes"; mkdir -p "$H"; }   # a HOME without marks
at() { jq -nr --argjson s "$1" 'now - $s | floor | todateiso8601 | sub("Z$"; ".123Z")'; }   # $1 seconds ago
answer() { # $1 seconds ago, $2 tokens, $3 more fields: one answer of the agent, with its tokens split in three
  local x="${3:-}"; [ -n "$x" ] || x='{}'
  jq -nc --arg t "$(at "$1")" --argjson n "$2" --argjson x "$x" \
    '{type: "assistant", timestamp: $t, isSidechain: false, message: {model: "m", usage: {input_tokens: 2, cache_read_input_tokens: ($n - 1002), cache_creation_input_tokens: 1000}}} * $x'
}
run() { # $1 event, $2 entrypoint, $3 session: OUT and RC
  OUT="$(jq -nc --arg e "$1" --arg l "$LOG" --arg s "${3:-s1}" '{hook_event_name: $e, transcript_path: $l, session_id: $s, prompt: "hi"}' \
    | HOME="$H" CLAUDE_CODE_ENTRYPOINT="$2" "$HOOK" 2>"$TMP/err")"; RC=$?
}
silent() { # $1 label
  if [ "$RC" != 0 ] || [ -n "$OUT" ] || [ -s "$TMP/err" ]; then ko "$1: should be silent with exit 0 (exit $RC): $OUT $(cat "$TMP/err")"; fi
}
speaks() { [ -n "$OUT" ] || ko "$1: silent"; }
app() { # $1 label, $2 event: one line of context for the agent, nothing else
  if [ "$RC" != 0 ] || ! jq -e --arg e "$2" 'keys == ["hookSpecificOutput"] and .hookSpecificOutput.hookEventName == $e
    and (.hookSpecificOutput.additionalContext | test("one line") and test("200k tokens") and test("/close-task") and (test("\n") | not))' <<<"$OUT" >/dev/null
  then ko "$1: exit $RC, $OUT"; fi
}

# 1. Big and idle: it speaks, once per pause
new; answer 7300 200000 > "$LOG"
run UserPromptSubmit claude-desktop; app "app" UserPromptSubmit
case "$OUT" in *"after 2 hours idle"*) ;; *) ko "the pause is not named: $OUT" ;; esac
run UserPromptSubmit claude-desktop; silent "second message after the same pause"
run SessionStart claude-desktop; silent "resuming after the same pause"
run UserPromptSubmit claude-desktop s2; app "another session" UserPromptSubmit
answer 3700 200000 >> "$LOG"; run UserPromptSubmit claude-desktop; app "a new pause" UserPromptSubmit
# 2. On resume; and in a terminal the line goes to the user, not to the agent
new; answer 4000 200000 > "$LOG"; run SessionStart claude-desktop; app "resume" SessionStart
new; run SessionStart cli
jq -e 'keys == ["systemMessage"] and (.systemMessage | test("after 6[67] minutes idle") and (test("\n") | not))' <<<"$OUT" >/dev/null || ko "terminal: $OUT"
run UserPromptSubmit cli; silent "terminal, message after the notice of the resume"
# 3. Limits: more than one hour and more than 150,000 tokens, both
new; answer 3500 200000 > "$LOG"; run UserPromptSubmit cli; silent "short pause"
answer 90000 150000 > "$LOG"; run UserPromptSubmit cli; silent "exactly 150,000 tokens"
answer 90000 150001 > "$LOG"; run UserPromptSubmit cli; speaks "150,001 tokens"
new; answer 90 5000 > "$LOG"; export IAH_PAUSE_SECONDS=60 IAH_PAUSE_TOKENS=4000; run UserPromptSubmit cli; speaks "own limits"
new; answer 90000 200000 > "$LOG"; export IAH_PAUSE_TOKENS=lots; run UserPromptSubmit cli; silent "a limit that is not a number"
unset IAH_PAUSE_SECONDS IAH_PAUSE_TOKENS
# 4. What counts is the last real answer of the main conversation
new; { answer 9000 200000; answer 100 200000; } > "$LOG"; run UserPromptSubmit cli; silent "answered a moment ago"
{ answer 9000 20000; answer 8000 200000 '{"isSidechain": true}'; } > "$LOG"; run UserPromptSubmit cli; silent "only the sub-agent was big"
{ answer 9000 200000; answer 100 2000 '{"message": {"model": "<synthetic>"}}'; } > "$LOG"; run UserPromptSubmit cli; speaks "an error line hid the pause"
new; { answer 9000 200000; echo '{"type":"user","isCompactSummary":true}'; } > "$LOG"; run UserPromptSubmit cli; silent "summarised after the last answer"
{ answer 9000 200000; echo '{"type":"system","subtype":"compact_boundary"}'; } > "$LOG"; run UserPromptSubmit cli; silent "compacted after the last answer"
{ answer 9000 200000; printf '[1]\nnot json\n{"type":"assis'; } > "$LOG"; run UserPromptSubmit cli; speaks "a half-written line hid the pause"
# 5. Nothing it cannot read makes a sound or blocks
new; : > "$LOG"; run UserPromptSubmit cli; silent "empty transcript"
echo '{"type":"assistant","timestamp":"yesterday","message":{"usage":{"input_tokens":900000}}}' > "$LOG"; run UserPromptSubmit cli; silent "a time it cannot read"
answer 9000 200000 > "$LOG"; run PreToolUse cli; silent "another event"
run UserPromptSubmit cli '../../x'; silent "a session name that is a path"
for in in '' 'not json' '[]' '{}' '{"hook_event_name":"UserPromptSubmit","session_id":"s","transcript_path":"/nowhere"}' '{"sessionId":"s","prompt":"hi","cwd":"/"}'; do
  OUT="$(printf '%s' "$in" | HOME="$H" "$HOOK" 2>"$TMP/err")"; RC=$?; silent "input '$in'"
done
mkdir -p "$H/.local"; : > "$H/.local/state"; run UserPromptSubmit cli; silent "nowhere to leave the mark"
mkdir -p "$TMP/nojq"; ln -s "$(command -v bash)" "$TMP/nojq/bash"
OUT="$(printf '{}' | HOME="$H" PATH="$TMP/nojq" "$HOOK" 2>"$TMP/err")"; RC=$?; silent "no jq"
# 6. It writes only its mark, and hooks.json registers it for messages and for resumed sessions
new; run UserPromptSubmit cli
[ "$(cd "$H" && find . -type f)" = "./.local/state/infra-agent-harness/pause-notice/s1" ] || ko "wrote something else: $(cd "$H" && find . -type f)"
HJ="$ROOT/hooks/hooks.json"
jq -e '[.hooks.UserPromptSubmit[]?.hooks[].command | select(endswith("pause-notice.sh\""))] | length == 1' "$HJ" >/dev/null || ko "hooks.json: not on UserPromptSubmit"
jq -e '[.hooks.SessionStart[] | select(.matcher == "resume") | .hooks[].command | select(endswith("pause-notice.sh\""))] | length == 1' "$HJ" >/dev/null || ko "hooks.json: not on resume"
[ -x "$HOOK" ] || ko "pause-notice.sh is not executable"

if [ "$fail" = 0 ]; then echo "pause-notice: all tests passed"; else echo "pause-notice: tests FAILED"; exit 1; fi
