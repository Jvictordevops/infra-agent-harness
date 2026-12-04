#!/usr/bin/env bash
# Tests for hooks/lib/input.sh: the three guards read the hook input of Claude Code (tool_name, tool_input) and of
# Copilot CLI (toolName, toolArgs as a JSON string or an object, toolInput) and decide the same on both, and a shell
# tool call in Copilot's format whose command cannot be found blocks (it used to pass without a word).
# Feeds the guards with tool calls; runs nothing real.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
export IAH_HOOK_LOG="$TMP/hook-decisions.jsonl"   # keep test blocks out of the real decision log
export HOME="$TMP/home"; mkdir -p "$HOME/.config/infra-agent-harness"
export IAH_PROFILE_FILE="$TMP/profile" IAH_STABLE_LINK="$TMP/no-link"
RO_MODE_FILE="$TMP/ro-mode"; export RO_MODE_FILE
RO="$ROOT/hooks/ro-guard/ro-guard.sh"
BDP="$ROOT/hooks/block-destructive-platform/block-destructive-platform.sh"
CG="$ROOT/hooks/credential-guard/credential-guard.sh"
fail=0
ko() { echo "FAIL: $*"; fail=1; }

# The same Bash call in every format a guard can meet: $1 command
FORMATS="claude pascal camel-string camel-object camel-input"
mk() { # $1 format, $2 command
  case "$1" in
    claude)       jq -nc --arg c "$2" '{tool_name:"Bash", tool_input:{command:$c}}' ;;
    pascal)       jq -nc --arg c "$2" '{hook_event_name:"PreToolUse", tool_name:"Bash", tool_input:{command:$c}, cwd:"/tmp"}' ;;
    camel-string) jq -nc --arg c "$2" '{toolName:"bash", toolArgs:({command:$c} | tojson), cwd:"/tmp"}' ;;
    camel-object) jq -nc --arg c "$2" '{toolName:"bash", toolArgs:{command:$c}}' ;;
    camel-input)  jq -nc --arg c "$2" '{toolName:"bash", toolInput:{command:$c}}' ;;
  esac
}
rc_of() { # $1 hook, stdin: input -> exit code; stdout and stderr go to $TMP/out (a pipe runs this in a subshell)
  "$1" >"$TMP/out" 2>&1
}
shown() { cat "$TMP/out"; }
every() { # $1 hook, $2 expected rc, $3 command: in every format
  local f rc
  for f in $FORMATS; do
    mk "$f" "$3" | rc_of "$1"; rc=$?
    [ "$rc" = "$2" ] || ko "$(basename "$1" .sh) $f: expected exit $2, got $rc for: $3 ($(shown))"
  done
}

# --- block-destructive-platform: exit 2 and the reason on stderr, nothing on stdout, in every format
every "$BDP" 2 "kubectl delete pod x"
every "$BDP" 2 "terraform destroy"
every "$BDP" 0 "kubectl get pods"
every "$BDP" 0 "ls -l"
mk camel-string "kubectl delete pod x" | "$BDP" >"$TMP/stdout" 2>"$TMP/stderr"; rc=$?
[ "$rc" = 2 ] || ko "block-destructive-platform: exit $rc, not 2"
[ ! -s "$TMP/stdout" ] || ko "block-destructive-platform wrote on stdout: $(cat "$TMP/stdout")"
grep -q 'block-destructive-platform: blocked destructive platform command' "$TMP/stderr" || ko "block-destructive-platform: no reason on stderr"

# --- ro-guard
: > "$RO_MODE_FILE"; echo "test" > "$RO_MODE_FILE"
every "$RO" 2 "kubectl get pods"
every "$RO" 2 "ssh host uptime"
every "$RO" 0 "ls -l"
every "$RO" 0 "ro kubectl get pods"
rm -f "$RO_MODE_FILE"
every "$RO" 0 "kubectl get pods"                    # no mode: only the always-on checks
every "$RO" 2 "security-profile set strict"         # always on
# The working directory comes from cwd in both formats (a relative write inside a protected folder)
for f in claude camel-string; do
  case "$f" in
    claude)       jq -nc --arg d "$HOME/.config/infra-agent-harness" '{tool_name:"Bash", tool_input:{command:"echo x > f"}, cwd:$d}' ;;
    camel-string) jq -nc --arg d "$HOME/.config/infra-agent-harness" '{toolName:"bash", toolArgs:({command:"echo x > f"} | tojson), cwd:$d}' ;;
  esac | rc_of "$RO"; rc=$?
  [ "$rc" = 2 ] || ko "ro-guard $f: a write relative to cwd in a protected folder should block, got $rc ($(shown))"
done

# --- credential-guard: Bash, and Read/Grep with their Copilot names (view, grep) and argument names (path, file_path)
every "$CG" 2 "cat ~/.aws/credentials"
every "$CG" 2 "cat ~/.netrc"
every "$CG" 0 "ls -l"
every "$CG" 0 "ssh -i ~/.ssh/id_ed25519 host uptime"
CRED="$HOME/.aws/credentials"
tool_in() { # $1 form, $2 path
  case "$1" in
    claude-read)  jq -nc --arg p "$2" '{tool_name:"Read", tool_input:{file_path:$p}}' ;;
    claude-grep)  jq -nc --arg p "$2" '{tool_name:"Grep", tool_input:{path:$p, pattern:"x"}}' ;;
    view-string)  jq -nc --arg p "$2" '{toolName:"view", toolArgs:({path:$p} | tojson)}' ;;
    view-object)  jq -nc --arg p "$2" '{toolName:"view", toolArgs:{path:$p}}' ;;
    view-input)   jq -nc --arg p "$2" '{toolName:"view", toolInput:{file_path:$p}}' ;;
    grep-string)  jq -nc --arg p "$2" '{toolName:"grep", toolArgs:({path:$p, pattern:"x"} | tojson)}' ;;
    grep-object)  jq -nc --arg p "$2" '{toolName:"grep", toolArgs:{path:$p, pattern:"x"}}' ;;
  esac
}
for form in claude-read claude-grep view-string view-object view-input grep-string grep-object; do
  tool_in "$form" "$CRED" | rc_of "$CG"; rc=$?
  [ "$rc" = 2 ] || ko "credential-guard $form: a credential path should block, got $rc ($(shown))"
  tool_in "$form" "$TMP/notes.md" | rc_of "$CG"; rc=$?
  [ "$rc" = 0 ] || ko "credential-guard $form: a plain path should pass, got $rc ($(shown))"
done
# A path that is a link to a credential blocks through the Copilot name too
mkdir -p "$HOME/.aws"; : > "$CRED"; ln -s "$CRED" "$TMP/link-to-cred"
tool_in view-string "$TMP/link-to-cred" | rc_of "$CG"; rc=$?
[ "$rc" = 2 ] || ko "credential-guard view: a link to a credential should block, got $rc ($(shown))"

# --- Fail closed: a shell tool call in Copilot's format without a command the guard can read blocks, in every guard
for g in "$RO" "$BDP" "$CG"; do
  n="$(basename "$g" .sh)"
  for bad in \
    '{"toolName":"bash","toolArgs":"not json {"}' \
    '{"toolName":"bash","toolArgs":""}' \
    '{"toolName":"bash","toolArgs":"{}"}' \
    '{"toolName":"bash","toolArgs":{}}' \
    '{"toolName":"bash","toolArgs":{"cmd":"ls"}}' \
    '{"toolName":"bash","toolArgs":{"command":""}}' \
    '{"toolName":"bash"}' \
    '{"toolName":"bash","toolInput":{}}' \
    '{"toolName":"Bash","toolArgs":"nope"}'; do
    printf '%s' "$bad" | rc_of "$g"; rc=$?
    [ "$rc" = 2 ] || ko "$n: unreadable shell input should block, got $rc for $bad ($(shown))"
    case "$(shown)" in *"$n: unrecognised hook input"*) ;; *) ko "$n: does not say why for $bad: $(shown)" ;; esac
  done
  # ... but a tool that is not a shell does not need a command
  printf '%s' '{"toolName":"edit","toolArgs":"{\"path\":\"/tmp/x\"}"}' | rc_of "$g"; rc=$?
  [ "$rc" = 0 ] || ko "$n: a non-shell Copilot tool call should pass, got $rc ($(shown))"
done

# --- toolArgs that is a string but not JSON blocks for ANY tool; a view without a path blocks; a grep without one passes
for g in "$RO" "$BDP" "$CG"; do
  n="$(basename "$g" .sh)"
  for t in bash view grep edit create; do
    printf '%s' "{\"toolName\":\"$t\",\"toolArgs\":\"not json {\"}" | rc_of "$g"; rc=$?
    [ "$rc" = 2 ] || ko "$n: $t with toolArgs that is not JSON should block, got $rc ($(shown))"
    case "$(shown)" in *"$n: unrecognised hook input"*) ;; *) ko "$n: $t bad toolArgs does not say why: $(shown)" ;; esac
  done
  for ok in '{"toolName":"view","toolArgs":"{\"path\":\"/tmp/notes.md\"}"}' '{"toolName":"grep","toolArgs":"{\"pattern\":\"x\"}"}' \
            '{"toolName":"grep","toolArgs":{"pattern":"x"}}' '{"toolName":"grep","toolInput":{"pattern":"x"}}' '{"toolName":"edit","toolArgs":"null"}'; do
    printf '%s' "$ok" | rc_of "$g"; rc=$?
    [ "$rc" = 0 ] || ko "$n: $ok should pass, got $rc ($(shown))"
  done
  for bad in '{"toolName":"view","toolArgs":"{}"}' '{"toolName":"view","toolArgs":{}}' '{"toolName":"view","toolInput":{"path":""}}' '{"toolName":"view"}'; do
    printf '%s' "$bad" | rc_of "$g"; rc=$?
    [ "$rc" = 2 ] || ko "$n: a view without a path should block, got $rc for $bad ($(shown))"
  done
  # Claude's format is unchanged: a toolArgs string that is not JSON next to a tool_input is ignored, an empty path passes
  for ok in '{"tool_name":"Read","tool_input":{"file_path":""}}' '{"tool_name":"Read","tool_input":{}}' '{"tool_name":"Grep","tool_input":{"pattern":"x"}}' \
            '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/x"},"toolArgs":"not json {"}'; do
    printf '%s' "$ok" | rc_of "$g"; rc=$?
    [ "$rc" = 0 ] || ko "$n: Claude Code input $ok should pass as before, got $rc ($(shown))"
  done
done

# --- Claude Code input with an empty or missing command: unchanged, passes (there is nothing to look at)
for g in "$RO" "$BDP" "$CG"; do
  n="$(basename "$g" .sh)"
  for ok in \
    '{"tool_name":"Bash","tool_input":{"command":""}}' \
    '{"tool_name":"Bash","tool_input":{}}' \
    '{"tool_name":"Bash"}' \
    '{"tool_input":{"command":""}}' \
    '{}' \
    '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/x"}}'; do
    printf '%s' "$ok" | rc_of "$g"; rc=$?
    [ "$rc" = 0 ] || ko "$n: Claude Code input $ok should pass as before, got $rc ($(shown))"
  done
done

# --- Not JSON, or arguments of a type nobody sends: blocks (as before)
for g in "$RO" "$BDP" "$CG"; do
  n="$(basename "$g" .sh)"
  for bad in 'not json {' '{"tool_input":"ls"}' '{"toolName":"bash","toolArgs":"[1]"}' '{"toolName":"bash","toolArgs":"\"ls\""}'; do
    printf '%s' "$bad" | rc_of "$g"; rc=$?
    [ "$rc" = 2 ] || ko "$n: input $bad should block, got $rc ($(shown))"
  done
done

# --- The command with newlines, quotes and shell characters arrives whole (the values travel through eval)
nasty=$'kubectl get pods\n# it\'s "quoted" $(not run) `nor this` \\ end'
for f in $FORMATS; do
  mk "$f" "$nasty" | "$BDP" >/dev/null 2>&1; rc=$?
  [ "$rc" = 0 ] || ko "block-destructive-platform $f: a command with quotes and newlines should pass, got $rc"
done
marker="$TMP/should-not-exist"
mk camel-string "ls '; touch $marker; echo '" | "$BDP" >/dev/null 2>&1
mk camel-string "ls \$(touch $marker)" | "$CG" >/dev/null 2>&1
[ ! -e "$marker" ] || ko "a command in the hook input was run"

if [ "$fail" = 0 ]; then echo "input: all tests passed"; else echo "input: tests FAILED"; exit 1; fi
