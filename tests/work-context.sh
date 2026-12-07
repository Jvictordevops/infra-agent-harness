#!/usr/bin/env bash
# Tests for hooks/work-context: track (PostToolUse on Read), compact (PreCompact), restore (SessionStart compact).
# The input is the JSON Claude Code sends for each event (session_id, cwd, tool_input.file_path…).
# Throwaway state dir and work repo; touches nothing real.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"   # physical path: macOS temp dirs sit behind the /var -> /private/var link
trap 'rm -rf "$TMP"' EXIT
HOOK="$ROOT/hooks/work-context/work-context.sh"
export IAH_STATE_DIR="$TMP/state"
fail=0
ko() { echo "FAIL: $1"; fail=1; }

W="$TMP/repo/work/global/2026-12-07.example-work"
mkdir -p "$W/RECORD" "$W/ROADMAP"
cat > "$W/README.md" <<'EOF'
---
id: 2026-12-07.example-work
status: active
---
# Example

## In progress

- **1.2** [~] Key script ⇢ executor

## Next steps

- **1.3** Rollout plan

## Traps

- Run the guard tests after touching hooks/.

## Constraints

- Nothing in production.
EOF

ev() { # $1 event json fields (jq object body) -> runs the hook with mode $2; stdout in OUT, exit in RC
  OUT="$(jq -nc "{session_id: \"s-1\", cwd: \"$TMP/repo\", transcript_path: \"/x\", $1}" | "$HOOK" "$2" 2>"$TMP/err")"; RC=$?
}

# 1. Nothing tracked yet: restore is silent, compact gives generic instructions
ev '"hook_event_name": "SessionStart", "source": "compact"' restore
[ "$RC" = 0 ] && [ -z "$OUT" ] || ko "restore without a tracked work: rc=$RC out=$OUT"
ev '"hook_event_name": "PreCompact", "trigger": "auto", "custom_instructions": null' compact
[ "$RC" = 0 ] || ko "compact without a tracked work: rc=$RC"
case "$OUT" in *"The work loaded in this session"*"not yet recorded"*) ;; *) ko "compact without a work: generic instructions missing: $OUT" ;; esac

# 2. Reading a file that is not a work README tracks nothing
ev "\"hook_event_name\": \"PostToolUse\", \"tool_name\": \"Read\", \"tool_input\": {\"file_path\": \"$TMP/repo/notes.md\"}" track
[ "$RC" = 0 ] && [ -z "$OUT" ] || ko "track of a non-README: rc=$RC out=$OUT"
[ ! -e "$IAH_STATE_DIR/sessions/s-1.work" ] || ko "a non-README was tracked"
echo "# repo" > "$TMP/repo/README.md"   # a README that is not a work's
ev "\"hook_event_name\": \"PostToolUse\", \"tool_name\": \"Read\", \"tool_input\": {\"file_path\": \"$TMP/repo/README.md\"}" track
[ ! -e "$IAH_STATE_DIR/sessions/s-1.work" ] || ko "the repo README (not a work) was tracked"

# 3. Reading the work README (absolute and relative to cwd) makes it the active work
ev "\"hook_event_name\": \"PostToolUse\", \"tool_name\": \"Read\", \"tool_input\": {\"file_path\": \"work/global/2026-12-07.example-work/README.md\"}" track
[ "$RC" = 0 ] && [ -z "$OUT" ] || ko "track: rc=$RC out=$OUT"
[ "$(cat "$IAH_STATE_DIR/sessions/s-1.work" 2>/dev/null)" = "$W" ] || ko "relative README path not tracked as $W"
perm="$(stat -c %a "$IAH_STATE_DIR/sessions/s-1.work" 2>/dev/null || stat -f %Lp "$IAH_STATE_DIR/sessions/s-1.work")"
[ "$perm" = 600 ] || ko "state file mode is $perm, not 600"
ev "\"hook_event_name\": \"PostToolUse\", \"tool_name\": \"Read\", \"tool_input\": {\"file_path\": \"$W/README.md\"}" track
[ "$(cat "$IAH_STATE_DIR/sessions/s-1.work")" = "$W" ] || ko "absolute README path not tracked"

# 4. compact names the work and its In progress items; restore gives them back as SessionStart context
ev '"hook_event_name": "PreCompact", "trigger": "manual", "custom_instructions": null' compact
case "$OUT" in *"active work: $W"*"**1.2** [~] Key script"*) ;; *) ko "compact: work or In progress missing: $OUT" ;; esac
[ "${#OUT}" -lt 10000 ] || ko "compact output over the 10,000-character cap"
ev '"hook_event_name": "SessionStart", "source": "compact"' restore
[ "$RC" = 0 ] || ko "restore rc=$RC"
ctx="$(jq -r '.hookSpecificOutput.additionalContext' <<<"$OUT" 2>/dev/null)"
[ "$(jq -r '.hookSpecificOutput.hookEventName' <<<"$OUT" 2>/dev/null)" = SessionStart ] || ko "restore: not a SessionStart output: $OUT"
case "$ctx" in *"$W"*"In progress:"*"1.2"*"Next steps:"*"1.3"*"Traps:"*"guard tests"*) ;; *) ko "restore: context incomplete: $ctx" ;; esac
case "$ctx" in *"Nothing in production"*) ko "restore: carried a section it should not (Constraints)" ;; esac

# 5. Another session does not see this one's work; a session id cannot escape the state dir
OUT="$(jq -nc '{session_id: "s-2", hook_event_name: "SessionStart", source: "compact"}' | "$HOOK" restore)"
[ -z "$OUT" ] || ko "session s-2 got the work of s-1"
jq -nc --arg f "$W/README.md" '{session_id: "../../x", tool_input: {file_path: $f}}' | "$HOOK" track
[ ! -e "$TMP/x.work" ] && [ -e "$IAH_STATE_DIR/sessions/x.work" ] || ko "session id with ../ escaped the state dir"

# 6. A removed work is forgotten, bad input and no jq fail open
rm -rf "$W"
OUT="$(jq -nc '{session_id: "s-1"}' | "$HOOK" restore)"; [ -z "$OUT" ] || ko "restore of a removed work: $OUT"
printf 'not json' | "$HOOK" track || ko "bad input does not fail open"
printf '{}' | PATH="/nonexistent" /bin/bash "$HOOK" track || ko "no jq does not fail open"
printf '{"session_id":"s-1"}' | "$HOOK" unknown-mode || ko "unknown mode does not exit 0"

if [ "$fail" = 0 ]; then echo "work-context: all tests passed"; else echo "work-context: tests FAILED"; exit 1; fi
