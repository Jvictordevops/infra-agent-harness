#!/usr/bin/env bash
# Tests for the waiting marker "⇢ <who> (YYYY-MM-DD)" in ROADMAP task lines (bin/check-work warnings)
# and for conf_owner (bin/lib/conf.sh), in a throwaway repository. Touches nothing else.
# Checks are strings evaluated by check(): single quotes and variables used only there are intended.
# shellcheck disable=SC2016,SC2034
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source-path=SCRIPTDIR source=lib/portable.sh
. "$ROOT/tests/lib/portable.sh"   # grep_q
# shellcheck source-path=SCRIPTDIR source=../bin/lib/conf.sh
. "$ROOT/bin/lib/conf.sh"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
unset IAH_LANG IAH_REPO IAH_METHOD IAH_OWNER
export GIT_AUTHOR_NAME="Dana Doe" GIT_AUTHOR_EMAIL="dana@example.com"
export GIT_COMMITTER_NAME="Dana Doe" GIT_COMMITTER_EMAIL="dana@example.com"
export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=false GIT_CONFIG_KEY_1=core.hooksPath GIT_CONFIG_VALUE_1=/dev/null
fail=0
check() { if eval "$2"; then :; else echo "FAIL: $1"; fail=1; fi; }

R="$TMP/repo"; git init -q "$R"; mkdir -p "$R/contexts/acme"
(cd "$R" && "$ROOT/bin/new-work" acme prj demo --date 2030-01-02 >/dev/null 2>&1)
RF="$R/work/acme/2030-01-02.demo/ROADMAP/2030-01-02.md"
cw() { (cd "$R" && "$ROOT/bin/check-work" 2>&1); }   # output; the exit code is read separately
roadmap() { # $@ = task lines (no section header) -> current revision with only these lines under Carried
  { printf '# Roadmap\n\n## Carried\n\n'; printf '%s\n' "$@"; } > "$RF"
}
# warns <line>: the marker warning count for that single task line (stdout), exit code 0 expected
warns() { roadmap "$1"; cw | grep -c "^WARN .*ROADMAP.*line [0-9]*: task 1\.[0-9]*: "; }

check "waiting: valid marker, no date"      '[ "$(warns "- **1.1** Confirm the deploy. ⇢ backend")" = 0 ]'
check "waiting: valid marker with date"     '[ "$(warns "- **1.1** Apply to PRO. ⇢ alice (2030-03-14)")" = 0 ]'
check "waiting: executor word and brief"    '[ "$(warns "- **1.1** [~] Inventory. ⇢ executor → [brief](../RECORD/x.md)")" = 0 ]'
check "waiting: accented, digit, _ and -"   '[ "$(warns "- **1.1** Ask. ⇢ josé_2-ops (2030-12-31)")" = 0 ]'
check "waiting: no marker, no warning"      '[ "$(warns "- **1.1** Plain task. 2 lines → [r](x.md)")" = 0 ]'
check "waiting: leap day 2032-02-29 is valid" '[ "$(warns "- **1.1** T. ⇢ alice (2032-02-29)")" = 0 ]'
check "waiting: marker in a code span is text" '[ "$(warns "- **1.1** Define the \`⇢ <who>\` marker. Then \`⇢\` docs.")" = 0 ]'
check "waiting: real marker after a code span"   '[ "$(warns "- **1.1** Define \`⇢ <who>\`. ⇢ alice (Monday)")" = 1 ]'
check "waiting: 2000-02-29 is valid (400)"  '[ "$(warns "- **1.1** T. ⇢ alice (2000-02-29)")" = 0 ]'

roadmap "- **1.1** T. ⇢ → [brief](x.md)"
check "waiting: arrow instead of who"       'cw | grep_q "^WARN.*task 1.1: .⇢. must be followed by one <who>"'
roadmap "- **1.1** T. ⇢ al.ice"
check "waiting: punctuation in who"         'cw | grep_q "^WARN.*task 1.1: .⇢. must be followed by one <who>"'
roadmap "- **1.1** T. ⇢"
check "waiting: marker with nothing after"  'cw | grep_q "^WARN.*task 1.1: .⇢. must be followed by one <who>"'
roadmap "- **1.1** T. ⇢ alice (Monday)"
check "waiting: relative date warned"       'cw | grep_q "^WARN.*task 1.1: waiting date .(Monday). is not YYYY-MM-DD"'
roadmap "- **1.1** T. ⇢ alice (2030-3-4)"
check "waiting: short date warned"          'cw | grep_q "^WARN.*task 1.1: waiting date .(2030-3-4). is not YYYY-MM-DD"'
for d in 2031-02-29 2030-13-01 2030-04-31 2030-00-10 2030-01-00 2100-02-29; do
  roadmap "- **1.1** T. ⇢ alice ($d)"
  check "waiting: impossible date $d"       'cw | grep_q "^WARN.*task 1.1: waiting date .'"$d"'. is not a real calendar date"'
done
roadmap "- **1.1** T. ⇢ alice (2030-03-14) and ⇢ bob"
check "waiting: two markers warned"         'cw | grep_q "^WARN.*task 1.1: more than one .⇢. marker (2)"'
roadmap "- ~~**1.1** T. ⇢ alice~~ → [r](x.md)"
check "waiting: marker on struck task"      'cw | grep_q "^WARN.*task 1.1: .⇢. marker on a struck (done) task"'
roadmap "- ~~**1.1** T~~ → [r](x.md)"
check "waiting: struck without marker is silent" '! cw | grep_q "⇢"'

# warnings never fail the check
roadmap "- **1.1** a ⇢ → x" "- **1.2** b ⇢ alice (2031-02-29)" "- **1.3** c ⇢ a ⇢ b" "- ~~**1.4** d ⇢ alice~~"
check "waiting: bad markers give 4+ warnings" '[ "$(cw | grep -c "^WARN.*task 1\.[0-9]: ")" -ge 4 ]'
check "waiting: bad markers are never errors" '! cw | grep_q "^ERROR.*⇢"'
check "waiting: exit code 0 with bad markers" '(cd "$R" && "$ROOT/bin/check-work" >/dev/null 2>&1)'
check "waiting: method full does not make them errors" 'printf "method=full\n" > "$R/.harness.conf"; (cd "$R" && "$ROOT/bin/check-work" 2>&1 | grep_q "^ERROR.*⇢") && false || true'
rm -f "$R/.harness.conf"
roadmap "- **1.1** a ⇢ → x"
printf '\n## Dropped\n\n- ~~**1.9** x ⇢ alice~~ — y\n' >> "$RF"
check "waiting: other sections: struck marker warned" 'cw | grep_q "^WARN.*task 1.9: .⇢. marker on a struck"'

# --- conf_owner -----------------------------------------------------------------------
C="$TMP/conf"; mkdir -p "$C"
check "conf_owner: empty without .harness.conf" '[ -z "$(conf_owner "$C")" ]'
printf 'language=en\nowner=alice\n' > "$C/.harness.conf"
check "conf_owner: reads owner="              '[ "$(conf_owner "$C")" = alice ]'
check "conf_owner: IAH_OWNER overrides"       '[ "$(IAH_OWNER=bob conf_owner "$C")" = bob ]'
printf 'owner = josé-2 # me\n' > "$C/.harness.conf"
check "conf_owner: spaces and comment"        '[ "$(conf_owner "$C")" = "josé-2" ]'
printf 'language=en\n' > "$C/.harness.conf"
check "conf_owner: key missing -> empty"      '[ -z "$(conf_owner "$C")" ]'

if [ "$fail" = 0 ]; then echo "waiting: all tests passed"; else echo "waiting: tests FAILED"; exit 1; fi
