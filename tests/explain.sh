#!/usr/bin/env bash
# Tests for explained tasks in the ROADMAP ("  - Why:", "  - Steps:", "  - Done when:" under a task line):
# check-work warnings and the lines that other tools read. Throwaway repository; touches nothing else.
# Checks are strings evaluated by check(): single quotes and variables used only there are intended.
# shellcheck disable=SC2016,SC2034
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source-path=SCRIPTDIR source=lib/portable.sh
. "$ROOT/tests/lib/portable.sh"   # grep_q, sed_i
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
W="$R/work/acme/2030-01-02.demo"
RF="$W/ROADMAP/2030-01-02.md"
cw() { (cd "$R" && "$ROOT/bin/check-work" 2>&1); }
explain_warns() { cw | grep -c 'its explanation lacks'; }
roadmap() { { printf '# Roadmap\n\n## Carried\n\n'; cat; } > "$RF"; }

# a new work: tasks born explained, no warnings at all
check "new work: template passes check-work without warnings" '[ "$(cw | grep -c "^WARN")" = 0 ] && cw >/dev/null'
check "new work: template carries the three labels" 'grep_q "^  - Why:" "$RF" && grep_q "^  - Steps:" "$RF" && grep_q "^  - Done when:" "$RF"'
# README Next steps = 1.1 and 1.2; 1.1 has an owner; 1.3 is in progress; 1.5 is plain
sed_i 's/^- \*\*1.1\*\* TODO$/- **1.1** One\n- **1.2** Two/' "$W/README.md"
roadmap <<'RM'
- **1.1** First task. ⇢ bob
  - Why: so that the mail reaches the new box.
  - Steps:
    1. Tell the backend team.
    2. Run `bash scripts/switch.sh status`.
  - Done when: the test mail shows up in the box.
- **1.2** Second task.
  - Why: because.
  - Steps: do it.
  - Done when: done.
- **1.3** [~] Third task.
  - Why: because.
  - Steps: do it.
  - Done when: done.
- **1.5** Plain task, not in progress, nobody waits.
RM
check "complete explanations: no explanation warning" '[ "$(explain_warns)" = 0 ]'
check "complete explanations: check-work exits 0" 'cw >/dev/null'

roadmap <<'RM'
- **1.1** First task. ⇢ bob
  - Steps: do it.
  - Done when: done.
- **1.2** Second task.
  - Why: because.
- **1.3** [~] Third task.
  - Why: because.
  - Steps: do it.
  - Done when: done.
- **1.5** Plain task.
RM
check "missing Why on a task with an owner warns"       'cw | grep_q "^WARN.*task 1.1 .*lacks: Why$"'
check "missing Steps and Done when on Next steps warns" 'cw | grep_q "^WARN.*task 1.2 .*lacks: Steps, Done when$"'
check "an explained task in progress does not warn"     '! cw | grep_q "task 1.3 .*lacks"'
check "a plain task outside Next steps does not warn"   '! cw | grep_q "task 1.5 .*lacks"'
check "the explanation warning is only a warning"       'cw >/dev/null'

roadmap <<'RM'
- ~~**1.1** Struck task~~ → [r](../RECORD/x.md)
  - Why: it was done.
- **1.2** Second task.
RM
check "struck task keeps its lines; 1.2 still warns"    'cw | grep_q "task 1.2 .*lacks: Why, Steps, Done when"'

# a work that was never resumed (no explanation anywhere) stays quiet
roadmap <<'RM'
- **1.1** First task. ⇢ bob
- **1.2** [~] Second task.
RM
check "work without any explanation: no warning"        '[ "$(explain_warns)" = 0 ]'

# Spanish labels follow the language
ES="$TMP/es"; mkdir -p "$ES/contexts/acme"; git init -q "$ES"; printf 'language=es\n' > "$ES/.harness.conf"
(cd "$ES" && "$ROOT/bin/new-work" acme prj demo --date 2030-01-02 >/dev/null 2>&1)
ESRF="$ES/work/acme/2030-01-02.demo/ROADMAP/2030-01-02.md"
check "es: template uses the Spanish labels" 'grep_q "^  - Para qué:" "$ESRF" && grep_q "^  - Pasos:" "$ESRF" && grep_q "^  - Hecha cuando:" "$ESRF"'
check "es: new work passes check-work"       '(cd "$ES" && "$ROOT/bin/check-work" >/dev/null 2>&1)'
sed_i '/Para qué/d' "$ESRF"
check "es: missing label warns by its Spanish name" '(cd "$ES" && "$ROOT/bin/check-work" 2>&1) | grep_q "lacks: Para qué"'

# regression: the extra lines change nothing of what the board and the hook read from the task line
roadmap <<'RM'
- **1.1** [~] First task. ⇢ alice (2030-01-20) · needs: look at it (minutes)
- **1.2** Second task. ⇢ bob
RM
board() { (cd "$R" && IAH_TODAY=2030-02-01 "$ROOT/bin/board" --json 2>/dev/null | jq -S '[.. | objects | select(has("id")) | select((.id|tostring) | test("^1\\.[0-9]$")) | del(.explain, .after, .brief, .result)]'); }
BEFORE="$(board)"
roadmap <<'RM'
- **1.1** [~] First task. ⇢ alice (2030-01-20) · needs: look at it (minutes)
  - Why: so that it works.
  - Steps:
    1. Do one thing.
    2. Do another.
  - Done when: it works.
- **1.2** Second task. ⇢ bob
  - Why: because.
  - Steps: do it.
  - Done when: done.
RM
check "board: task data is the same with explanation lines" '[ "$(board)" = "$BEFORE" ] && [ "$BEFORE" != "[]" ]'
H="$TMP/hook"; git init -q "$H"; mkdir -p "$H/contexts/acme"
(cd "$H" && "$ROOT/bin/new-work" acme prj demo --date 2030-01-02 >/dev/null 2>&1 && git add -A && git commit -qm init)
HRF="$H/work/acme/2030-01-02.demo/ROADMAP/2030-01-02.md"
sed_i 's/^- \*\*1.1\*\* TODO$/- ~~**1.1** TODO~~ → [r](x.md)/' "$HRF"
(cd "$H" && git add -A && printf 'msg\n' > .git/MSG && "$ROOT/bin/hooks/prepare-commit-msg" .git/MSG message)
check "hook: one Task trailer, from the struck line only" '[ "$(grep -c "^Task:" "$H/.git/MSG")" = 1 ]'

if [ "$fail" = 0 ]; then echo "explain: all tests passed"; else echo "explain: tests FAILED"; exit 1; fi
