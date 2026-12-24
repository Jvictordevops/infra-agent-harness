#!/usr/bin/env bash
# Sourced by the guards (PreToolUse hooks): every block goes through guard_deny, and a guard that cannot read its
# input blocks, it never lets the call through. Claude Code treats any exit code other than 2 as "go on", so a
# guard that fails halfway would be a guard that is not there.
#   guard_deny <guard> <reason>   the one place that blocks: the reason on stderr (Claude Code shows it to the
#                                 agent on exit 2), the same reason as {"permissionDecision":"deny",
#                                 "permissionDecisionReason":"<guard>: <reason>"} on stdout (Copilot CLI shows the
#                                 reason of that JSON, and only "hook exited with code 2" for stderr), exit 2.
#                                 The JSON is built by jq; without jq (or if jq fails) only stderr and exit 2.
#   guard_need_jq <guard>     blocks when jq is not installed (the guards read the hook input with it)
#   guard_bad_input <guard>   blocks: the hook input could not be parsed
#   guard_broken_tool <guard> <tool>   blocks: a tool the guard needs to read the command (awk) failed
#   guard_unrecognised_input <guard>   blocks: a shell tool call in Copilot's format with no command to read (hooks/lib/input.sh)
# Tests: tests/fail-closed.sh, tests/input.sh

guard_deny() { # $1 guard, $2 reason
  local msg="$1: $2"
  if command -v jq >/dev/null 2>&1; then
    jq -nc --arg r "$msg" '{permissionDecision: "deny", permissionDecisionReason: $r}' 2>/dev/null || true
  fi
  printf '%s\n' "$msg" >&2
  exit 2
}

guard_need_jq() {
  command -v jq >/dev/null 2>&1 && return 0
  guard_deny "$1" "jq is not installed, so this guard cannot read the command and blocks it (it fails closed). Ask the user to install jq (apt-get install jq, brew install jq); nothing gets through until then."
}

guard_broken_tool() { # $1 guard, $2 tool
  guard_deny "$1" "$2 failed on this machine, so this guard cannot read the command and blocks it (it fails closed). Tell the user: run bin/doctor of the harness; installing gawk (apt-get install gawk) may fix it, and it is a bug of the harness on this system."
}

guard_bad_input() {
  guard_deny "$1" "cannot read the hook input (not JSON), so this guard blocks the call (it fails closed)."
}

guard_unrecognised_input() { # $1 guard (hooks/lib/input.sh): a shell tool call whose command cannot be found
  guard_deny "$1" "unrecognised hook input (a shell tool call without a command the guard can read), so this guard blocks the call (it fails closed)."
}
