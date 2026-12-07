#!/usr/bin/env bash
# Tests for hooks/output-trim (PostToolUse on Bash): off by default; with a limit, a long stdout is cut to head,
# tail and the lines that look like errors, and the whole output goes to a file. Input = the PostToolUse JSON
# Claude Code sends for Bash (tool_response: stdout, stderr, interrupted, isImage). Throwaway dirs.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"   # physical path: macOS temp dirs sit behind the /var -> /private/var link
trap 'rm -rf "$TMP"' EXIT
HOOK="$ROOT/hooks/output-trim/output-trim.sh"
fail=0
ko() { echo "FAIL: $1"; fail=1; }
unset IAH_OUTPUT_MAX_LINES IAH_REPO
mkdir -p "$TMP/scratch" "$TMP/repo"

input() { # $1 = stdout text, $2 = tool name (default Bash)
  jq -nc --arg o "$1" --arg t "${2:-Bash}" --arg cwd "$TMP/repo" --arg sp "$TMP/scratch" \
    '{session_id: "s", cwd: $cwd, scratchpad_dir: $sp, hook_event_name: "PostToolUse", tool_name: $t, tool_use_id: "toolu_01AB",
      tool_input: {command: "terraform plan"}, tool_response: {stdout: $o, stderr: "warn: x", interrupted: false, isImage: false}}'
}
BIG="$(for i in $(seq 1 2000); do if [ "$i" = 1234 ]; then echo "Error: something broke at $i"; else echo "line $i ok"; fi; done)"

# 1. Off by default: no output at all, whatever the size
OUT="$(input "$BIG" | "$HOOK")" || ko "off by default: exit status"; [ -z "$OUT" ] || ko "off by default: printed something"
OUT="$(input "$BIG" | IAH_OUTPUT_MAX_LINES=0 "$HOOK")"; [ -z "$OUT" ] || ko "limit 0 should be off"
OUT="$(input "$BIG" | IAH_OUTPUT_MAX_LINES=abc "$HOOK")"; [ -z "$OUT" ] || ko "a non-number limit should be off"

# 2. On, short output: untouched
OUT="$(input "$(seq 1 300)" | IAH_OUTPUT_MAX_LINES=400 "$HOOK")"; [ -z "$OUT" ] || ko "300 lines under a 400 limit were changed"

# 3. On, long output: head, tail, flagged line, path; same shape as the tool response
OUT="$(input "$BIG" | IAH_OUTPUT_MAX_LINES=400 "$HOOK")"
[ "$(jq -r '.hookSpecificOutput.hookEventName' <<<"$OUT" 2>/dev/null)" = PostToolUse ] || ko "not a PostToolUse output: ${OUT:0:200}"
NEW="$(jq -r '.hookSpecificOutput.updatedToolOutput.stdout' <<<"$OUT")"
jq -e '.hookSpecificOutput.updatedToolOutput | .stderr == "warn: x" and .interrupted == false and .isImage == false' <<<"$OUT" >/dev/null \
  || ko "other fields of the tool response not kept"
n="$(printf '%s\n' "$NEW" | wc -l | tr -d ' ')"; [ "$n" -le 260 ] || ko "trimmed output still $n lines"
case "$NEW" in "line 1 ok"*) ;; *) ko "head missing" ;; esac
case "$NEW" in *"line 2000 ok") ;; *) ko "tail missing" ;; esac
case "$NEW" in *"line 1234: Error: something broke at 1234"*) ;; *) ko "error line from the middle not flagged with its number" ;; esac
F="$TMP/scratch/iah-output-toolu_01AB.txt"
case "$NEW" in *"$F"*) ;; *) ko "path of the full output not given" ;; esac
[ "$(wc -l < "$F" | tr -d ' ')" = 2000 ] || ko "full output file incomplete"
perm="$(stat -c %a "$F" 2>/dev/null || stat -f %Lp "$F")"; [ "$perm" = 600 ] || ko "full output file mode $perm, not 600"

# 4. Limit from the work repo's .harness.conf; the environment wins
printf 'output_max_lines=400\n' > "$TMP/repo/.harness.conf"; git init -q "$TMP/repo"
OUT="$(input "$BIG" | "$HOOK")"; [ -n "$OUT" ] || ko ".harness.conf limit not read"
OUT="$(input "$BIG" | IAH_OUTPUT_MAX_LINES=0 "$HOOK")"; [ -z "$OUT" ] || ko "IAH_OUTPUT_MAX_LINES=0 does not win over .harness.conf"
rm -f "$TMP/repo/.harness.conf"

# 5. Only Bash; no scratchpad -> TMPDIR; fails open
OUT="$(input "$BIG" Read | IAH_OUTPUT_MAX_LINES=400 "$HOOK")"; [ -z "$OUT" ] || ko "a Read output was changed"
mkdir -p "$TMP/tmpdir"
OUT="$(input "$BIG" | jq -c 'del(.scratchpad_dir)' | IAH_OUTPUT_MAX_LINES=400 TMPDIR="$TMP/tmpdir" "$HOOK")"
[ -f "$TMP/tmpdir/iah-output-toolu_01AB.txt" ] || ko "no scratchpad: file not in TMPDIR"
OUT="$(printf 'not json' | IAH_OUTPUT_MAX_LINES=400 "$HOOK")" || ko "bad input: exit status"; [ -z "$OUT" ] || ko "bad input does not fail open"
OUT="$(input "$(seq 1 45)" | IAH_OUTPUT_MAX_LINES=10 "$HOOK")"; [ -z "$OUT" ] || ko "45 lines with a 10 limit: cut that saves nothing"

if [ "$fail" = 0 ]; then echo "output-trim: all tests passed"; else echo "output-trim: tests FAILED"; exit 1; fi
