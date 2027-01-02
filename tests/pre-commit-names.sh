#!/usr/bin/env bash
# Tests for commit_denylist= (bin/hooks/pre-commit refuses a commit with a name of a list kept outside the repository),
# with real commits in throwaway repositories.
# Checks are strings evaluated by check(): single quotes and variables used only there are intended.
# shellcheck disable=SC2016,SC2034
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
unset IAH_LANG IAH_REPO IAH_METHOD IAH_DENYLIST
export HOME="$TMP/home" XDG_STATE_HOME="$TMP/state" XDG_CONFIG_HOME="$TMP/config"; mkdir -p "$HOME/lists"   # never the real ones
export GIT_CONFIG_COUNT=5 GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=false GIT_CONFIG_KEY_1=init.defaultBranch GIT_CONFIG_VALUE_1=main
export GIT_CONFIG_KEY_2=user.name GIT_CONFIG_VALUE_2="Dana Doe" GIT_CONFIG_KEY_3=user.email GIT_CONFIG_VALUE_3=dana@example.com
export GIT_CONFIG_KEY_4=core.hooksPath GIT_CONFIG_VALUE_4="$ROOT/bin/hooks"
fail=0
check() { if eval "$2"; then :; else echo "FAIL: $1"; printf '%s\n' "${out:-}" | sed 's/^/      /'; fail=1; fi; }

printf '# companies\n\n[Cc]ontoso\n' > "$HOME/lists/names.txt"
R="$TMP/repo"; git init -q "$R"
conf() { printf '%s\n' "$1" > "$R/.harness.conf"; }
# try <file> <text>: commit one file in the repository; out and rc tell how it went, and nothing stays staged after a refusal
try() {
  mkdir -p "$(dirname "$R/$1")"; printf '%s\n' "$2" > "$R/$1"; git -C "$R" add -- "$1"
  out="$(git -C "$R" commit -qm "add a file" 2>&1)"; rc=$?
  [ "$rc" = 0 ] || { git -C "$R" rm -q --cached -- "$1"; rm -f "$R/$1"; }
}

: > "$R/.harness.conf"
try off.md "a note for contoso"
check "without the key the commit goes through" '[ "$rc" = 0 ]'

conf 'commit_denylist=~/lists/names.txt'
try text.md "a note for contoso"
check "a listed name in the text: refused, with file and line" '[ "$rc" != 0 ] && grep -q "text.md:1" <<<"$out" && grep -q "commit_denylist" <<<"$out"'
try "notes/Contoso-plan.md" "nothing here"
check "a listed name in the path: refused, with the path" '[ "$rc" != 0 ] && grep -q "notes/Contoso-plan.md" <<<"$out"'
try "notes/año-contoso.md" "nothing here"
check "the same with letters that git quotes" '[ "$rc" != 0 ] && grep -q "notes/año-contoso.md" <<<"$out"'
try both.md "contoso, write to dana@example.com"
check "a documentation value in the same line does not excuse the name" '[ "$rc" != 0 ] && grep -q "both.md:1" <<<"$out"'
try clean.md "a note for acme, 10.1"".2.3, dana""@corp.test"   # written in two parts: this file is scanned too
check "no listed name: accepted, and the generic patterns do not count" '[ "$rc" = 0 ]'

printf 'contoso\n' >> "$R/clean.md"; git -C "$R" rm -q --cached off.md; rm "$R/off.md"
out="$(git -C "$R" commit -qm "remove the old note" 2>&1)"; rc=$?
check "only what is staged counts, and a file that goes away does not" '[ "$rc" = 0 ]'
git -C "$R" checkout -q -- clean.md

conf "commit_denylist=$HOME/lists/names.txt"
try abs.md "contoso"
check "an absolute path" '[ "$rc" != 0 ] && grep -q "abs.md:1" <<<"$out"'
mkdir -p "$R/lists"; printf 'fabrikam\n' > "$R/lists/own.txt"; conf 'commit_denylist=lists/own.txt'
try rel.md "fabrikam"
check "a path relative to the repository" '[ "$rc" != 0 ] && grep -q "rel.md:1" <<<"$out"'

# A list that cannot be used refuses the commit: the check is never skipped in silence
conf 'commit_denylist=~/lists/missing.txt'
try missing.md "clean"
check "a missing list: refused, and it says which" '[ "$rc" != 0 ] && grep -q "$HOME/lists/missing.txt" <<<"$out"'
printf '# nothing yet\n\n' > "$HOME/lists/empty.txt"; conf 'commit_denylist=~/lists/empty.txt'
try empty.md "clean"
check "a list with no names: refused" '[ "$rc" != 0 ] && grep -q "$HOME/lists/empty.txt" <<<"$out"'
printf 'contoso\nfabri(kam\n' > "$HOME/lists/bad.txt"; conf 'commit_denylist=~/lists/bad.txt'
try bad.md "clean"
check "a list with a pattern that is not valid: refused" '[ "$rc" != 0 ] && grep -q "$HOME/lists/bad.txt" <<<"$out"'

if [ "$fail" = 0 ]; then echo "pre-commit names: all tests passed"; else echo "pre-commit names: tests FAILED"; exit 1; fi
