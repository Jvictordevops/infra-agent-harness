#!/usr/bin/env bash
# Tests for bin/board-auto (background rebuild of the dashboard from the git hooks), in a throwaway repository.
# Checks are strings evaluated by check(): single quotes and variables used only there are intended.
# shellcheck disable=SC2016,SC2034,SC2317,SC2119,SC2120
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
unset IAH_LANG IAH_REPO IAH_METHOD IAH_OWNER IAH_TODAY
export GIT_AUTHOR_NAME="Dana Doe" GIT_AUTHOR_EMAIL="dana@example.com"
export GIT_COMMITTER_NAME="Dana Doe" GIT_COMMITTER_EMAIL="dana@example.com"
export XDG_STATE_HOME="$TMP/state"   # the real state is never touched
ST="$XDG_STATE_HOME/infra-agent-harness/board"
fail=0
check() { if eval "$2"; then :; else echo "FAIL: $1"; fail=1; fi; }
# wait_log: wait (up to 90 s) until the last run is logged as finished and no runner holds the lock
wait_log() { local i=0; while [ "$i" -lt 180 ]; do [ -s "$ST/auto.log" ] && grep -q '^board-auto: .* exit ' "$ST/auto.log" && [ ! -d "$ST/auto.lock" ] && return 0; sleep 0.5; i=$((i + 1)); done; return 1; }
mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }

R="$TMP/repo"; git init -q "$R"; git -C "$R" config commit.gpgsign false; mkdir -p "$R/contexts/acme"
printf 'owner=alice\n' > "$R/.harness.conf"
(cd "$R" && "$ROOT/bin/new-work" acme prj demo --date 2030-01-02 --title "Demo work" >/dev/null)
git -C "$R" add -A && git -C "$R" -c core.hooksPath=/dev/null commit -q -m "Start the demo work"
auto() { (cd "$R" && "$ROOT/bin/board-auto" "$@"); }

# off unless board=auto
auto; rc=$?
check "off: exits 0" '[ "$rc" = 0 ]'
check "off: builds nothing" '[ ! -e "$ST" ]'

printf 'owner=alice\nboard=auto\n' > "$R/.harness.conf"
start=$SECONDS; auto; rc=$?; took=$((SECONDS - start))
check "on: returns at once (exit 0, under 3 s)" '[ "$rc" = 0 ] && [ "$took" -lt 3 ]'
check "on: the background run finishes" 'wait_log'
check "on: log says exit 0" 'grep -q "exit 0$" "$ST/auto.log"'
check "on: page and stored review written, 600" '[ "$(mode "$ST/index.html")" = 600 ] && [ "$(mode "$ST/check.json")" = 600 ] && [ "$(mode "$ST/auto.log")" = 600 ]'
check "on: the review is of this repo" '[ "$(jq -r .repo_root "$ST/check.json")" = "$(cd "$R" && pwd -P)" ]'

# the posture summary of this machine is refreshed before the page (local file; no module, no network)
PM="$("$ROOT/bin/posture" machine)"
check "posture: the summary of this machine is written, 600, and the page build still ends in exit 0" '[ "$(jq -r .schema "$XDG_STATE_HOME/infra-agent-harness/posture/$PM.json")" = 1 ] && [ "$(mode "$XDG_STATE_HOME/infra-agent-harness/posture/$PM.json")" = 600 ]'
# with the evidence module on and no store client configured: pending, said in the log, never a failure
printf 'owner=alice\nboard=auto\nmodules=evidence\n' > "$R/.harness.conf"
rm -f "$ST/auto.log"; EVIDENCE_CLIENT_CONF="$TMP/no-client" auto
check "posture: evidence module without a client: logged as pending, page still built (exit 0)" 'wait_log && grep -q "posture pending" "$ST/auto.log" && grep -q "exit 0$" "$ST/auto.log"'
printf 'owner=alice\nboard=auto\n' > "$R/.harness.conf"

# --light (the timer): the page again with the stored review; no check-work, no posture
had="$(cat "$ST/check.json")"; rm -f "$ST/auto.log" "$ST/index.html" "$XDG_STATE_HOME/infra-agent-harness/posture/$PM.json"
auto --light
check "light: page built" 'wait_log && grep -q "exit 0$" "$ST/auto.log" && grep -q " light$" "$ST/auto.log" && [ -s "$ST/index.html" ]'
check "light: the review is kept as it was, no posture" '[ "$(cat "$ST/check.json")" = "$had" ] && [ ! -e "$XDG_STATE_HOME/infra-agent-harness/posture/$PM.json" ]'
rm -f "$ST/auto.log" "$ST/check.json"; auto --light
check "light: without a review yet, a full run" 'wait_log && ! grep -q " light$" "$ST/auto.log" && [ -s "$ST/check.json" ]'
# a commit that finds a light run going gets its full run
rm -f "$ST/auto.log"; printf 'light\nfull\nlight\n' > "$ST/auto.again"; auto --light
check "light: a full run asked meanwhile wins" 'wait_log && ! grep -q " light$" "$ST/auto.log" && [ ! -e "$ST/auto.again" ]'

# git's per-hook environment does not leak into the run
rm -f "$ST/auto.log" "$ST/check.json"
(cd "$R" && GIT_DIR=/nonexistent GIT_INDEX_FILE=/nonexistent/index "$ROOT/bin/board-auto")
check "git env: run still finishes with exit 0" 'wait_log && grep -q "exit 0$" "$ST/auto.log" && [ -s "$ST/check.json" ]'

# busy: a live runner holds the lock -> no second run, one more run asked
rm -f "$ST/auto.log"; mkdir "$ST/auto.lock"; printf '%s\n' "$$" > "$ST/auto.lock/pid"
auto
check "busy: asks for one more run, a full one" '[ "$(cat "$ST/auto.again")" = full ]'
auto --light; check "busy: a light one is added to it, never in its place" '[ "$(tr "\n" " " < "$ST/auto.again")" = "full light " ]'
sleep 1
check "busy: starts no second run" '[ ! -e "$ST/auto.log" ]'
rm -rf "$ST/auto.lock" "$ST/auto.again"

# stale lock: its runner is gone -> taken back
# let it end by itself: killing a child just forked can run this script's EXIT trap in it, which removes $TMP
sleep 0 & dead=$!; wait "$dead" 2>/dev/null
mkdir "$ST/auto.lock"; printf '%s\n' "$dead" > "$ST/auto.lock/pid"
auto
check "stale lock: taken back and run" 'wait_log && grep -q "exit 0$" "$ST/auto.log"'

# from the real hooks: a commit and a fast-forward pull each rebuild
H="$TMP/hooks"; mkdir -p "$H"
for h in post-commit post-merge post-rewrite; do ln -s "$ROOT/bin/hooks/$h" "$H/$h"; done
rm -f "$ST/auto.log"
printf '\nA note.\n' >> "$R/work/acme/2030-01-02.demo/README.md"
git -C "$R" -c core.hooksPath="$H" commit -q -am "Add a note" >/dev/null 2>&1
check "hook post-commit: rebuilds" 'wait_log && grep -q "exit 0$" "$ST/auto.log"'
C="$TMP/clone"; git clone -q "$R" "$C" 2>/dev/null; git -C "$C" config commit.gpgsign false
printf '\nAnother note.\n' >> "$R/work/acme/2030-01-02.demo/README.md"
git -C "$R" -c core.hooksPath=/dev/null commit -q -am "Add another note"
rm -f "$ST/auto.log"
mkdir -p "$TMP/home"   # post-merge also runs link-harness: keep it away from the real home
(cd "$C" && HOME="$TMP/home" IAH_REPO="$C" git -c core.hooksPath="$H" pull -q --ff-only >/dev/null 2>&1)
check "hook post-merge: rebuilds the clone" 'wait_log && grep -q "exit 0$" "$ST/auto.log" && grep -q "($C)" "$ST/auto.log"'

[ "$fail" = 0 ] && echo "board-auto: all tests passed"
exit "$fail"
