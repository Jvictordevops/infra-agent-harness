#!/usr/bin/env bash
# Tests for bin/plan-notice (the line after a commit that left the plan of a work untouched) and its call from
# bin/hooks/post-commit, in throwaway repositories.
# Checks are strings evaluated by check(): single quotes and variables used only there are intended.
# shellcheck disable=SC2016,SC2034
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
unset IAH_LANG IAH_REPO IAH_METHOD
export HOME="$TMP/home" XDG_STATE_HOME="$TMP/state" XDG_CONFIG_HOME="$TMP/config"; mkdir -p "$HOME"   # never the real ones
export GIT_AUTHOR_NAME="Dana Doe" GIT_AUTHOR_EMAIL="dana@example.com"
export GIT_COMMITTER_NAME="Dana Doe" GIT_COMMITTER_EMAIL="dana@example.com"
export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=false GIT_CONFIG_KEY_1=init.defaultBranch GIT_CONFIG_VALUE_1=main
fail=0
check() { if eval "$2"; then :; else echo "FAIL: $1"; fail=1; fi; }

R="$TMP/repo"; git init -q "$R"; mkdir -p "$R/contexts/acme"
A=work/acme/2030-01-01.alpha; B=work/acme/2030-01-01.beta
for w in "$R/$A" "$R/$B"; do
  mkdir -p "$w/RECORD" "$w/ROADMAP" "$w/evidence" "$w/.tmp"
  printf -- '---\nstatus: active\n---\n# W\n' > "$w/README.md"
  printf 'old\n' > "$w/ROADMAP/2030-01-01.md"; printf 'current\n' > "$w/ROADMAP/2030-01-05.md"
done
printf 'plan_notice=on\n' > "$R/.harness.conf"
git -C "$R" add -A && git -C "$R" commit -qm init

n=0
touch_() { local f; for f in "$@"; do n=$((n + 1)); mkdir -p "$(dirname "$R/$f")"; echo "$n" >> "$R/$f"; git -C "$R" add -f "$f"; done; }
ci() { touch_ "$@"; git -C "$R" commit -qm "c$n"; }
PN() { (cd "$R" && { "$ROOT/bin/plan-notice" >/dev/null; } 2>&1); }

ci "$A/RECORD/one.md"
out="$(PN)"; rc=$?
check "a record alone: one line with the work" '[ "$rc" = 0 ] && [ "$out" = "plan not updated in $A: if the state of a task changed, update its ROADMAP or README." ]'
check "nothing on stdout" '[ -z "$(cd "$R" && "$ROOT/bin/plan-notice" 2>/dev/null)" ]'
ci "$A/RECORD/two.md" "$B/scripts/x.sh" "$B/LESSONS.md"
check "one line per work" '[ "$(PN | wc -l | tr -d " ")" = 2 ] && PN | grep -q "$B"'
ci "$A/RECORD/three.md" "$A/README.md"
check "with the README: silent" '[ -z "$(PN)" ]'
ci "$A/RECORD/four.md" "$A/ROADMAP/2030-01-05.md"
check "with the current ROADMAP: silent" '[ -z "$(PN)" ]'
ci "$A/ROADMAP/2030-01-01.md"
check "an older ROADMAP revision is not the plan" '[ -n "$(PN)" ]'
ci "$A/evidence/raw.txt" "$A/.tmp/scratch" other.txt
check "only evidence/, .tmp/ or files outside works: silent" '[ -z "$(PN)" ]'
printf -- '---\nstatus: closed\n---\n# W\n' > "$R/$B/README.md"; git -C "$R" commit -qam closed; ci "$B/RECORD/five.md"
check "a closed work: silent" '[ -z "$(PN)" ]'

ci "$A/RECORD/six.md"
printf 'plan_notice=off\nboard=auto\n' > "$R/.harness.conf"; check "plan_notice=off wins over board=auto" '[ -z "$(PN)" ]'
printf 'board=auto\n' > "$R/.harness.conf";                  check "board=auto turns it on" '[ -n "$(PN)" ]'
: > "$R/.harness.conf";                                       check "neither: silent" '[ -z "$(PN)" ]'
printf 'plan_notice=on\nlanguage=es\n' > "$R/.harness.conf"
check "the text follows the repository language" 'PN | grep -q "^plan sin tocar en $A: "'
printf 'plan_notice=on\n' > "$R/.harness.conf"

# --- through the hook: never fails the commit; merge, rebase and cherry-pick are silent
git -C "$R" add -A; git -C "$R" commit -q --allow-empty -m conf
HOOKS="$TMP/hooks"; mkdir -p "$HOOKS"; ln -s "$ROOT/bin/hooks/post-commit" "$HOOKS/post-commit"
git -C "$R" config core.hooksPath "$HOOKS"
touch_ "$A/RECORD/seven.md"; out="$(git -C "$R" commit -qm seven 2>&1)"; rc=$?
check "hook post-commit: the line, and the commit goes through" '[ "$rc" = 0 ] && grep -q "plan not updated in $A" <<<"$out"'
git -C "$R" checkout -qb side; out="$(touch_ "$A/RECORD/side.md"; git -C "$R" commit -qm side 2>&1)"
git -C "$R" checkout -q main; touch_ "$B/.tmp/main"; git -C "$R" commit -qm main >/dev/null 2>&1
out="$(git -C "$R" merge --no-ff --no-commit side 2>&1; git -C "$R" commit -qm merge 2>&1)"
check "a merge commit: silent" '! grep -q "plan not updated" <<<"$out" && git -C "$R" rev-parse -q --verify HEAD^2 >/dev/null'
git -C "$R" checkout -qb pick HEAD~1; touch_ "$A/RECORD/picked.md"; git -C "$R" commit -qm picked >/dev/null 2>&1
git -C "$R" checkout -q main
out="$(git -C "$R" cherry-pick pick 2>&1)"
check "a cherry-pick: silent" '! grep -q "plan not updated" <<<"$out" && [ -f "$R/$A/RECORD/picked.md" ]'
git -C "$R" checkout -q pick; out="$(git -C "$R" rebase main 2>&1)"; git -C "$R" checkout -q main
git -C "$R" checkout -qb re main; touch_ "$A/RECORD/re.md"; git -C "$R" commit -qm re >/dev/null 2>&1
git -C "$R" checkout -q main; touch_ other.txt; git -C "$R" commit -qm other >/dev/null 2>&1; git -C "$R" checkout -q re
out="$(git -C "$R" rebase --force-rebase main 2>&1)"
check "a rebase: silent" '! grep -q "plan not updated" <<<"$out"'
ci_out="$(touch_ "$A/RECORD/after.md"; git -C "$R" commit -qm after 2>&1)"
check "an ordinary commit after them says it again" 'grep -q "plan not updated" <<<"$ci_out"'
mkdir -p "$R/.git/rebase-merge"
check "during a rebase: silent" '[ -z "$(PN)" ]'
rmdir "$R/.git/rebase-merge"
check "outside a repository: silent and fine" '[ -z "$(cd "$TMP" && "$ROOT/bin/plan-notice" 2>&1)" ] && (cd "$TMP" && "$ROOT/bin/plan-notice")'

if [ "$fail" = 0 ]; then echo "plan-notice: all tests passed"; else echo "plan-notice: tests FAILED"; exit 1; fi
