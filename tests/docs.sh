#!/usr/bin/env bash
# The documentation of this repository is up to date (generated lists, relative links, reviewed for this version), and the
# scripts that check it (.github/scripts/generate-docs, check-links, docs-reviewed) notice what they must notice.
# shellcheck disable=SC2016  # backticks and ${…} are text of the samples
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GEN="$ROOT/.github/scripts/generate-docs" LINKS="$ROOT/.github/scripts/check-links" REVIEWED="$ROOT/.github/scripts/docs-reviewed"
{ [ -f "$GEN" ] && git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1; } || { echo "skip: not a git checkout of the harness"; exit 0; }
command -v python3 >/dev/null || { echo "FAIL: python3 is needed"; exit 1; }
TMP="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$TMP"' EXIT
fail=0
ko() { echo "FAIL: $1"; fail=1; }
cd "$ROOT" || exit 1

# --- this repository
"$GEN" --check || fail=1
"$LINKS" || fail=1
"$REVIEWED" || fail=1

# --- the scripts, on a small repository
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=/dev/null
git init -q "$TMP/r" && cd "$TMP/r" || exit 1
mkdir -p skills/one bin hooks/g packs/p docs
printf -- '---\nname: one\ndescription: "Does <one> thing | two. Usage: /one"\n---\n' > skills/one/SKILL.md
printf '#!/usr/bin/env bash\n# tool — first sentence of\n# two lines. Second sentence.\n' > bin/tool
printf '#!/usr/bin/env bash\n# g.sh — PreToolUse(Bash). Blocks things: all of them.\n' > hooks/g/g.sh
printf '{"hooks":{"PreToolUse":[{"matcher":"Bash|Read","hooks":[{"type":"command","command":"\\"${CLAUDE_PLUGIN_ROOT}/hooks/g/g.sh\\""}]}]}}' > hooks/hooks.json
: > packs/p/tests.sh; printf '# comment\npt\n' > packs/p/guard-tools; printf 'p-rule|^pt x|y\n' > packs/p/destructive.rules
{ echo '# Lists'; for l in skills hooks packs commands skill-names pack-names command-names; do printf '\n<!-- generated:%s -->old<!-- /generated -->\n' "$l"; done; echo 'by hand'; } > docs/lists.md
"$GEN" --check >/dev/null 2>&1 && ko "an old list passes --check"
grep -q '>old<' docs/lists.md || ko "--check wrote the file"
"$GEN" >/dev/null || ko "generate-docs failed"
"$GEN" --check >/dev/null 2>&1 || ko "a fresh list does not pass --check"
has() { grep -qF -- "$1" docs/lists.md || ko "the lists lack: $1"; }
{
  has '| [`one`](../skills/one/SKILL.md) | Does &lt;one> thing \| two. |'
  has '| [`tool`](../bin/tool) | First sentence of two lines. |'
  has '| [`g`](../hooks/g/g.sh) | `PreToolUse` | `Bash`, `Read` | Blocks things: all of them. |'
  has '| [`p`](../packs/p) | `pt` | `p-rule` | no |'
  has '<!-- generated:skill-names -->`one`<!-- /generated -->'
}
has 'by hand'
mkdir skills/two; printf -- '---\nname: two\ndescription: Another one\n---\n' > skills/two/SKILL.md
out="$("$GEN" --check 2>&1)" && ko "a new skill passes --check"
case "$out" in *docs/lists.md*generate-docs*) ;; *) ko "--check does not say which file and how to fix it: $out" ;; esac
"$GEN" >/dev/null; printf '\n<!-- generated:nope --><!-- /generated -->\n' >> docs/lists.md
"$GEN" --check >/dev/null 2>&1 && ko "an unknown list passes"

l() { # $1 expected exit, $2 text of the document, $3 label
  printf '%b' "$2" > docs/links.md; out="$("$LINKS" 2>&1)"; got=$?
  [ "$got" = "$1" ] || ko "links, $3: expected exit $1, got $got: $out"
}
printf '# Top\n\n## A `code` title: with · signs\n\n## Same\n\n## Same\n' > other.md
l 0 '[a](../other.md) ![b](../other.md "t") [c](../bin) <img src="../other.md">\n' "files and folders that exist"
l 1 '[a](../missing.md)\n' "missing file"
l 1 '<img src="../missing.png">\n' "missing image in HTML"
case "$out" in *"docs/links.md:1: ../missing.png"*) ;; *) ko "links: the message lacks the place: $out" ;; esac
l 0 '[a](../other.md#a-code-title-with--signs) [b](../other.md#same-1) [c](#here)\n\n# Here\n' "headings that exist"
l 1 '[a](../other.md#same-2)\n' "missing heading in another file"
l 1 '[a](#nowhere)\n' "missing heading here"
l 0 '`[a](x.md)`\n\n```\n[b](y.md)\n```\n<!-- [c](z.md) -->\n[d](https://example.com/x) [e](<new>.done.md) [f](ROADMAP/{{DATE}}.md)\n' "code, comments, other sites and placeholders"
l 1 '```\n# Fake\n```\n[a](#fake)\n' "a heading inside code is not a heading"

r() { # $1 expected exit, $2 version of the plugin, $3 reviewed version (- = no file), $4 label
  mkdir -p .claude-plugin; printf '{"version":"%s"}' "$2" > .claude-plugin/plugin.json
  if [ "$3" = - ]; then rm -f docs/REVIEWED; else printf '%s\n' "$3" > docs/REVIEWED; fi
  out="$("$REVIEWED" 2>&1)"; got=$?
  [ "$got" = "$1" ] || ko "reviewed, $4: expected exit $1, got $got: $out"
}
r 0 1.2.0 1.2.0 "same version"
r 1 1.3.0 1.2.0 "the version goes up without a review"
case "$out" in *1.3.0*1.2.0*/release-docs*) ;; *) ko "reviewed: the message does not say what to do: $out" ;; esac
r 1 1.2.0 - "never reviewed"

if [ "$fail" = 0 ]; then echo "docs: all checks passed"; else exit 1; fi
