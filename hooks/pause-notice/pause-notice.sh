#!/usr/bin/env bash
# pause-notice.sh — UserPromptSubmit, and SessionStart when resuming (plugin). Says, in one line, that a big conversation
# comes back after a long pause. The service forgets a conversation after about an hour without use, so the next
# message stores all of it again, and that is the dearest message of the day. With a small conversation, or after a
# short pause, it is silent. Once per pause. It never blocks: always exit 0, whatever it finds.
# It speaks when more than IAH_PAUSE_SECONDS (3600) went by since the last answer and that answer had read more than
# IAH_PAUSE_TOKENS (150000) tokens. Both facts come from the transcript of the session, read only.
# In a terminal the line goes straight to the user; elsewhere (desktop app, IDE) the agent is asked to say it, because
# those may not show hook messages.
# Tests: tests/pause-notice.sh
set -uo pipefail

IFS= read -rd '' IN || true   # read it always, first: leaving without reading breaks the pipe of whoever calls
command -v jq >/dev/null 2>&1 || exit 0
MIN_S="${IAH_PAUSE_SECONDS:-3600}"; MIN_T="${IAH_PAUSE_TOKENS:-150000}"
case "$MIN_S$MIN_T" in *[!0-9]*) exit 0 ;; esac

f() { jq -r --arg k "$1" 'if type == "object" then .[$k] // "" | strings else "" end' <<<"$IN" 2>/dev/null; }
EVENT="$(f hook_event_name)"; LOG="$(f transcript_path)"; ID="$(f session_id)"
case "$EVENT" in UserPromptSubmit|SessionStart) ;; *) exit 0 ;; esac
case "$ID" in ''|*[!A-Za-z0-9_-]*) exit 0 ;; esac
{ [ -f "$LOG" ] && [ -r "$LOG" ]; } || exit 0

# Last answer of the main conversation: "<time> <seconds since then> <tokens it read>". Nothing if the conversation was
# summarised after it: it is small again. A half-written last line is skipped.
last="$(tail -n 400 "$LOG" 2>/dev/null | jq -Rrn '
  reduce (inputs | fromjson? | objects) as $o (null;
    if $o.isCompactSummary == true or $o.subtype == "compact_boundary" then null
    elif $o.type == "assistant" and $o.isSidechain != true and ($o.message.usage | type) == "object" and $o.message.model != "<synthetic>" then $o
    else . end)
  | select(. != null) | .timestamp as $t | .message.usage
  | [$t, (now - ($t | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) | floor),
     ((.input_tokens // 0) + (.cache_read_input_tokens // 0) + (.cache_creation_input_tokens // 0))] | join(" ")' 2>/dev/null)"
read -r when gap tokens <<<"$last"
case "${gap:-x}${tokens:-x}" in *[!0-9]*) exit 0 ;; esac
{ [ "$gap" -gt "$MIN_S" ] && [ "$tokens" -gt "$MIN_T" ]; } || exit 0

# Once per pause: the mark of the session keeps the time of the answer before the pause it already spoke about
DIR="${XDG_STATE_HOME:-$HOME/.local/state}/infra-agent-harness/pause-notice"; MARK="$DIR/$ID"
[ "$(cat "$MARK" 2>/dev/null)" = "$when" ] && exit 0
{ mkdir -p "$DIR" && printf '%s\n' "$when" > "$MARK"; } 2>/dev/null || exit 0   # no mark, no notice: it would repeat

if [ "$gap" -ge 7200 ]; then ago="$((gap / 3600)) hours"; else ago="$((gap / 60)) minutes"; fi
line="Big conversation ($((tokens / 1000))k tokens) after $ago idle: going on stores all of it again. If the next thing is a new task, it is cheaper to save (/close-task) and open a new session."
if [ "${CLAUDE_CODE_ENTRYPOINT:-}" = cli ]; then jq -nc --arg m "$line" '{systemMessage: $m}'
else
  jq -nc --arg e "$EVENT" --arg m "infra-agent-harness, pause notice. Start your next reply with this, in one line and in the user's language, then do what they ask as usual: $line" \
    '{hookSpecificOutput: {hookEventName: $e, additionalContext: $m}}'
fi
exit 0
