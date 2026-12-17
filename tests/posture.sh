#!/usr/bin/env bash
# Tests for bin/posture (the summary of this machine for the board). Fake HOME, made-up decision log, nothing real is read.
# Checks are strings evaluated by check(): single quotes and variables used only there are intended.
# shellcheck disable=SC2016,SC2034
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
fail=0
check() { if eval "$2"; then :; else echo "FAIL: $1"; fail=1; fi; }
mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }

mkdir -p "$TMP/home/.claude"
export HOME="$TMP/home" XDG_STATE_HOME="$TMP/state" IAH_MACHINE="host-a.lan" IAH_TODAY=2030-02-01 RO_MODE_FILE="$TMP/ro-mode" IAH_NO_FETCH=1
unset RO_PROFILES RO_CONTEXTS IAH_REPO IAH_HOOK_LOG
for v in $(compgen -e); do case "$v" in *_TOKEN|*_SECRET|*_PASSWORD|AWS_*|AZURE_*|GOOGLE_APPLICATION_CREDENTIALS|KUBECONFIG) unset "$v" ;; esac; done
P="$ROOT/bin/posture"; PD="$XDG_STATE_HOME/infra-agent-harness/posture"; F="$PD/host-a-lan.json"

check "machine: the name is cut to letters, digits, - and _" '[ "$("$P" machine)" = "host-a-lan" ] && [ "$("$P" dir)" = "$PD" ]'
"$P" build >/dev/null 2>&1; rc=$?
check "build without a decision log: ok, blocks null" '[ "$rc" = 0 ] && [ "$(jq -r ".blocks|tostring" "$F")" = null ]'
check "build: directory 700, file 600, no temp files left" '[ "$(mode "$PD")" = 700 ] && [ "$(mode "$F")" = 600 ] && [ "$(find "$PD" -mindepth 1 | wc -l | tr -d " ")" = 1 ]'
check "build: schema, machine, platform, harness and doctor counts" 'jq -e ".schema == 1 and .machine == \"host-a-lan\" and (.platform | test(\"^(wsl|macos|linux)$\")) and (.harness | has(\"version\")) and .ro_mode == false and (.doctor.ok + .doctor.warn + .doctor.fail) > 0" "$F" >/dev/null'
check "build: only warnings and failures are listed, as many as the counts say" 'jq -e "(.doctor.issues | length) == (.doctor.warn + .doctor.fail)" "$F" >/dev/null'
: > "$TMP/ro-mode"
"$P" build >/dev/null 2>&1
check "build: read-only mode on is reported" '[ "$(jq -r .ro_mode "$F")" = true ]'

LOG="$TMP/hook.jsonl"
{
  for i in 1 2 3 4 5 6 7; do printf '{"ts":"2030-01-31T1%s:00:00Z","hook":"ro-guard","decision":"block","reason":"'"'"'ssh'"'"' outside bin/ro.","command":"ssh secret-host-%s","cwd":"/home/alice/work/acme"}\n' "$i" "$i"; done
  printf '{"ts":"2030-01-30T09:00:00Z","hook":"credential-guard","decision":"block","reason":"credential ~/.ssh/id_rsa: given to '"'"'awk'"'"'","command":"awk 1 f","cwd":"/home/alice/work/acme"}\n'
  printf '{"ts":"2030-01-30T09:01:00Z","hook":"credential-guard","decision":"block","reason":"credential **/*.key: given to '"'"'cat'"'"'","command":"cat tls.key","cwd":"/tmp/x"}\n'
  printf 'not json\n'
} > "$LOG"
IAH_HOOK_LOG="$LOG" "$P" build >/dev/null 2>&1
check "blocks: counts of the window, split real and development" '[ "$(jq -r ".blocks|[.window_days,.from,.to,.total,.real,.dev]|join(\",\")" "$F")" = "30,2030-01-03,2030-02-01,9,8,1" ]'
check "blocks: friction reasons and probable false positives are counted, by guard" '[ "$(jq -r ".blocks|[.friction,.false_positive]|join(\",\")" "$F")" = "1,1" ] && [ "$(jq -r ".blocks.by_guard|map(.guard+\":\"+(.real|tostring)+\"/\"+(.dev|tostring))|join(\",\")" "$F")" = "ro-guard:7/0,credential-guard:1/1" ]'
check "blocks: no command, no reason, no path in the file" '! grep -qE "secret-host|id_rsa|tls.key|awk|outside" "$F"'
check "build: an existing file is replaced" '[ "$(jq -r .blocks.total "$F")" = 9 ]'

# normalize: known fields only, anything else is not a summary
good="$(jq -c . "$F")"
check "normalize: its own output goes through unchanged" '[ "$(printf "%s" "$good" | "$P" normalize)" = "$good" ]'
# The jq programs with {a,b} live in variables: bash 3.2 brace-expands them inside the eval'd checks below.
JQ_DROP='.token="SECRET-TOKEN" | .doctor.issues += [{id:"x",level:"warn",message:"m",command:"SECRET-CMD"}]'
JQ_CUT='.machine="a\u0001b" | .doctor.issues=[{id:"x",level:"warn",message:("m" * 400)}]'
JQ_LEVELS='.doctor.issues=[{id:"a",level:"ok",message:"m"},{id:"b",level:"fail",message:"m"}]'
check "normalize: unknown fields are dropped (a token, a command in an issue)" 'out="$(jq -c "$JQ_DROP" "$F" | "$P" normalize)"; ! grep -q SECRET <<<"$out" && jq -e ".doctor.issues | map(.id) | index(\"x\") != null" <<<"$out" >/dev/null'
check "normalize: control characters and long text are cut" '[ "$(jq -c "$JQ_CUT" "$F" | "$P" normalize | jq -r "[.machine, (.doctor.issues[0].message|length)]|join(\",\")")" = "a b,300" ]'
check "normalize: other schema, no machine, no date, not JSON: refused" '! echo "{\"schema\":2}" | "$P" normalize 2>/dev/null && ! echo "{\"schema\":1,\"generated_at\":\"2030-01-01T00:00:00Z\"}" | "$P" normalize 2>/dev/null && ! echo "{\"schema\":1,\"machine\":\"m\"}" | "$P" normalize 2>/dev/null && ! echo "garbage" | "$P" normalize 2>/dev/null'
check "normalize: levels other than warn and fail are not issues" '[ "$(jq -c "$JQ_LEVELS" "$F" | "$P" normalize | jq -r ".doctor.issues|map(.id)|join(\",\")")" = b ]'

check "usage: unknown command exits 2" '"$P" nope >/dev/null 2>&1; [ $? = 2 ]'
if [ "$fail" = 0 ]; then echo "posture: ok"; else echo "posture: FAILED"; exit 1; fi
