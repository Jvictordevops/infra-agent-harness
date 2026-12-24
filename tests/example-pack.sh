#!/usr/bin/env bash
# Tests for the example pack of docs/add-a-pack.md (examples/packs/acmectl): it is not active where it lives, and
# copied to packs/ in a copy of the harness it passes its own tests and the checks of tests/packs.sh.
# Runs nothing real: bin/ro --check and the hooks fed with commands.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=tests/lib/portable.sh
. "$ROOT/tests/lib/portable.sh"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
IAH_HOOK_LOG="$TMP/hook-decisions.jsonl"; export IAH_HOOK_LOG   # keep test blocks out of the real decision log
unset RO_CONTEXTS PT_PROFILE_FILE                               # the tests called below use their own profile
fail=0
ko() { echo "FAIL: $*"; fail=1; }

# 1. Where it lives, the example is not part of the harness
out="$("$ROOT/bin/ro" --check acmectl server list --site s1 2>&1)" && ko "ro: the example is active: $out"
grep_q -F "tool 'acmectl' not allowed" <<<"$out" || ko "ro: 'acmectl' not refused as unknown: $out"
# shellcheck source=bin/lib/packs.sh
. "$ROOT/bin/lib/packs.sh"
if perms="$(packs_permissions "$ROOT")"; then
  case "$perms" in *acmectl*) ko "packs_permissions: the rules of the example are in the harness" ;; esac
else
  ko "packs_permissions failed"
fi

# 2. In a copy of the harness, copied to packs/, it is a working pack
H="$TMP/harness"
mkdir -p "$H"
cp -R "$ROOT/bin" "$ROOT/hooks" "$ROOT/packs" "$ROOT/tests" "$H/"
[ ! -e "$H/packs/acmectl" ] || ko "packs/acmectl exists: the example must stay in examples/"
cp -R "$ROOT/examples/packs/acmectl" "$H/packs/"
for t in packs/acmectl/tests.sh tests/packs.sh; do
  out="$(bash "$H/$t" 2>&1)" || ko "$t fails with the example installed:
$out"
done

[ "$fail" = 0 ] && echo "example-pack: all tests passed"
exit "$fail"
