#!/usr/bin/env bash
# Tests for .github/scripts/release-notes and .github/scripts/changelog-check, the two scripts behind the release notes.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NOTES="$ROOT/.github/scripts/release-notes" CHECK="$ROOT/.github/scripts/changelog-check"
# The plugin copy has no .github: nothing to test there
[ -f "$NOTES" ] || { echo "skip: no .github/scripts here"; exit 0; }
TMP="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$TMP"' EXIT
fail=0
eq() { [ "$2" = "$3" ] || { echo "FAIL ($1): expected [$2], got [$3]"; fail=1; }; }

# --- release-notes
cat > "$TMP/C.md" <<'MD'
# Changelog

Intro.

## [Unreleased]

## [11.1.0] - 2026-04-01

- d

## [1.10.0] - 2026-03-01

Third.

### Added

- c

## [1.1.0] - 2026-02-01

- b

## [1.0.0] - 2026-01-01

## 0.9.0 - 2025-12-01

- a
MD
export IAH_CHANGELOG="$TMP/C.md"
eq "one section, up to the next one" "$(printf '## [1.10.0] - 2026-03-01\n\nThird.\n\n### Added\n\n- c')" "$("$NOTES" 1.10.0)"
eq "1.1.0 is not 11.1.0" "$(printf '## [1.1.0] - 2026-02-01\n\n- b')" "$("$NOTES" 1.1.0)"
eq "leading v" "$("$NOTES" 1.1.0)" "$("$NOTES" v1.1.0)"
eq "last section, heading without brackets" "$(printf '## 0.9.0 - 2025-12-01\n\n- a')" "$("$NOTES" 0.9.0)"
eq "--since adds the versions never published" "$(printf '## [1.10.0]\n## [1.1.0]')" "$("$NOTES" 1.10.0 --since v1.0.0 | grep -o '^## [^ ]*')"
eq "--since the previous one adds nothing" "$("$NOTES" 1.10.0)" "$("$NOTES" 1.10.0 --since 1.1.0)"
rc() { "$@" >/dev/null 2>&1; echo $?; }
eq "unknown version" 1 "$(rc "$NOTES" 2.0.0)"
eq "a dot is a dot" 1 "$(rc "$NOTES" 1.1x0)"
eq "unknown --since" 1 "$(rc "$NOTES" 1.10.0 --since 0.0.1)"
eq "empty section" 1 "$(rc "$NOTES" 1.0.0)"
eq "no version" 2 "$(rc "$NOTES")"
eq "two versions" 2 "$(rc "$NOTES" 1.0.0 1.1.0)"
unset IAH_CHANGELOG
v="$(jq -r .version "$ROOT/.claude-plugin/plugin.json")"
eq "the current version of the plugin has notes" 0 "$(rc "$NOTES" "$v")"

# --- changelog-check
export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=false GIT_CONFIG_KEY_1=core.hooksPath GIT_CONFIG_VALUE_1=/dev/null
export GIT_AUTHOR_NAME="Dana Doe" GIT_AUTHOR_EMAIL="dana@example.com" GIT_COMMITTER_NAME="Dana Doe" GIT_COMMITTER_EMAIL="dana@example.com"
git init -q "$TMP/r" && cd "$TMP/r" || exit 1
mkdir -p bin docs hooks skills packs modules
echo 1 | tee bin/a hooks/a skills/a packs/a modules/a docs/a >/dev/null
printf '# Changelog\n\n## [Unreleased]\n\n- old\n\n## [1.0.0] - 2026-01-01\n\n- first\n' > CHANGELOG.md
git add . && git commit -q -m base && base="$(git rev-parse HEAD)"
try() { # $1 label, $2 expected exit; the working tree holds the change
  git add -A && git commit -q --allow-empty -m "$1"
  out="$("$CHECK" "$base" 2>&1)"; got=$?
  [ "$got" = "$2" ] || { echo "FAIL ($1): expected exit $2, got $got: $out"; fail=1; }
  git reset -q --hard "$base"
}
for d in bin hooks skills packs modules; do echo 2 > "$d/a"; try "$d/ without an entry" 1; done
case "$out" in *modules/a*no-changelog*) ;; *) echo "FAIL (the message names the file and the label): $out"; fail=1 ;; esac
echo 2 > docs/a; try "only documentation" 0
echo 2 > bin/a; printf '# Changelog\n\n## [Unreleased]\n\n- old\n- new\n\n## [1.0.0] - 2026-01-01\n\n- first\n' > CHANGELOG.md; try "code with an entry" 0
echo 2 > bin/a; printf '# Changelog\n\n## [Unreleased]\n\n- old\n\n## [1.0.0] - 2026-01-01\n\n- first, reworded\n' > CHANGELOG.md; try "an entry in an old version does not count" 1
echo 2 > bin/a; printf '# Changelog\n\n## [Unreleased]\n\n\n- old\n\n## [1.0.0] - 2026-01-01\n\n- first\n' > CHANGELOG.md; try "a blank line is not an entry" 1
echo 2 > bin/a; printf '# Changelog\n\n## [Unreleased]\n\n## [1.1.0] - 2026-02-01\n\n- old\n\n## [1.0.0] - 2026-01-01\n\n- first\n' > CHANGELOG.md; try "a release closes the section" 0
git rm -q bin/a; try "a deleted file is a change" 1
git mv bin/a docs/b; try "a file moved out is a change" 1
eq "unknown base" 2 "$(rc "$CHECK" nope)"

[ "$fail" = 0 ] && echo "changelog: all checks passed"
exit "$fail"
