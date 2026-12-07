#!/usr/bin/env bash
# Tests for bin/new-work, bin/check-work and hooks/confidence-nudge in a throwaway repository,
# in English (default) and Spanish (.harness.conf). Touches nothing else.
# Checks are strings evaluated by check(): single quotes and variables used only there are intended.
# shellcheck disable=SC2016,SC2034
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source-path=SCRIPTDIR source=lib/portable.sh
. "$ROOT/tests/lib/portable.sh"   # sed_i, grep_q
TMP="$(cd "$(mktemp -d)" && pwd -P)"   # physical path: macOS temp dirs sit behind the /var -> /private/var link
trap 'rm -rf "$TMP"' EXIT
unset IAH_LANG IAH_REPO IAH_METHOD
export GIT_AUTHOR_NAME="Dana Doe" GIT_AUTHOR_EMAIL="dana@example.com"
export GIT_COMMITTER_NAME="Dana Doe" GIT_COMMITTER_EMAIL="dana@example.com"
# Throwaway repos only: do not inherit the user's commit signing or hooks
export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=false GIT_CONFIG_KEY_1=core.hooksPath GIT_CONFIG_VALUE_1=/dev/null
fail=0
check() { if eval "$2"; then :; else echo "FAIL: $1"; fail=1; fi; }

repo() { # $1 = name, $2 = language ("" = default) -> fresh repo with contexts/acme/
  local r="$TMP/$1"
  git init -q "$r"; mkdir -p "$r/contexts/acme" "$r/contexts/_template-x"
  [ -z "$2" ] || printf 'language=%s\n' "$2" > "$r/.harness.conf"
  echo "$r"
}
nw() { (cd "$1" && shift && "$ROOT/bin/new-work" "$@" >/dev/null 2>&1); }
cw() { (cd "$1" && shift && "$ROOT/bin/check-work" "$@" 2>&1) || true; }   # output only: exit 1 on errors is expected in some cases

# --- new-work -----------------------------------------------------------------------
EN="$(repo en "")"
check "new-work: known context"        'nw "$EN" acme prj demo-work --date 2030-01-02 --title "A & B | C/D"'
check "new-work: global always valid"  'nw "$EN" global inv other-work --date 2030-01-02'
check "new-work: unknown context"      '! nw "$EN" nobody prj x --date 2030-01-02'
check "new-work: _template not a context" '! nw "$EN" _template-x prj x --date 2030-01-02'
check "new-work: bad slug"             '! nw "$EN" acme prj Bad_Slug'
W="$EN/work/acme/2030-01-02.demo-work"
check "new-work: title kept literally" 'grep -qxF "# A & B | C/D" "$W/README.md"'
check "new-work: English objectives"   'grep -qF "| Id | Objective | Done when |" "$W/README.md"'
check "new-work: only prj block"       '! grep -q "## Symptom" "$W/README.md" && grep -q "## Scope" "$W/README.md"'
check "new-work: roadmap revision"     '[ -f "$W/ROADMAP/2030-01-02.md" ]'
check "check-work: fresh works pass"   'cw "$EN" | tail -1 | grep_q " 0 error(s)"'

ES="$(repo es es)"
nw "$ES" acme prj demo-es --date 2030-01-02
check "new-work (es): Spanish objectives" 'grep -qF "| Id | Objetivo | Hecho cuando |" "$ES/work/acme/2030-01-02.demo-es/README.md"'

# --- check-work -----------------------------------------------------------------------
mkdir -p "$EN/work/nobody/2030-01-02.stray"
check "check-work: parent without contexts/ is an error" 'cw "$EN" "$EN/work/nobody/2030-01-02.stray" | grep_q "parent must be global or have contexts/nobody/"'
rm -rf "$EN/work/nobody"

rec() { # $1 repo, $2 work dir (relative), $3 file name, $4 content
  printf '%b' "$4" > "$1/$2/RECORD/$3"; git -C "$1" add -A
}
git -C "$EN" add -A && git -C "$EN" commit -qm init
rec "$EN" work/acme/2030-01-02.demo-work 2030-01-02.decision-x.done.md '# d\n\n**Task:** 1.1 TODO\n\n## Open\n\nConfidence: high\n'
check "check-work (en): English decision record passes" '! cw "$EN" --staged | grep_q "^WARN.*decision-x"'
rec "$EN" work/acme/2030-01-02.demo-work 2030-01-02.decision-y.done.md '# d\n\n**Tarea:** 1.1 TODO\n\n## Abierto\n\nConfianza: alta\n'
check "check-work (en): Spanish fields warned" 'cw "$EN" --staged | grep_q "decision-y.*'"'"'\*\*Task:\*\*"'
git -C "$EN" commit -qm records

git -C "$ES" add -A && git -C "$ES" commit -qm init
rec "$ES" work/acme/2030-01-02.demo-es 2030-01-02.decision-z.done.md '# d\n\n**Tarea:** 1.1 TODO\n\n## Abierto\n\nConfianza: alta\n'
check "check-work (es): Spanish decision record passes" '! cw "$ES" --staged | grep_q "^WARN.*decision-z"'
git -C "$ES" commit -qm records

# append-only + banners in the repository language
R="$ES/work/acme/2030-01-02.demo-es/RECORD/2030-01-02.decision-z.done.md"
cp "$R" "$R.orig"; printf '# d\n\n> **Corregido por:** [n](2030-01-02.decision-z.done.md)\n' > "$R.new"; tail -n +2 "$R.orig" >> "$R.new"; mv "$R.new" "$R"; rm "$R.orig"
git -C "$ES" add -A
check "check-work (es): Spanish banner allowed" 'cw "$ES" --staged | tail -1 | grep_q " 0 error(s)"'
git -C "$ES" reset -q --hard
sed_i 's/alta/baja/' "$R"; git -C "$ES" add -A
check "check-work (es): edited record is an error" 'cw "$ES" --staged | grep_q "committed record modified"'
git -C "$ES" reset -q --hard

# --- check-work: method light | full --------------------------------------------------
# Throwaway work with: undeclared objective 9 (numbering), an open item without id, README > 150 lines
mw() { # $1 = repo name, $2 = method line ("" = no conf) -> repo with a work that breaks numbering
  local r; r="$(repo "$1" "")"
  [ -z "$2" ] || printf '%s\n' "$2" > "$r/.harness.conf"
  nw "$r" acme prj m --date 2030-01-02
  printf '\n## Carried\n\n- **9.1** orphan task\n' >> "$r/work/acme/2030-01-02.m/ROADMAP/2030-01-02.md"
  echo "$r"
}
M0="$(mw m0 "")"; MW="$M0/work/acme/2030-01-02.m"
check "method: default is light"            'cw "$M0" | tail -1 | grep_q "(method: light)"'
check "method light: numbering is WARN"     'cw "$M0" | grep_q "^WARN.*objective '"'"'9'"'"' not declared"'
check "method light: exit 0"                '(cd "$M0" && "$ROOT/bin/check-work" >/dev/null 2>&1)'
check "method light: 0 errors"              'cw "$M0" | tail -1 | grep_q " 0 error(s)"'
printf -- '- plain item\n' >> "$MW/ROADMAP/2030-01-02.md"
check "method light: item without id is ERROR" 'cw "$M0" | grep_q "^ERROR.*without id"'
sed_i '$d' "$MW/ROADMAP/2030-01-02.md"
printf -- '- **9.1** orphan twin\n' >> "$MW/ROADMAP/2030-01-02.md"
check "method light: duplicate task id is ERROR" 'cw "$M0" | grep_q "^ERROR.*duplicate task id '"'"'9.1'"'"'"'
sed_i '$d' "$MW/ROADMAP/2030-01-02.md"
awk '{ print } /^## Objectives$/ { print ""; print "| **1** | dup | x |"; print "| **1** | dup | x |" }' "$MW/README.md" > "$MW/README.md.tmp" && mv "$MW/README.md.tmp" "$MW/README.md"
check "method light: duplicate objective id is ERROR" 'cw "$M0" | grep_q "^ERROR.*Objectives: duplicate id '"'"'1'"'"'"'
git -C "$M0" checkout -q -- . 2>/dev/null; nw "$M0" acme prj big --date 2030-01-03
for i in $(seq 1 160); do echo "line $i" >> "$M0/work/acme/2030-01-03.big/README.md"; done
check "method light: README > 150 lines is WARN" 'cw "$M0" "$M0/work/acme/2030-01-03.big" | grep_q "^WARN.*lines > 150"'
check "method light: README > 150 lines no ERROR" '! cw "$M0" "$M0/work/acme/2030-01-03.big" | grep_q "^ERROR.*lines > 150"'

MF="$(mw mf "method=full")"
check "method full: summary line"           'cw "$MF" | tail -1 | grep_q "(method: full)"'
check "method full: numbering is ERROR"     'cw "$MF" | grep_q "^ERROR.*objective '"'"'9'"'"' not declared"'
nw "$MF" acme prj big --date 2030-01-03
for i in $(seq 1 160); do echo "line $i" >> "$MF/work/acme/2030-01-03.big/README.md"; done
check "method full: README > 150 lines is ERROR" 'cw "$MF" "$MF/work/acme/2030-01-03.big" | grep_q "^ERROR.*lines > 150"'
ML="$(mw ml "method=light")"
check "method: IAH_METHOD=full overrides conf light" 'IAH_METHOD=full cw "$ML" | grep_q "^ERROR.*objective .9. not declared"'
MB="$(mw mb "method=sloppy")"
check "method: invalid value falls back to full" 'cw "$MB" | grep_q "^ERROR.*objective .9. not declared"'
check "method: invalid value says so on stderr" 'cw "$MB" | grep_q "invalid method .sloppy."'

# --- byte budget: README (without its ## Map) and current ROADMAP revision ------------------------------------
BG="$(repo bg "")"; nw "$BG" acme prj budget --date 2030-01-04; BW="$BG/work/acme/2030-01-04.budget"
pad() { awk -v n="$2" 'BEGIN { for (i = 0; i < n; i++) printf "%s", "x"; print "" }' >> "$1"; }   # $1 file, $2 bytes
check "budget: a fresh work is within it"       '! cw "$BG" "$BW" | grep_q "bytes"'
awk '/^## Status$/ { print; getline; print; for (i = 0; i < 90; i++) print "history line " i " xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"; next } { print }' "$BW/README.md" > "$BW/r.tmp" && mv "$BW/r.tmp" "$BW/README.md"
check "budget light: README over 8192 is WARN"  'cw "$BG" "$BW" | grep_q "^WARN.*README.md: [0-9]* bytes without the Map > 8192"'
check "budget light: no ERROR"                  '! cw "$BG" "$BW" | grep_q "^ERROR.*bytes"'
check "budget full: README over budget is ERROR" 'IAH_METHOD=full cw "$BG" "$BW" | grep_q "^ERROR.*README.md: [0-9]* bytes without the Map > 8192"'
check "budget: conf readme_max_bytes raises it" 'printf "readme_max_bytes=20000\n" > "$BG/.harness.conf"; ! cw "$BG" "$BW" | grep_q "README.md: [0-9]* bytes"'
check "budget: env wins over conf"              'IAH_README_MAX_BYTES=4096 cw "$BG" "$BW" | grep_q "bytes without the Map > 4096"'
check "budget: 0 turns it off"                  'rm -f "$BG/.harness.conf"; ! IAH_README_MAX_BYTES=0 cw "$BG" "$BW" | grep_q "README.md: [0-9]* bytes"'
check "budget: invalid value warns, uses 8192"  'IAH_README_MAX_BYTES=8k cw "$BG" "$BW" | grep_q "invalid readme_max_bytes .8k., using 8192"'
check "budget: closed work skipped"             'sed_i "s/^status: active/status: closed/" "$BW/README.md"; ! cw "$BG" "$BW" | grep_q "bytes"'
sed_i "s/^status: closed/status: active/" "$BW/README.md"
git -C "$BG" checkout -q -- . 2>/dev/null; rm -rf "$BW"; nw "$BG" acme prj budget --date 2030-01-04
for i in $(seq 1 200); do echo "| [RECORD/2030-01-04.r$i.done.md](RECORD/2030-01-04.r$i.done.md) | a record with a long description, row $i of the index |"; done > "$TMP/maprows"
awk -v f="$TMP/maprows" '{ print } /^\|---\|---\|$/ && !done { while ((getline l < f) > 0) print l; done = 1 }' "$BW/README.md" > "$BW/r.tmp" && mv "$BW/r.tmp" "$BW/README.md"
check "budget: a long Map neither counts in bytes" '! cw "$BG" "$BW" | grep_q "README.md: [0-9]* bytes"'
check "budget: nor in the 150 lines"            '! cw "$BG" "$BW" | grep_q "lines > 150"'
R="$BW/ROADMAP/2030-01-04.md"; printf '\n## Risks\n\n' >> "$R"; pad "$R" 13000
check "budget light: ROADMAP over 12288 is WARN" 'cw "$BG" "$BW" | grep_q "^WARN.*ROADMAP/2030-01-04.md: [0-9]* bytes > 12288.*cut a new revision"'
check "budget full: ROADMAP over budget is ERROR" 'IAH_METHOD=full cw "$BG" "$BW" | grep_q "^ERROR.*ROADMAP/2030-01-04.md: [0-9]* bytes > 12288"'
check "budget: roadmap_max_bytes raises it"    'printf "roadmap_max_bytes=30000\n" > "$BG/.harness.conf"; ! cw "$BG" "$BW" | grep_q "ROADMAP.*bytes"'

# --- confidence-nudge -----------------------------------------------------------------
nudge() { jq -n --arg p "$1" --arg c "$2" '{prompt: $p, cwd: $c}' | "$ROOT/hooks/confidence-nudge/confidence-nudge.sh"; }
check "nudge (en): troubleshooting prompt" 'nudge "the pod keeps crashing" "$EN" | jq -e ".hookSpecificOutput.additionalContext | test(\"Confidence: high\")" >/dev/null'
check "nudge (en): normal prompt is silent" '[ -z "$(nudge "write a readme" "$EN")" ]'
check "nudge (es): Spanish trigger and message" 'nudge "el servicio no responde" "$ES" | jq -e ".hookSpecificOutput.additionalContext | test(\"Confianza: alta\")" >/dev/null'
check "nudge: port numbers are not status codes" '[ -z "$(nudge "listen on 15003" "$EN")" ]'

if [ "$fail" = 0 ]; then echo "work: all tests passed"; else echo "work: tests FAILED"; exit 1; fi
