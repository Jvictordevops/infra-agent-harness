#!/usr/bin/env bash
# Sourced by the guards (PreToolUse hooks), after hooks/lib/fail-closed.sh. Reads the hook input in the two formats
# the harness meets, with one call to jq:
#   Claude Code    {"tool_name":"Bash","tool_input":{"command":"…"},"cwd":"…"}
#   Copilot CLI    {"toolName":"bash","toolArgs":"{\"command\":\"…\"}","cwd":"…"}   (toolArgs: a JSON string or an object)
#                  also toolInput (object) and, in the PascalCase flavour, tool_name/tool_input as in Claude Code
#   guard_read_input <guard>   reads $INPUT (the guard has read its stdin and run guard_need_jq) and sets:
#     IN_TOOL     Bash, Read, Grep… (Copilot's bash→Bash, view→Read, grep→Grep); "Bash" when the input names none
#     IN_CMD      the command line of a shell tool call ("" when there is none)
#     IN_PATH     file_path, or else path, of the arguments ("" when there is none)
#     IN_PATHS    every path of the arguments, one per line: IN_PATH and "paths", where the grep of Copilot takes one
#                 path (a string) or several (a list)
#     IN_CWD      the working directory ("" when there is none); the guard moves into it when it exists (cd)
#     IN_ARGS_BAD 1 when toolArgs (the arguments in use) is a string that is not valid JSON
#     IN_COPILOT  1 when the input is in Copilot's own format (no tool_input, but toolName/toolArgs/toolInput), else 0
# Fails closed (exit 2): an input that is not JSON or has arguments of an unexpected type; and, in Copilot's format
# (guard_unrecognised_input): a toolArgs string that is not JSON, for any tool; a shell call without a command; a
# view (Read) call without a path. A grep without a path passes (it searches the working directory). A call in
# Claude's format with an empty command or path is not blocked, as before: there is nothing to look at.
# Copilot's powershell tool is not mapped: there is no Windows without WSL (docs/threat-model.md).
# Tests: tests/input.sh, tests/fail-closed.sh

# shellcheck disable=SC2034  # each guard reads the ones it needs
IN_TOOL=Bash IN_CMD='' IN_PATH='' IN_PATHS='' IN_CWD='' IN_ARGS_BAD=0 IN_COPILOT=0   # set by guard_read_input (also keeps set -u quiet)

# shellcheck disable=SC2016  # a jq program, not shell: nothing to expand
_IN_PROG='
def tool: if . == "bash" then "Bash" elif . == "view" then "Read" elif . == "grep" then "Grep" else . end;
(if .tool_input != null then .tool_input
 elif .toolInput != null then .toolInput
 elif (.toolArgs | type) == "string" then (.toolArgs | try fromjson catch null)
 else .toolArgs end) as $a
| ($a // {}) as $o
| ($o.file_path // $o.path // "") as $p
| ($o.paths | if . == null then [] elif type == "string" then [.] elif type == "array" and all(.[]; type == "string") then . else error("paths") end) as $ps
| [ "IN_TOOL="    + ((.tool_name // .toolName // "Bash") | tool | @sh),
    "IN_CMD="     + (($o.command // "") | @sh),
    "IN_PATH="    + ($p | @sh),
    "IN_PATHS="   + ([$p] + $ps | map(select(. != "")) | join("\n") | @sh),
    "IN_CWD="     + ((.cwd // "") | @sh),
    "IN_ARGS_BAD=" + ((.tool_input == null and .toolInput == null and (.toolArgs | type) == "string"
                      and ((.toolArgs | try (fromjson | true) catch false) | not)) | if . then "1" else "0" end),
    "IN_COPILOT=" + ((.tool_input == null and (.toolName != null or .toolArgs != null or .toolInput != null)) | if . then "1" else "0" end)
  ] | join("\n")'

guard_read_input() { # $1 guard; the hook input is in $INPUT
  local _in_out
  _in_out="$(printf '%s' "$INPUT" | jq -r "$_IN_PROG" 2>/dev/null)" || guard_bad_input "$1"
  eval "$_in_out"   # assignments built by jq's @sh: every value is single-quoted
  # Work in the directory of the agent: Copilot runs a plugin hook in the plugin folder, and the guards resolve relative paths
  # (realpath, protected folders) and log $PWD. A cwd that does not exist: stay where we are. Callers use absolute paths.
  if [ -n "$IN_CWD" ] && [ -d "$IN_CWD" ]; then cd "$IN_CWD" 2>/dev/null || true; fi
  if [ "$IN_ARGS_BAD" = 1 ]; then guard_unrecognised_input "$1"; fi
  if [ "$IN_COPILOT" = 1 ] && [ "$IN_TOOL" = Bash ] && [ -z "$IN_CMD" ]; then guard_unrecognised_input "$1"; fi
  if [ "$IN_COPILOT" = 1 ] && [ "$IN_TOOL" = Read ] && [ -z "$IN_PATH" ]; then guard_unrecognised_input "$1"; fi
  return 0
}
