#!/usr/bin/env bash
# output-trim.sh — PostToolUse on Bash. Off by default. With a limit set, a command whose stdout has more
# lines than the limit reaches the agent as: the first and last lines, the lines that look like errors or
# warnings, and the path of a file with the whole output. The command has already run: only what the agent
# reads changes (updatedToolOutput), and nothing is lost, because the full output is in that file.
# Limit: IAH_OUTPUT_MAX_LINES (environment) or output_max_lines= in the work repo's .harness.conf; 0 or unset
# = off. The file goes to the session's scratchpad (scratchpad_dir of the hook input), else $TMPDIR, mode 600.
# Not a guard: it never blocks and fails open (exit 0, output unchanged) on anything it cannot read.
# Tests: tests/output-trim.sh
set -uo pipefail

HERE="$(cd "$(dirname "$(readlink -f "$0" 2>/dev/null || printf '%s' "$0")")" && pwd)"
command -v jq >/dev/null 2>&1 || exit 0
INPUT="$(cat)"

MAX="${IAH_OUTPUT_MAX_LINES:-}"
if [ -z "$MAX" ]; then
  cwd="$(printf '%s' "$INPUT" | jq -r '.cwd // ""' 2>/dev/null)"
  repo="${IAH_REPO:-$(git -C "${cwd:-.}" rev-parse --show-toplevel 2>/dev/null || true)}"
  # shellcheck source=bin/lib/conf.sh
  . "$HERE/../../bin/lib/conf.sh" 2>/dev/null || exit 0
  MAX="$(conf_get "$repo" output_max_lines)"
fi
case "$MAX" in ''|*[!0-9]*) exit 0 ;; esac
[ "$MAX" -gt 0 ] || exit 0

[ "$(printf '%s' "$INPUT" | jq -r '.tool_name // ""' 2>/dev/null)" = Bash ] || exit 0
out="$(printf '%s' "$INPUT" | jq -r '.tool_response.stdout // empty' 2>/dev/null)" || exit 0
total="$(printf '%s\n' "$out" | wc -l | tr -d ' ')"
[ "$total" -gt "$MAX" ] || exit 0

dir="$(printf '%s' "$INPUT" | jq -r '.scratchpad_dir // ""' 2>/dev/null)"
[ -n "$dir" ] && [ -d "$dir" ] || dir="${TMPDIR:-/tmp}"
id="$(printf '%s' "$INPUT" | jq -r '.tool_use_id // ""' 2>/dev/null | tr -cd 'A-Za-z0-9_-')"
file="$dir/iah-output-${id:-$(date +%s)-$$}.txt"
( umask 077 && printf '%s\n' "$out" > "$file" ) 2>/dev/null || exit 0

keep=$((MAX / 4)); [ "$keep" -ge 20 ] || keep=20
[ "$total" -gt $((2 * keep + 10)) ] || { rm -f "$file"; exit 0; }   # too short to be worth a cut
flagged="$(printf '%s\n' "$out" | sed -n "$((keep + 1)),$((total - keep))p" \
  | grep -n -i -E 'error|fail|fatal|panic|denied|forbidden|warn|exception|traceback' | head -n 40 \
  | awk -F: -v o="$keep" '{n=$1; sub(/^[^:]*:/, ""); print "  line " n + o ": " $0}')"
omitted=$((total - 2 * keep))
new="$(printf '%s\n' "$out" | head -n "$keep")"
new="$new"$'\n'"[output-trim: $omitted of $total lines left out; the whole output is in $file. Read or grep that file for anything below.]"
[ -z "$flagged" ] || new="$new"$'\n'"[lines left out that look like errors or warnings:]"$'\n'"$flagged"
new="$new"$'\n'"[...]"$'\n'"$(printf '%s\n' "$out" | tail -n "$keep")"

printf '%s' "$INPUT" | jq --arg s "$new" \
  '{hookSpecificOutput: {hookEventName: "PostToolUse", updatedToolOutput: (.tool_response + {stdout: $s})}}' 2>/dev/null || exit 0
exit 0
