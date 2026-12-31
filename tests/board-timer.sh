#!/usr/bin/env bash
# Tests for bin/board-timer, with fake systemctl, launchctl and uname, in a throwaway HOME.
# Checks are strings evaluated by check(): single quotes and variables used only there are intended.
# shellcheck disable=SC2016,SC2034,SC2317
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
unset SSH_AUTH_SOCK IAH_REPO XDG_CONFIG_HOME XDG_STATE_HOME GH_CONFIG_DIR IAH_STABLE_LINK
export HOME="$TMP/home dir" FAKE="$TMP/fake"   # the real units are never touched
mkdir -p "$HOME" "$FAKE/bin"
fail=0
check() { if eval "$2"; then :; else echo "FAIL: $1"; fail=1; fi; }
mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }

printf '#!/bin/sh\necho "${FAKE_UNAME:-Linux}"\n' > "$FAKE/bin/uname"
cat > "$FAKE/bin/systemctl" <<'S'
#!/bin/sh
echo "$*" >> "$FAKE/systemctl.log"
case "$2" in
  show-environment) [ ! -e "$FAKE/no-session" ] ;;
  restart) : > "$FAKE/active" ;;
  disable) rm -f "$FAKE/active" ;;
  is-active) [ -e "$FAKE/active" ] ;;
esac
S
cat > "$FAKE/bin/launchctl" <<'L'
#!/bin/sh
echo "$*" >> "$FAKE/launchctl.log"
case "$1" in
  bootstrap) : > "$FAKE/loaded" ;;
  bootout) rm -f "$FAKE/loaded" ;;
  print) [ -e "$FAKE/loaded" ] ;;
esac
L
chmod +x "$FAKE"/bin/*
export PATH="$FAKE/bin:$PATH"

R="$TMP/works repo 100%"; git init -q "$R"; printf 'board=auto\n' > "$R/.harness.conf"
T() { IAH_REPO="$R" "$ROOT/bin/board-timer" "$@"; }
# a file, not a pipe: grep -q leaves early and pipefail would see the broken pipe
has() { T status > "$TMP/status"; grep -q "$1" "$TMP/status"; }
U="$HOME/.config/systemd/user"; S="$U/infra-agent-harness-board.service"; M="$U/infra-agent-harness-board.timer"

for bad in "" "on 0" "on 61" "on x" "on 100" "off now" "nope"; do
  # shellcheck disable=SC2086
  T $bad >/dev/null 2>&1; check "bad usage '$bad': exit 2" '[ $? = 2 ]'
done
check "bad usage writes nothing" '[ ! -e "$U" ]'
check "status before on" 'has "^board-timer: off" && has "last GitHub read: never"'

# --- systemd --------------------------------------------------------------------------------------
out="$(T on)"; rc=$?
check "on: exit 0, default 5 min" '[ "$rc" = 0 ] && grep -q "^OnUnitActiveSec=5min$" "$M"'
check "on: no note with board=auto" '! printf %s "$out" | grep -q note'
check "on: oneshot, nice 10, detached build survives" 'grep -q "^Type=oneshot$" "$S" && grep -q "^Nice=10$" "$S" && grep -q "^KillMode=process$" "$S"'
check "on: github first (failure ignored), then the page; quoted paths" 'grep -qxF "ExecStart=-\"$ROOT/bin/board-github\" --quiet" "$S" && grep -qxF "ExecStart=\"$ROOT/bin/board-auto\" --light" "$S" && [ "$(grep -n board-github "$S" | cut -d: -f1)" -lt "$(grep -n board-auto\" "$S" | cut -d: -f1)" ]'
check "on: repository with spaces, % doubled" 'grep -qxF "Environment=\"IAH_REPO=$TMP/works repo 100%%\"" "$S"'
check "on: no ssh agent, no variable" '! grep -q SSH_AUTH_SOCK "$S"'
SSH_AUTH_SOCK=/tmp/ssh-x/agent.1 T on >/dev/null; check "on: the ssh agent of one session is left out" '! grep -q SSH_AUTH_SOCK "$S"'
check "on: enables the timer" 'grep -q "^--user enable infra-agent-harness-board.timer" "$FAKE/systemctl.log" && grep -q "^--user restart" "$FAKE/systemctl.log"'
mkdir -p "$HOME/.local/state/infra-agent-harness/board/github"
echo '{"at":"2030-01-02T03:04:05Z"}' > "$HOME/.local/state/infra-agent-harness/board/github/alice.json"
echo '{"at":"2030-01-01T00:00:00Z"}' > "$HOME/.local/state/infra-agent-harness/board/github/bob.json"
check "status on, interval, last read" 'has "^board-timer: on, every 5 min$" && has "2030-01-02T03:04:05Z"'
T on 08 >/dev/null; check "on 08: 8 minutes" 'grep -q "^OnUnitActiveSec=8min$" "$M"'

# the stable link is used when it has the commands
L="$HOME/.local/share/infra-agent-harness"; mkdir -p "$L"; ln -s "$ROOT" "$L/current"
T on 10 >/dev/null
check "stable link used" 'grep -qF "ExecStart=\"$L/current/bin/board-auto\"" "$S"'
rm "$L/current"

: > "$U/other.timer"
T off >/dev/null; rc=$?
check "off: own files gone, others kept" '[ "$rc" = 0 ] && [ ! -e "$S" ] && [ ! -e "$M" ] && [ -e "$U/other.timer" ]'
check "off: disabled" 'grep -q "^--user disable --now infra-agent-harness-board.timer" "$FAKE/systemctl.log"'
check "status after off" 'has "^board-timer: off"'
XDG_CONFIG_HOME="$TMP/xdg" T on >/dev/null
check "XDG_CONFIG_HOME honoured" '[ -f "$TMP/xdg/systemd/user/infra-agent-harness-board.timer" ] && [ ! -e "$M" ]'
printf 'owner=alice\n' > "$R/.harness.conf"
check "note without board=auto" 'T on | grep -q "board=auto"'
T off >/dev/null

# --- the news, apart ---------------------------------------------------------------------------------
NS="$U/infra-agent-harness-board-news.service"; NM="$U/infra-agent-harness-board-news.timer"; J="$HOME/.local/state/infra-agent-harness/board/news.json"
T news on 5 >/dev/null 2>&1; check "news: no minutes, exit 2" '[ $? = 2 ] && [ ! -e "$NM" ]'
printf 'board=auto\n' > "$R/.harness.conf"; T on >/dev/null; out="$(T news on)"
check "news on: its own files, once a day and what was missed" 'grep -qx "OnCalendar=\*-\*-\* 09:00:00" "$NM" && grep -qx "Persistent=true" "$NM" && [ -e "$M" ]'
check "news on: only when due (failure ignored), then the page" 'grep -qxF "ExecStart=-\"$ROOT/bin/board-news\" --due --quiet" "$NS" && grep -qxF "ExecStart=\"$ROOT/bin/board-auto\" --light" "$NS"'
check "news on: a note without board_news" 'printf %s "$out" | grep -q "board_news="'
check "news on: finds the tools of the user" 'grep "PATH=" "$NS" | grep -qF "$HOME/.local/bin"'
T news status > "$TMP/ns"; check "news status: never" 'grep -q "^board-timer news: on" "$TMP/ns" && grep -q "last search: never" "$TMP/ns"'
echo '{"at":"2030-01-02T03:04:05Z","ok":false,"error":"no source answered"}' > "$J"
T news status > "$TMP/ns"; check "news status: the last search and its failure" 'grep -qF "last search: 2030-01-02T03:04:05Z (the last try failed: no source answered)" "$TMP/ns"'
T news off >/dev/null; check "news off: its files only" '[ ! -e "$NM" ] && [ ! -e "$NS" ] && [ -e "$M" ]'
T off >/dev/null; rm -f "$J"

# --- macOS ----------------------------------------------------------------------------------------
P="$HOME/Library/LaunchAgents/dev.infra-agent-harness.board.plist"
export FAKE_UNAME=Darwin
T on 7 >/dev/null; rc=$?
check "mac on: plist, interval in seconds" '[ "$rc" = 0 ] && grep -q "<key>StartInterval</key><integer>420</integer>" "$P"'
check "mac on: the page only, no check-work" 'grep -qF "exec \"\$2\" --light" "$P" || grep -qF "exec &quot;\$2&quot; --light" "$P"'
check "mac on: paths as arguments, repository escaped, group kept" 'grep -qF "<string>$ROOT/bin/board-github</string>" "$P" && grep -qF "<key>IAH_REPO</key><string>$TMP/works repo 100%</string>" "$P" && grep -q AbandonProcessGroup "$P"'
check "mac on: loaded" 'grep -q "^bootstrap gui/" "$FAKE/launchctl.log"'
check "mac status" 'has "^board-timer: on, every 7 min$"'
T news on >/dev/null
N="$HOME/Library/LaunchAgents/dev.infra-agent-harness.board.news.plist"
check "mac news: each day at 9 and at login, only when due" 'grep -q "<key>Hour</key><integer>9</integer>" "$N" && grep -q "RunAtLoad" "$N" && grep -qF -- "--due --quiet" "$N" && grep -qF "<string>$ROOT/bin/board-news</string>" "$N" && [ -e "$P" ]'
T news off >/dev/null; check "mac news off" '[ ! -e "$N" ] && [ -e "$P" ]'
T off >/dev/null
check "mac off" '[ ! -e "$P" ] && has "^board-timer: off"'

# --- not supported --------------------------------------------------------------------------------
export FAKE_UNAME=FreeBSD
out="$(T on 2>&1)"; rc=$?
check "other system: exit 1, says so" '[ "$rc" = 1 ] && printf %s "$out" | grep -q "not supported"'
export FAKE_UNAME=Linux; : > "$FAKE/no-session"
T on >/dev/null 2>&1; rc=$?
check "linux without a user session: exit 1, writes nothing" '[ "$rc" = 1 ] && [ ! -e "$M" ]'

[ "$fail" = 0 ] && echo "board-timer: all tests passed"
exit "$fail"
