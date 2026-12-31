#!/usr/bin/env bash
# Builds a made-up works repository for the fictional company "acme" and renders the board page from it.
# The page is the source of docs/img/board-today.png. Nothing real is read, and nothing is written outside DIR.
# Usage: docs/img/make-board-sample.sh [DIR]    DIR defaults to a new temporary folder; it must be empty or not exist.
#   Result: DIR/works (the sample works repository), DIR/state (the stored check-work review), DIR/board.html
# Fixed day: 2030-02-01 (IAH_TODAY). Names: alice (owner), bob, Dana Doe. Links: github.com/acme/... Mail: example.com.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
HARNESS="$(cd "$HERE/../.." && pwd)"
DIR="${1:-$(mktemp -d)}"
mkdir -p "$DIR"
[ -z "$(ls -A "$DIR")" ] || { echo "make-board-sample: $DIR is not empty" >&2; exit 1; }
DIR="$(cd "$DIR" && pwd)"
R="$DIR/works"

# A clean git of our own: no signing, no hooks, a made-up author.
export GIT_AUTHOR_NAME="Dana Doe" GIT_AUTHOR_EMAIL="dana@example.com"
export GIT_COMMITTER_NAME="Dana Doe" GIT_COMMITTER_EMAIL="dana@example.com"
export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=false GIT_CONFIG_KEY_1=core.hooksPath GIT_CONFIG_VALUE_1=/dev/null
unset IAH_LANG IAH_METHOD IAH_OWNER
export IAH_TODAY=2030-02-01 XDG_STATE_HOME="$DIR/state"

git init -q "$R"
mkdir -p "$R/contexts/acme"
printf 'owner=alice\nmethod=full\nmodules=architect-executor\nboard_github=alice\n' > "$R/.harness.conf"
export IAH_REPO="$R"
nw() { (cd "$R" && "$HARNESS/bin/new-work" acme "$@" >/dev/null); }
# commit <date> <message>: everything pending, on a fixed date
commit() { (cd "$R" && git add -A && GIT_AUTHOR_DATE="${1}T10:00:00" GIT_COMMITTER_DATE="${1}T10:00:00" git commit -q -m "$2"); }
# record <work dir> <file name> <title> <task or ""> <state line> <body>: a small record in the repository language
record() {
  { printf '# %s\n\n' "$3"
    [ -z "$4" ] || printf '**Task:** %s\n\n' "$4"
    printf '**Context:** %s\n\n## Facts\n\n- %s\n\n## Open\n\n- Nothing.\n\nConfidence: high.\n' "$5" "$6"; } > "$1/RECORD/$2"
}

# ---- work 1: web-refresh (a PR that waits, a PR to review, dates, the three sizes of "needs") -------------------
W1="$R/work/acme/2030-01-06.web-refresh"
nw prj web-refresh --date 2030-01-06 --title "Web refresh"
cat > "$W1/README.md" <<'EOF'
---
id: 2030-01-06.web-refresh
type: prj
type_history: [prj@2030-01-06]
company: acme
status: active
tickets: [ACME-101]
repos: [acme/web]
updated: 2030-01-31
---
> **Rules:** this README is the only rewritable doc; nothing else in the work root except `LESSONS.md`.

# Web refresh

## Goal

New header and footer for the acme website, published without downtime.

## Objectives

| Id | Objective | Done when |
|---|---|---|
| **1** | Header and footer | **1.4** The new pages are reviewed by Dana Doe |
| **2** | Launch | **2.3** The release checklist is signed |

## Status

Header and footer are in review; the launch waits for them.

## In progress

- **1.2** [~] Fix the header. Review and merge, then the footer.

## Next steps

From [ROADMAP/2030-01-06.md](ROADMAP/2030-01-06.md):

- **1.2** Fix the header
- **1.3** Review the footer change
- **2.1** Publish the new site

## Map

| File | What |
|---|---|
| [ROADMAP/2030-01-06.md](ROADMAP/2030-01-06.md) | Current roadmap revision |
EOF
roadmap1() {   # roadmap1 <marker of 1.2> <marker of 1.3>
  cat > "$W1/ROADMAP/2030-01-06.md" <<EOF
# Roadmap — revision 2030-01-06

## Stages

1. **Review** — the two changes that are open: 1.2, 1.3
2. **Sign-off** — the pages in three browsers: 1.4
3. **Launch** — the new site, live: 2.1, 2.2, 2.3

## New

### 1 · Header and footer

- ~~**1.1** Pick the colours~~ → [record](../RECORD/2030-01-08.colours.done.md)
- **1.2** [~] Fix the header. Colours and spacing → https://github.com/acme/web/pull/12$1 · needs: review and merge (minutes)
  - Short: Get the header merged
- **1.3** Review the footer change. Links and spacing → https://github.com/acme/web/pull/14$2 · needs: read the diff (minutes)
  - Short: Read the footer change
- **1.4** Sign-off. The new pages, in the browsers we support · needs: check them on three browsers (one session)

### 2 · Launch

- **2.1** Publish the new site. The release itself ⇢ alice (2030-02-04) · needs: run the release checklist (one session)
- **2.2** Tell the support team. What changes for the customers ⇢ bob (2030-02-05)
- **2.3** Close the checklist. Everything signed · needs: wait for the sign-off (several days)
EOF
}
roadmap1 "" ""
record "$W1" 2030-01-08.colours.done.md "Colours chosen" "1.1 Pick the colours" "Dana Doe picked the palette for the new pages." "Three colours, all with enough contrast on white."
printf -- '- Ask for the design tokens before the first PR, not after it.\n' > "$W1/LESSONS.md"
commit 2030-01-08 "web-refresh: colours chosen"
# the markers are written on their own days: that is how the board knows how long each task has waited
roadmap1 " ⇢ bob" ""
commit 2030-01-20 "web-refresh: the header PR waits for bob"
roadmap1 " ⇢ bob" " ⇢ alice"
commit 2030-01-31 "web-refresh: the footer PR waits for alice"

# ---- work 2: api-migration (delegation: a result to review, a delegated task, a wait, an old WIP, README behind) ---
W2="$R/work/acme/2030-01-10.api-migration"
nw prj api-migration --date 2030-01-10 --title "API migration"
cat > "$W2/README.md" <<'EOF'
---
id: 2030-01-10.api-migration
type: prj
type_history: [prj@2030-01-10]
company: acme
status: active
tickets: [ACME-102]
repos: [acme/api]
updated: 2030-01-12
---
> **Rules:** this README is the only rewritable doc; nothing else in the work root except `LESSONS.md`.

# API migration

## Goal

Move the public API of acme to the new gateway, one group of endpoints at a time.

## Objectives

| Id | Objective | Done when |
|---|---|---|
| **1** | Endpoints | **1.2** The load test passes on the new gateway |

## Status

Authentication is moved; the load test and the quota are open.

## In progress

- **1.1** [~] Move the auth endpoints.
- **1.2** [~] Load test the new gateway.

## Next steps

From [ROADMAP/2030-01-10.md](ROADMAP/2030-01-10.md):

- **1.1** Move the auth endpoints

## Map

| File | What |
|---|---|
| [ROADMAP/2030-01-10.md](ROADMAP/2030-01-10.md) | Current roadmap revision |
EOF
roadmap2() {   # roadmap2 <how many tasks are delegated: 0, 1 or 2>
  { printf '# Roadmap — revision 2030-01-10\n\n## New\n\n### 1 · Endpoints\n\n'
    if [ "$1" -ge 1 ]; then
      printf -- '- **1.1** [~] Move the auth endpoints. Tokens and refresh ⇢ executor → [brief](../RECORD/2030-01-20.brief-auth.done.md) · needs: review the result (minutes)\n'
    else
      printf -- '- **1.1** [~] Move the auth endpoints. Tokens and refresh · needs: review the result (minutes)\n'
    fi
    [ "$1" -lt 2 ] || printf -- '- **1.2** [~] Load test the new gateway. Ten times the usual traffic ⇢ executor → [brief](../RECORD/2030-01-27.brief-load-test.WIP.md) · needs: run the test and bring the numbers (one session)\n'
    printf -- '- **1.3** Ask for the new quota. A written answer from the gateway team; the alerts wait in feat/quota-alerts ⇢ ops-team · needs: an answer with the new limits (several days)\n'; } > "$W2/ROADMAP/2030-01-10.md"
}
roadmap2 0
cat > "$W2/RECORD/2030-01-12.rollout-notes.WIP.md" <<'EOF'
# Rollout notes

**Context:** first notes on the order of the rollout. Half done.

## Facts

- Auth first, the rest after.

## Open

- The order of the other groups.

Confidence: medium.
EOF
commit 2030-01-12 "api-migration: first notes"
roadmap2 1
record "$W2" 2030-01-20.brief-auth.done.md "Brief: auth endpoints" "1.1 Move the auth endpoints" "brief for the executor." "Move the token and refresh endpoints to the new gateway."
commit 2030-01-20 "api-migration: delegated the auth endpoints"
roadmap2 2
record "$W2" 2030-01-27.brief-load-test.WIP.md "Brief: load test" "1.2 Load test the new gateway" "brief for the executor, still being written." "Run the load test at ten times the usual traffic and bring the numbers."
commit 2030-01-27 "api-migration: delegated the load test"
record "$W2" 2030-01-31.auth-moved.done.md "Auth endpoints moved" "1.1 Move the auth endpoints" "result of the [brief](2030-01-20.brief-auth.done.md), done by the executor." "Both endpoints answer on the new gateway; the old ones stay as a fallback."
commit 2030-01-31 "api-migration: result of the auth endpoints"

# ---- work 3: old-inventory (asleep, ten records and no lessons, a date that passed) ------------------------------
W3="$R/work/acme/2029-12-20.old-inventory"
nw inv old-inventory --date 2029-12-20 --title "Old inventory"
cat > "$W3/README.md" <<'EOF'
---
id: 2029-12-20.old-inventory
type: inv
type_history: [inv@2029-12-20]
company: acme
status: active
tickets: []
repos: []
updated: 2030-01-10
---
> **Rules:** this README is the only rewritable doc; nothing else in the work root except `LESSONS.md`.

# Old inventory

## Goal

List every host acme still runs and decide which ones to retire.

## Objectives

| Id | Objective | Done when |
|---|---|---|
| **1** | Inventory | **1.2** The list is reviewed |

## Status

Ten notes so far; nobody has touched it since 2030-01-10.

## In progress

- **1.1** [~] Count the old hosts.

## Next steps

From [ROADMAP/2029-12-20.md](ROADMAP/2029-12-20.md):

- **1.1** Count the old hosts

## Map

| File | What |
|---|---|
| [ROADMAP/2029-12-20.md](ROADMAP/2029-12-20.md) | Current roadmap revision |
EOF
cat > "$W3/ROADMAP/2029-12-20.md" <<'EOF'
# Roadmap — revision 2029-12-20

## New

### 1 · Inventory

- **1.1** [~] Count the old hosts. Every one, with its owner · needs: finish the list (minutes)
- **1.2** Review the list. With Dana Doe ⇢ alice (2030-01-29)
EOF
for n in 1 2 3 4 5 6 7 8 9 10; do
  record "$W3" "2030-01-$(printf '%02d' "$n").note-$n.done.md" "Note $n" "" "a note on the old hosts." "Host group $n counted."
done
commit 2030-01-10 "old-inventory: ten notes"

# ---- work 4: docs-cleanup (paused) --------------------------------------------------------------------------------
W4="$R/work/acme/2030-01-15.docs-cleanup"
nw prj docs-cleanup --date 2030-01-15 --title "Docs cleanup"
{ while IFS= read -r line; do case "$line" in "status: active") echo "status: paused" ;; *) printf '%s\n' "$line" ;; esac; done < "$W4/README.md"; } > "$W4/README.tmp"
mv "$W4/README.tmp" "$W4/README.md"
printf '# Roadmap — revision 2030-01-15\n\n## New\n\n- **1.1** Move the old guides. Into one folder\n' > "$W4/ROADMAP/2030-01-15.md"
commit 2030-01-15 "docs-cleanup: paused"

# ---- one leftover folder, for the alerts ---------------------------------------------------------------------------
mkdir -p "$W1/prompts"; printf 'old prompt\n' > "$W1/prompts/old.md"
commit 2030-01-31 "web-refresh: a leftover folder"

# ---- what GitHub says (the file bin/board-github would write; nothing is read from the network) ----------------------
mkdir -p "$DIR/state/infra-agent-harness/board/github"
cat > "$DIR/state/infra-agent-harness/board/github/alice.json" <<'EOF'
{"schema": 1, "account": "alice", "host": null, "personal": false, "at": "2030-02-01T08:00:00Z", "ok": true,
 "tried_at": "2030-02-01T08:00:00Z", "error": "", "branches_at": "2030-02-01T08:00:00Z",
 "prs": [
  {"url": "https://github.com/acme/web/pull/12", "repo": "acme/web", "number": 12, "title": "New header", "date": "2030-01-20", "draft": false, "review": "required", "checks": "ok", "failing": [], "head": "feat/header"},
  {"url": "https://github.com/acme/web/pull/14", "repo": "acme/web", "number": 14, "title": "New footer", "date": "2030-01-31", "draft": false, "review": "required", "checks": "fail", "failing": ["links"], "head": "feat/footer"}],
 "branches": [
  {"repo": "acme/api", "name": "feat/quota-alerts", "date": "2030-01-18", "subject": "first try at the quota alerts", "places": ["github"], "unpushed": false, "pr": null}],
 "links": {"https://github.com/acme/web/pull/12": "open", "https://github.com/acme/web/pull/14": "open"}}
EOF

# ---- the page, with a fresh check-work review ----------------------------------------------------------------------
"$HARNESS/bin/board" --check --out "$DIR/board.html" >/dev/null
echo "sample works repository: $R"
echo "page: $DIR/board.html"
