#!/usr/bin/env bash
# Tests for examples/: the example work passes check-work with no ERROR and no WARN, its links lead to files inside
# it, and it shows every part of the method. Runs on a throwaway copy; the same checks must fail on a broken one.
# shellcheck disable=SC2016
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source-path=SCRIPTDIR source=lib/portable.sh
. "$ROOT/tests/lib/portable.sh"   # sed_i
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "${TMP:?}"' EXIT
unset IAH_LANG IAH_REPO IAH_METHOD IAH_OWNER IAH_MODULES
export GIT_AUTHOR_NAME="Dana Doe" GIT_AUTHOR_EMAIL="dana@example.com"
export GIT_COMMITTER_NAME="Dana Doe" GIT_COMMITTER_EMAIL="dana@example.com"
export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=false GIT_CONFIG_KEY_1=core.hooksPath GIT_CONFIG_VALUE_1=/dev/null
fail=0
ko() { echo "FAIL: $1"; fail=1; }

WORK_REL=work-repo/work/acme/2026-12-18.staging-backup-not-finishing

# links <examples dir>: every relative link of its Markdown files leads to a file or folder inside it
links() {
  local top="$1" md target dir bad=0
  while IFS= read -r md; do
    while IFS= read -r target; do
      case "$target" in ''|'#'*|*://*) continue ;; esac
      target="${target%%#*}"
      if [ ! -e "$(dirname "$md")/$target" ]; then echo "broken link in ${md#"$top"/}: $target"; bad=1; continue; fi
      dir="$(cd "$(dirname "$(dirname "$md")/$target")" && pwd -P)"
      case "$dir/" in "$top"/*) ;; *) echo "link leaves the example repo in ${md#"$top"/}: $target"; bad=1 ;; esac
    done < <(grep -oE '\]\([^)]+\)' "$md" | sed 's/^](//; s/)$//')
  done < <(find "$top" -name '*.md')
  return "$bad"
}

# parts <work dir>: the files a reader needs, and that they agree with each other
parts() {
  local w="$1" bad=0 brief result decision q f task cmd ev
  no() { echo "$1"; bad=1; }
  [ -f "$w/README.md" ] || no "no README"
  [ "$(find "$w/ROADMAP" -name '*.md' | wc -l | tr -d ' ')" = 1 ] || no "not exactly one ROADMAP revision"
  brief="$(find "$w/RECORD" -name '*.brief-*.done.md' | head -n 1)"
  [ -n "$brief" ] || { no "no brief"; return 1; }
  for q in "Must be true at the end" "Already solved elsewhere" "Taken for granted" "Open questions" "How it is tested"; do
    grep -qF -- "- **$q:** " "$brief" || no "brief sheet lacks: $q"
  done
  task="$(grep -m 1 '^\*\*Task:\*\* ' "$brief")"
  [ -n "$task" ] || no "brief without Task line"
  result=""
  for f in "$w"/RECORD/*.md; do
    case "$f" in *.brief-*) continue ;; esac
    [ -n "$task" ] && grep -qxF -- "$task" "$f" && result="$f"
  done
  if [ -z "$result" ]; then no "no result record with the Task line of the brief"
  else grep -qF "]($(basename "$brief"))" "$result" || no "the result does not link its brief"
  fi
  decision="$(find "$w/RECORD" -name '*.decision-*.done.md' | head -n 1)"
  [ -n "$decision" ] || no "no decision"
  [ -z "$decision" ] || [ "$(grep -cE '^- \*\*[^*]+\*\* → (chosen|rejected)' "$decision")" -ge 2 ] || no "decision without named options"
  cmd="$(find "$w/evidence" -name cmd.txt | head -n 1)"
  [ -n "$cmd" ] || { no "no evidence cmd.txt"; return 1; }
  ev="$(dirname "$cmd")"
  while IFS= read -r f; do
    [ -s "$ev/$f" ] || no "cmd.txt names a missing or empty output: $f"
  done < <(sed -n 's/^ro .* > //p' "$cmd")
  for f in "$ev"/*; do
    [ "$f" = "$cmd" ] && continue
    grep -qF -- " > $(basename "$f")" "$cmd" || no "output without its command: $(basename "$f")"
    [ "$(wc -l < "$f" | tr -d ' ')" -lt 25 ] || no "evidence of 25 lines or more: $(basename "$f")"
  done
  return "$bad"
}

# work <work repo>: check-work on the whole work, with every record as new, so the hints for new records run too
work() {
  local r="$1" out
  git init -q "$r" && git -C "$r" commit -q --allow-empty -m init && git -C "$r" add -A -f || return 1
  if ! out="$(cd "$r" && "$ROOT/bin/check-work" --staged 2>&1)" || grep -qE '^(ERROR|WARN)' <<<"$out" \
    || ! grep -q '^check-work: 1 work(s), 0 error(s), 0 warning(s)' <<<"$out"; then
    echo "$out"; return 1
  fi
}

copy() { mkdir -p "$TMP/$1" && cp -R "$ROOT/examples" "$TMP/$1/examples"; }   # $1 = name of the copy

copy good; G="$TMP/good/examples"
work "$G/work-repo" || ko "check-work is not clean on the example"
links "$G/work-repo" || ko "links"
parts "$G/$WORK_REL" || ko "parts of the example"

# The checks notice a broken example
copy link; B="$TMP/link/examples"
sed_i 's#](RECORD/2026-12-19#](RECORD/2030-01-01#' "$B/$WORK_REL/README.md"
links "$B/work-repo" >/dev/null && ko "a broken link passes"
copy task; B="$TMP/task/examples"
sed_i 's/^\*\*Task:\*\* 1\.1 .*/**Task:** 1.9 Something else/' "$B/$WORK_REL"/RECORD/*.backup-volume-full-of-old-dumps.done.md
parts "$B/$WORK_REL" >/dev/null && ko "a result with another Task line passes"
copy warn; B="$TMP/warn/examples"
sed_i '/^- \*\*2\.1\*\* \[~\] /d' "$B/$WORK_REL/README.md"
work "$B/work-repo" >/dev/null && ko "a check-work warning passes"
copy evidence; B="$TMP/evidence/examples"
mv "${B:?}/${WORK_REL:?}/evidence/2026-12-18.backup-job/log.txt" "${TMP:?}/log.txt.moved"
parts "$B/$WORK_REL" >/dev/null && ko "a missing evidence output passes"

if [ "$fail" = 0 ]; then echo "example-work: all tests passed"; else echo "example-work: tests FAILED"; exit 1; fi
