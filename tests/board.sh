#!/usr/bin/env bash
# Tests for bin/board (read-only collector and static HTML page of the works repository), in a throwaway repository.
# Checks are strings evaluated by check(): single quotes and variables used only there are intended.
# shellcheck disable=SC2016,SC2034
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source-path=SCRIPTDIR source=lib/portable.sh
. "$ROOT/tests/lib/portable.sh"   # snap, sed_i
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
unset IAH_LANG IAH_REPO IAH_METHOD IAH_OWNER IAH_TODAY
export GIT_AUTHOR_NAME="Dana Doe" GIT_AUTHOR_EMAIL="dana@example.com"
export GIT_COMMITTER_NAME="Dana Doe" GIT_COMMITTER_EMAIL="dana@example.com"
export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=false GIT_CONFIG_KEY_1=core.hooksPath GIT_CONFIG_VALUE_1=/dev/null
export IAH_TODAY=2030-02-01
export XDG_STATE_HOME="$TMP/state"   # the real state is never touched
fail=0
check() { if eval "$2"; then :; else echo "FAIL: $1"; fail=1; fi; }

R="$TMP/repo"; git init -q "$R"; mkdir -p "$R/contexts/acme"
printf 'owner=alice\n' > "$R/.harness.conf"
(cd "$R" && "$ROOT/bin/new-work" acme prj demo --date 2030-01-02 --title "Demo work" >/dev/null)
W="$R/work/acme/2030-01-02.demo"
board() { (cd "$R" && "$ROOT/bin/board" --json "$@" 2>/dev/null); }
J() { board | jq -r "$1"; }   # one jq filter over the document
JC() { board --check | jq -r "$1"; }   # the same, running check-work now

# ROADMAP with every kind of task line
cat > "$W/ROADMAP/2030-01-02.md" <<'RM'
# Roadmap

## What landed since 2030-01-01

- **9.9** Not a task of this revision. ⇢ nobody

## Carried

- ~~**1.1** Finish the base~~ → [r](../RECORD/x.md)
- **1.2** [~] Inventory the clusters. Then the rest. ⇢ alice (2030-01-20)

## New

### 2 · Second

- **2.1** Ask the vendor. ⇢ josé_2-ops
- **2.2** Define the `⇢ <who>` marker. Plain text.
- **2.3.1** Third level task
- **2.4** Bad marker. ⇢ al.ice (2030-01-20)
- **3.1** Antigüedad de las esperas. Días de cada `⇢ <quién>` sin respuesta → [decisión](x.md)
- **3.2** [~] Screen. Only exceptions. ⇢ alice · needs: look at it and approve (minutes)
- **3.3** Buttons. Copy orders → [d](x.md) · needs: build it and show it (one session)
- **3.4** No size. · needs: an answer
- **3.5** Bad size. · needs: something (soon)
- **3.6** Code span. Write `· needs: x (minutes)` in the docs.
- **3.7** Twice. · needs: first (minutes) · needs: second (several days)
- **3.8** With date. ⇢ bob (2030-02-03) · needs: reply (several days)
- **3.9** In Spanish. · falta: verla (una sesión)

## Blocked

- **2.5** Waiting for the key. ⇢ bob (2030-02-03)

## Dropped

- ~~**2.6** Old idea~~ — not needed
- **2.7** Unstruck dropped. ⇢ alice
RM
cat > "$W/README.md" <<'RD'
---
id: 2030-01-02.demo
type: prj
company: acme
status: active
tickets: [ACME-1, "ACME-2"]
repos:
  - acme/app
  - acme/infra
updated: 2030-01-15
---
# Demo work

## Goal

First paragraph of the goal
on two lines.

Second paragraph.

## Objectives

| Id | Objective | Done when |
|---|---|---|
| **1** | Base | **1.1** Base finished |
| **2** | Vendor | **2.1** Answer received |
| **2.1** | Sub objective | **2.2** x |

## Status

Old status paragraph.

Last status paragraph,
wrapped.

## In progress

- **1.2** Inventory the clusters
  with a continuation
  - a sub item that is not top level
- Second item

## Next steps

- **2.1** Ask the vendor
- **2.5** Unblock

## Constraints

- none
RD
mkdir -p "$W/RECORD"
printf '# Cluster inventory\n\n**Task:** 1.2 Inventory the clusters\n\nbody\n' > "$W/RECORD/2030-01-10.inventory.WIP.md"
printf '# Vendor answer\r\n\r\nno task line here\r\n' > "$W/RECORD/2030-01-12.vendor.done.md"
printf -- '- one\n- two\n  - nested\n- three\n' > "$W/LESSONS.md"

# a second, minimal work without README sections, ROADMAP or records, plus a legacy one with CRLF
(cd "$R" && "$ROOT/bin/new-work" acme inc bare --date 2029-12-01 >/dev/null 2>&1)
B="$R/work/acme/2029-12-01.bare"; rm -rf "$B/ROADMAP" "$B/RECORD"; printf -- '---\nstatus: closed\nupdated: 2029-12-05\n---\n# Bare\n' > "$B/README.md"
mkdir -p "$R/work/acme/legacy-thing"; printf -- '---\r\nstatus: paused\r\n---\r\n# Legacy\r\n\r\n## Goal\r\n\r\nDo it.\r\n\r\n## In progress\r\n\r\n- Nothing yet.\r\n- Nothing.\r\n- NADA.\r\n- Nada todavía\r\n- Ninguno\r\n\r\n## Next steps\r\n\r\n- —\r\n- Nothing\r\n' > "$R/work/acme/legacy-thing/README.md"

# ---- without git history (frontmatter fallback) -------------------------------------------
check "json: valid"                  'board | jq -e . >/dev/null'
check "top: schema and today"        '[ "$(J ".schema, .today" | tr "\n" " ")" = "1 2030-02-01 " ]'
check "top: owner, language, executor word, dormant" '[ "$(J "[.owner,.language,.executor_word,.dormant_days]|join(\",\")")" = "alice,en,executor,15" ]'
check "top: generated_at ISO with offset" 'J .generated_at | grep -Eq "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}(Z|[+-][0-9]{2}:[0-9]{2})$"'
check "repo: no commits -> nulls"    '[ "$(J "[.repo.name,(.repo.commit|tostring),(.repo.commit_date|tostring)]|join(\",\")")" = "repo,null,null" ]'
check "works: three, no commits"     '[ "$(J ".works|length")" = 3 ] && [ "$(J ".commits|length")" = 0 ]'
check "work: path, context, slug, date" '[ "$(J ".works[]|select(.slug==\"demo\")|[.path,.context,.id,.date]|join(\",\")")" = "work/acme/2030-01-02.demo,acme,2030-01-02.demo,2030-01-02" ]'
check "work: title, type, status, updated" '[ "$(J ".works[]|select(.slug==\"demo\")|[.title,.type,.status,.updated]|join(\",\")")" = "Demo work,prj,active,2030-01-15" ]'
check "work: tickets and repos (flow and block lists)" '[ "$(J ".works[]|select(.slug==\"demo\")|(.tickets+.repos)|join(\",\")")" = "ACME-1,ACME-2,acme/app,acme/infra" ]'
check "work: goal is the first paragraph" '[ "$(J ".works[]|select(.slug==\"demo\")|.goal")" = "First paragraph of the goal on two lines." ]'
check "work: status_text is the last paragraph" '[ "$(J ".works[]|select(.slug==\"demo\")|.status_text")" = "Last status paragraph, wrapped." ]'
check "work: in_progress top-level items only" '[ "$(J ".works[]|select(.slug==\"demo\")|.in_progress|join(\"|\")")" = "**1.2** Inventory the clusters with a continuation|Second item" ]'
check "work: next_steps"             '[ "$(J ".works[]|select(.slug==\"demo\")|.next_steps|length")" = 2 ]'
check "in_progress: placeholders (Nothing, Nothing., Nada, Ninguno...) skipped" '[ "$(J ".works[]|select(.id==\"legacy-thing\")|(.in_progress|length)+(.next_steps|length)")" = 0 ]'
check "objectives: table rows, ids without **" '[ "$(J ".works[]|select(.slug==\"demo\")|.objectives|map(.id)|join(\",\")")" = "1,2,2.1" ] && [ "$(J ".works[]|select(.slug==\"demo\")|.objectives[0]|[.name,.criterion]|join(\"|\")")" = "Base|**1.1** Base finished" ]'
T() { J ".works[]|select(.slug==\"demo\")|.roadmap.tasks[]|select(.id==\"$1\")|$2"; }
check "roadmap: file"                '[ "$(J ".works[]|select(.slug==\"demo\")|.roadmap.file")" = "ROADMAP/2030-01-02.md" ]'
check "tasks: landed section skipped" '[ "$(T 9.9 .id)" = "" ]'
check "tasks: struck is done, name, no ~~" '[ "$(T 1.1 "[.state,.name,.section]|join(\",\")")" = "done,Finish the base,Carried" ] && ! T 1.1 .text | grep -q "~~"'
check "tasks: [~] is doing, no marker in text" '[ "$(T 1.2 "[.state,.name]|join(\",\")")" = "doing,Inventory the clusters" ] && ! T 1.2 .text | grep -q "\[~\]"'
check "tasks: text keeps markdown"   '[ "$(T 1.1 .text)" = "Finish the base → [r](../RECORD/x.md)" ]'
check "tasks: objective from id"     '[ "$(T 2.3.1 .objective)" = 2 ] && [ "$(T 2.3.1 .state)" = open ]'
check "waiting: with date"           '[ "$(T 1.2 "[.waiting.who,.waiting.date]|join(\",\")")" = "alice,2030-01-20" ]'
check "waiting: no date -> null, accented who" '[ "$(T 2.1 "[.waiting.who,(.waiting.date|tostring)]|join(\",\")")" = "josé_2-ops,null" ]'
check "waiting: marker in a code span is none" '[ "$(T 2.2 ".waiting|tostring")" = null ]'
check "waiting: invalid who -> null"  '[ "$(T 2.4 ".waiting|tostring")" = null ]'
check "waiting: Blocked section"     '[ "$(T 2.5 "[.section,.waiting.who,.waiting.date]|join(\",\")")" = "Blocked,bob,2030-02-03" ]'
check "waiting: done task has none"  '[ "$(T 1.1 ".waiting|tostring")" = null ]'
check "tasks: Dropped keeps its section" '[ "$(T 2.6 "[.section,.state]|join(\",\")")" = "Dropped,dropped" ] && [ "$(T 2.7 "[.section,.state,(.waiting|tostring)]|join(\",\")")" = "Dropped,dropped,null" ]'
check "tasks: eighteen in the revision" '[ "$(J ".works[]|select(.slug==\"demo\")|.roadmap.tasks|length")" = 18 ]'
R2() { J ".works[]|select(.slug==\"demo\")|.records[]|select(.slug==\"$1\")|$2"; }
check "records: WIP with task line"  '[ "$(R2 inventory "[.file,.date,.state,.title,.task]|join(\",\")")" = "RECORD/2030-01-10.inventory.WIP.md,2030-01-10,WIP,Cluster inventory,1.2" ]'
check "records: done, CRLF, no task"  '[ "$(R2 vendor "[.state,.title,(.task|tostring)]|join(\",\")")" = "done,Vendor answer,null" ]'
check "lessons: top-level items"     '[ "$(J ".works[]|select(.slug==\"demo\")|.lessons")" = 3 ] && [ "$(J ".works[]|select(.slug==\"bare\")|.lessons")" = 0 ]'
check "missing sections: nulls and empties" '[ "$(J ".works[]|select(.slug==\"bare\")|[(.roadmap|tostring),(.records|length),.goal,.status_text,(.objectives|length)]|join(\",\")")" = "null,0,,,0" ]'
check "legacy folder: CRLF, no date"  '[ "$(J ".works[]|select(.id==\"legacy-thing\")|[.slug,(.date|tostring),.status,.title,.goal]|join(\",\")")" = "legacy-thing,null,paused,Legacy,Do it." ]'
check "no git: last_change from updated" '[ "$(J ".works[]|select(.slug==\"demo\")|[.last_change,.days_idle]|join(\",\")")" = "2030-01-15,17" ]'
check "no git: no updated -> null"   '[ "$(J ".works[]|select(.id==\"legacy-thing\")|[(.last_change|tostring),(.days_idle|tostring)]|join(\",\")")" = "null,null" ]'
check "check: parsed from check-work" '[ "$(JC ".check|type")" = array ] && [ "$(JC "[.check[]|select(.level!=\"ERROR\" and .level!=\"WARN\")]|length")" = 0 ] && [ "$(JC ".check|length")" -ge 1 ]'
check "check: waiting warning included" 'JC ".check[]|select(.level==\"WARN\")|.message" | grep -q "must be followed by one <who>"'

# ---- with git ------------------------------------------------------------------------------
(cd "$R" && git add -A && GIT_AUTHOR_DATE="2030-01-20T10:00:00" GIT_COMMITTER_DATE="2030-01-20T10:00:00" git commit -q -m "Open the works" -m "Task: demo 1.1 Finish the base
Tarea: demo 1.2 Inventory the clusters")
echo "more" >> "$W/LESSONS.md"
(cd "$R" && git add -A && GIT_AUTHOR_DATE="2030-01-28T10:00:00" GIT_COMMITTER_DATE="2030-01-28T10:00:00" git commit -q -m "Plain commit, no trailer")
printf '\nextra\n' >> "$B/README.md"
(cd "$R" && git add -A && GIT_AUTHOR_DATE="2029-12-20T10:00:00" GIT_COMMITTER_DATE="2029-12-20T10:00:00" git commit -q -m "Old commit")
check "git: valid and repo fields"   'board | jq -e . >/dev/null && [ "$(J ".repo.commit_date")" = 2029-12-20 ] && [ -n "$(J .repo.commit)" ] && [ "$(J .repo.branch)" != null ]'
check "git: last_change and days_idle" '[ "$(J ".works[]|select(.slug==\"demo\")|[.last_change,.days_idle]|join(\",\")")" = "2030-01-28,4" ] && [ "$(J ".works[]|select(.slug==\"bare\")|[.last_change,.days_idle]|join(\",\")")" = "2029-12-20,43" ]'
check "git: commits in the window, newest first" '[ "$(J ".commits|map(.date)|join(\",\")")" = "2030-01-28,2030-01-20" ]'
check "git: trailers (both words)"   '[ "$(J ".commits[1].tasks|join(\"|\")")" = "demo 1.1 Finish the base|demo 1.2 Inventory the clusters" ] && [ "$(J ".commits[0].tasks|length")" = 0 ] && [ "$(J ".commits[1].subject")" = "Open the works" ]'
check "git: window follows IAH_TODAY" '[ "$(IAH_TODAY=2030-03-30 J ".commits|length")" = 0 ] && [ "$(IAH_TODAY=2030-03-30 J ".works[]|select(.slug==\"demo\")|.days_idle")" = 61 ]'
printf 'language=es\n' >> "$R/.harness.conf"
check "language: es word and trailers" '[ "$(J ".language + \",\" + .executor_word")" = "es,ejecutor" ] && [ "$(J ".commits[1].tasks|length")" = 2 ]'
sed -i.bak '/^language=/d' "$R/.harness.conf" && rm -f "$R/.harness.conf.bak"

# ---- code spans and the needs field ----------------------------------------------------------
check "codespan: ⇢ in a span is not a marker, text complete" '[ "$(T 3.1 ".waiting|tostring")" = null ] && [ "$(T 3.1 .name)" = "Antigüedad de las esperas" ] && [ "$(T 3.1 .text)" = "Antigüedad de las esperas. Días de cada \`⇢ <quién>\` sin respuesta → [decisión](x.md)" ] && [ "$(T 3.1 ".needs|tostring")" = null ]'
check "needs: with marker and size"  '[ "$(T 3.2 "[.waiting.who,.needs.text,.needs.size,.state]|join(\"|\")")" = "alice|look at it and approve|minutes|doing" ]'
check "needs: not left in the text"  '[ "$(T 3.2 .text)" = "Screen. Only exceptions. ⇢ alice" ] && [ "$(T 3.3 .text)" = "Buttons. Copy orders → [d](x.md)" ] && ! T 3.4 .text | grep -q "needs:" && ! T 3.8 .text | grep -q "needs:"'
check "needs: with link, one session" '[ "$(T 3.3 "[(.waiting|tostring),.needs.text,.needs.size]|join(\"|\")")" = "null|build it and show it|session" ]'
check "needs: without size is null"  '[ "$(T 3.4 "[.needs.text,(.needs.size|tostring)]|join(\"|\")")" = "an answer|null" ] && [ "$(T 3.4 .name)" = "No size" ]'
check "needs: unknown size stays in the text, size null" '[ "$(T 3.5 "[.needs.text,(.needs.size|tostring)]|join(\"|\")")" = "something (soon)|null" ]'
check "needs: field inside a code span is text" '[ "$(T 3.6 ".needs|tostring")" = null ] && T 3.6 .text | grep -q "needs: x"'
check "needs: last occurrence wins"  '[ "$(T 3.7 "[.needs.text,.needs.size]|join(\"|\")")" = "second|days" ] && [ "$(T 3.7 .text)" = "Twice. · needs: first (minutes)" ]'
check "needs: waiting date kept"     '[ "$(T 3.8 "[.waiting.who,.waiting.date,.needs.text,.needs.size]|join(\"|\")")" = "bob|2030-02-03|reply|days" ]'
check "needs: tasks without the field have null" '[ "$(T 1.2 ".needs|tostring")" = null ] && [ "$(T 1.1 ".needs|tostring")" = null ]'
check "needs: en repository ignores the es word" '[ "$(T 3.9 ".needs|tostring")" = null ]'
printf 'language=es\n' >> "$R/.harness.conf"
check "needs: es word and size key"  '[ "$(T 3.9 "[.needs.text,.needs.size]|join(\"|\")")" = "verla|session" ] && [ "$(T 3.9 .text)" = "In Spanish." ] && [ "$(T 3.3 ".needs|tostring")" = null ]'
sed -i.bak '/^language=/d' "$R/.harness.conf" && rm -f "$R/.harness.conf.bak"

# ---- read-only, usage, resolution ----------------------------------------------------------
before="$(snap "$R")"; board >/dev/null; after="$(snap "$R")"
check "read-only: nothing written in the repo" '[ "$before" = "$after" ]'
check "usage: unknown option -> exit 2"  '(cd "$R" && "$ROOT/bin/board" --nope >/dev/null 2>&1; [ $? = 2 ])'
check "usage: --out needs a value -> exit 2" '(cd "$R" && "$ROOT/bin/board" --out >/dev/null 2>&1; [ $? = 2 ])'
check "usage: --help -> exit 0"        '(cd "$R" && "$ROOT/bin/board" --help 2>&1 | grep -q "^usage: board ")'
check "IAH_REPO resolves the repo"     '[ "$(cd "$TMP" && IAH_REPO="$R" "$ROOT/bin/board" --json | jq -r .repo.name)" = repo ]'
check "cwd resolves the repo"          '[ "$(cd "$W/RECORD" && "$ROOT/bin/board" --json | jq -r .repo.name)" = repo ]'
E="$TMP/empty"; mkdir -p "$E"
check "empty folder: valid, no works"  '[ "$(IAH_REPO="$E" "$ROOT/bin/board" --json | jq -e ".works|length")" = 0 ]'
check "git failing is not fatal"       '(cd "$R" && PATH="$TMP/nogit:$PATH" "$ROOT/bin/board" --json | jq -e . >/dev/null)'
check "--no-check: check is empty"      '[ "$(cd "$R" && "$ROOT/bin/board" --json --no-check | jq -e ".check|length")" = 0 ]'
check "board survives check-work errors" '(printf "x\n" > "$R/work/acme/2030-01-02.demo/stray-file.md"; board --check | jq -e ".check|map(select(.level==\"ERROR\"))|length>0" >/dev/null)'

# ---- check-work apart: the stored review ------------------------------------------------------
CF="$XDG_STATE_HOME/infra-agent-harness/board/check.json"
mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }
CI() { board "$@" | jq -c '.check_info|[.source,.stale]'; }
check "review: --check writes check.json, file 600, dir 700" '[ -s "$CF" ] && [ "$(mode "$CF")" = 600 ] && [ "$(mode "$(dirname "$CF")")" = 700 ] && [ "$(ls -A "$(dirname "$CF")" | grep -c "^\.check\.")" = 0 ]'
check "review: cache content (schema, root, commit, check)" 'jq -e --arg r "$R" ".schema==1 and .repo_root==\$r and (.generated_at|test(\"^[0-9]{4}-\")) and (.check|length>0) and (.commit|test(\"^[0-9a-f]{40}\$\"))" "$CF" >/dev/null'
check "review: --check info is source run" '[ "$(CI --check)" = "[\"run\",false]" ] || [ "$(CI --check)" = "[\"run\",true]" ]'
check "review: default reads the cache, no check-work" '[ "$(board | jq -r ".check_info.source")" = cache ] && [ "$(board | jq ".check|length")" = "$(jq ".check|length" "$CF")" ] && [ "$(board | jq -r ".check_info.at")" = "$(jq -r .generated_at "$CF")" ]'
check "review: default does not run check-work" '(cp "$CF" "$TMP/cf.bak"; PATH="$TMP/nocw:$PATH"; mkdir -p "$TMP/nocw"; board | jq -e ".check|length>0" >/dev/null && cmp -s "$CF" "$TMP/cf.bak")'
(cd "$R" && git add -A && GIT_AUTHOR_DATE="2030-01-29T10:00:00" GIT_COMMITTER_DATE="2030-01-29T10:00:00" git commit -q -m "Settle the stray file")
check "review: --check on a clean tree is not stale" '[ "$(CI --check)" = "[\"run\",false]" ] && [ "$(CI)" = "[\"cache\",false]" ]'
printf 'y\n' > "$R/work/acme/2030-01-02.demo/NOTES-old.txt"; sleep 1; board --check >/dev/null
check "review: untracked file older than the review is not stale" '[ "$(CI)" = "[\"cache\",false]" ]'
sleep 1; printf 'y\n' > "$R/work/acme/2030-01-02.demo/NOTES-tmp.txt"
check "review: file changed after the review is stale" '[ "$(CI)" = "[\"cache\",true]" ]'
sleep 1; rm -f "$R/work/acme/2030-01-02.demo/NOTES-tmp.txt" "$R/work/acme/2030-01-02.demo/NOTES-old.txt"; board --check >/dev/null
check "review: fresh again after a new review" '[ "$(CI)" = "[\"cache\",false]" ]'
(cd "$R" && git commit -q --allow-empty -m "Empty commit after the review")
check "review: a commit without file changes is not stale" '[ "$(CI)" = "[\"cache\",false]" ] && [ "$(board | jq -r ".check_info.commit")" != "$(cd "$R" && git rev-parse HEAD)" ]'
check "review: --no-check is source off, no data" '[ "$(CI --no-check)" = "[\"off\",false]" ] && [ "$(board --no-check | jq ".check|length")" = 0 ]'
check "review: --no-check leaves the cache alone" '[ "$(jq -r .commit "$CF")" != "$(cd "$R" && git rev-parse HEAD)" ]'
cp "$CF" "$TMP/cf.good"
jq '.repo_root="/elsewhere/repo"' "$TMP/cf.good" > "$CF"
check "review: repo_root mismatch is ignored" '[ "$(board | jq -c "[.check_info.source,(.check|length)]")" = "[\"none\",0]" ]'
printf 'not json {' > "$CF"
check "review: invalid cache is ignored, no failure" '[ "$(board | jq -c "[.check_info.source,(.check|length)]")" = "[\"none\",0]" ] && (cd "$R" && "$ROOT/bin/board" --out "$TMP/bad.html" >/dev/null 2>&1; [ $? = 0 ])'
printf '{"repo_root":"%s","check":"nope"}' "$R" > "$CF"
check "review: cache with a wrong shape is ignored" '[ "$(board | jq -r ".check_info.source")" = none ]'
rm -f "$CF"
check "review: no cache -> source none, empty check" '[ "$(board | jq -c "[.check_info.source,.check_info.at,(.check|length)]")" = "[\"none\",null,0]" ]'
check "review: --check recreates a missing cache" '(board --check >/dev/null; [ "$(mode "$CF")" = 600 ])'
check "usage: --check is documented" '(cd "$R" && "$ROOT/bin/board" --help 2>&1 | grep -q -- "--check")'
rm -f "$CF"

# ---- the HTML page ---------------------------------------------------------------------------
D="$XDG_STATE_HOME/infra-agent-harness/board"; H="$D/index.html"
page() { (cd "$R" && "$ROOT/bin/board" --no-check "$@" 2>/dev/null); }
json_of() { sed -n '/<script type="application\/json" id="board-data">/,/<\/script>/p' "$1" | sed '1d;$d'; }
# a work whose title tries to close the script tag, plus the two JS line separators
mkdir -p "$R/work/acme/2030-01-09.xss"
printf -- '---\nstatus: active\n---\n# </script><script>alert(1)</script> <!-- x \xe2\x80\xa8 y \xe2\x80\xa9 z\n' > "$R/work/acme/2030-01-09.xss/README.md"
check "page: default path is printed and written" '[ "$(page)" = "$H" ] && [ -s "$H" ]'
check "page: dir 700, file 600"       '[ "$(mode "$D")" = 700 ] && [ "$(mode "$H")" = 600 ] && [ "$(mode "$XDG_STATE_HOME/infra-agent-harness")" = 700 ]'
check "page: no temp files left"      '[ "$(ls -A "$D" | grep -v "^check.json$" | wc -l | tr -d " ")" = 1 ]'
check "page: data is valid JSON, same as --json" '[ "$(json_of "$H" | jq -S -c "del(.generated_at)")" = "$(cd "$R" && "$ROOT/bin/board" --json --no-check | jq -S -c "del(.generated_at)")" ]'
check "page: hostile title cannot close the tag" '[ "$(grep -c "</script>" "$H")" = 2 ] && ! grep -q "<script>alert" "$H" && ! grep -q "<!-- x" "$H"'
check "page: hostile title survives intact in the data" '[ "$(json_of "$H" | jq -r ".works[]|select(.slug==\"xss\")|.title" | cut -c1-41)" = "</script><script>alert(1)</script> <!-- x" ]'
check "page: U+2028/2029 are escaped"  '! grep -q "$(printf "\xe2\x80\xa8")" "$H" && ! grep -q "$(printf "\xe2\x80\xa9")" "$H"'
check "page: CSP meta present"         'grep -q "http-equiv=\"Content-Security-Policy\" content=\"default-src '"'"'none'"'"'; style-src '"'"'unsafe-inline'"'"'; script-src '"'"'unsafe-inline'"'"'; img-src data:; base-uri '"'"'none'"'"'; form-action '"'"'none'"'"'\"" "$H"'
check "template: no http(s) URLs"      '! grep -Eq "https?://" "$ROOT/assets/board/board.html"'
check "template: no dangerous DOM sinks" '! grep -Eq "innerHTML|outerHTML|insertAdjacentHTML|document\.write|eval\(|new Function" "$ROOT/assets/board/board.html"'
check "template: JS reload and visibility" 'grep -q "setTimeout\|setInterval" "$ROOT/assets/board/board.html" && grep -q "visibilityState" "$ROOT/assets/board/board.html" && ! grep -qi "http-equiv=.refresh" "$ROOT/assets/board/board.html"'
echo OLD > "$H"; chmod 644 "$H"
check "page: rewrite replaces the old file, mode back to 600" 'page >/dev/null && ! grep -q OLD "$H" && [ "$(mode "$H")" = 600 ]'
check "page: read-only on the works repo" 'b2="$(snap "$R")"; page >/dev/null; [ "$b2" = "$(snap "$R")" ]'
O="$TMP/other/dir/page.html"
check "--out: writes there and prints it" '[ "$(page --out "$O")" = "$O" ] && [ -s "$O" ] && [ "$(mode "$O")" = 600 ] && [ "$(mode "$TMP/other/dir")" = 700 ]'
check "--out: nothing new in the default dir" '[ "$(ls -A "$D" | grep -v "^check.json$" | wc -l | tr -d " ")" = 1 ]'
check "--json still prints JSON, writes no page" 'rm -f "$O"; [ "$(cd "$R" && "$ROOT/bin/board" --json --no-check | jq -r .schema)" = 1 ] && [ ! -e "$O" ]'
check "--check on a page: check data in the page" '(cd "$R" && "$ROOT/bin/board" --check --out "$TMP/c.html" >/dev/null 2>&1; json_of "$TMP/c.html" | jq -e "(.check|length>0) and .check_info.source==\"run\"" >/dev/null)'
# --open with stub openers that fail: never fails; and with none at all
mkdir -p "$TMP/stubs"
for s in explorer.exe open xdg-open; do printf '#!/bin/sh\necho "$@" >> "%s/opened"\nexit 1\n' "$TMP" > "$TMP/stubs/$s"; chmod +x "$TMP/stubs/$s"; done
printf '#!/bin/sh\necho "C:\\\\fake"\n' > "$TMP/stubs/wslpath"; chmod +x "$TMP/stubs/wslpath"
check "--open: failing opener is not an error" '(cd "$R" && PATH="$TMP/stubs:$PATH" "$ROOT/bin/board" --no-check --open --out "$TMP/o.html" >/dev/null 2>&1; [ $? = 0 ]) && [ -s "$TMP/opened" ]'
mkdir -p "$TMP/min"
for c in bash jq awk git date sed grep head tail cat cut mktemp mkdir chmod mv rm dirname basename readlink uname tr sort printf ls wc; do p="$(command -v "$c" 2>/dev/null)"; [ -n "$p" ] && ln -sf "$p" "$TMP/min/$c"; done
check "--open: no opener at all is not an error" '(cd "$R" && PATH="$TMP/min" "$(command -v bash)" "$ROOT/bin/board" --no-check --open --out "$TMP/n.html" >/dev/null 2>&1; [ $? = 0 ]) && [ -s "$TMP/n.html" ]'

# a long history behind the window: the collector stops reading git log early (git gets SIGPIPE), the build must still work
R2="$TMP/longhist"; git init -q "$R2"; printf 'owner=alice\n' > "$R2/.harness.conf"; mkdir -p "$R2/contexts/acme"
awk 'BEGIN { for (i = 1; i <= 4000; i++) {
  printf "commit refs/heads/main\ncommitter Dana Doe <dana@example.com> %d +0000\ndata <<EOM\nOld padding commit number %d with a long enough subject line\nEOM\n", 1861920000 + i, i
  printf "M 644 inline pad.txt\ndata <<EOM\n%d\nEOM\n\n", i } }' | (cd "$R2" && git fast-import --quiet) && (cd "$R2" && git checkout -q -f main)
(cd "$R2" && "$ROOT/bin/new-work" acme prj recent --date 2030-01-30 --title "Recent work" >/dev/null && git add -A \
  && GIT_AUTHOR_DATE="2030-01-30T10:00:00" GIT_COMMITTER_DATE="2030-01-30T10:00:00" git commit -q -m "Start the recent work")
check "long history: --json works and finds the work" '[ "$(cd "$R2" && "$ROOT/bin/board" --json --no-check 2>/dev/null | jq -r ".works[0].last_change")" = 2030-01-30 ]'
check "long history: the page is built" '(cd "$R2" && "$ROOT/bin/board" --no-check --out "$TMP/long.html" >/dev/null 2>&1) && [ -s "$TMP/long.html" ]'

# ---- since when each task has been waiting (history of the ROADMAPs) --------------------------
R3="$TMP/waits"; git init -q "$R3"; printf 'owner=alice\n' > "$R3/.harness.conf"; mkdir -p "$R3/contexts/acme"
(cd "$R3" && "$ROOT/bin/new-work" acme prj waits --date 2030-01-03 --title "Waits" >/dev/null)
W3="$R3/work/acme/2030-01-03.waits"; rm -f "$W3"/ROADMAP/*.md "$W3"/RECORD/*.md
cm() { (cd "$R3" && git add -A && GIT_AUTHOR_DATE="${1}T10:00:00" GIT_COMMITTER_DATE="${3:-$1}T10:00:00" git commit -q -m "$2"); }
cat > "$W3/ROADMAP/2030-01-05.md" <<'RM'
## New
- **1.1** Text kept. ⇢ bob
- **1.2** Who changes. ⇢ bob
- **1.3** Only the case changes. ⇢ carol
- **1.4** Marker removed, then back. ⇢ bob
- **1.5** Struck, then open again. ⇢ bob
- **1.6** A marker in code only: `⇢ erin`
RM
cm 2030-01-05 "First revision" 2030-01-06
sed_i -e 's/Text kept. ⇢ bob/Text edited, see `⇢ zed`. ⇢ bob (2030-03-01) · needs: an answer (minutes)/' \
  -e 's/Who changes. ⇢ bob/Who changes. ⇢ carol/' -e 's/⇢ carol$/⇢ CAROL/' -e 's/Marker removed, then back. ⇢ bob/Marker removed, then back./' \
  -e 's/- \*\*1.5\*\* Struck, then open again. ⇢ bob/- ~~**1.5** Struck, then open again.~~/' "$W3/ROADMAP/2030-01-05.md"
cm 2030-01-10 "Edit the lines"
cat > "$W3/ROADMAP/2030-01-15.md" <<'RM'
## What landed since 2030-01-05

- **1.1** Half of it

## New
- **1.1** Text edited again. ⇢ bob
- **1.2** Who changes. ⇢ carol
- **1.3** Only the case changes. ⇢ Carol
- **1.4** Marker removed, then back. ⇢ bob
- **1.5** Struck, then open again. ⇢ bob
- **1.6** A marker in code only: `⇢ erin` ⇢ erin
RM
cm 2030-01-15 "New revision"
S() { (cd "$R3" && "$ROOT/bin/board" --json --no-check 2>/dev/null) | jq -r --arg id "$1" '.works[].roadmap.tasks[]|select(.id==$id)|.waiting|if . == null then "none" else (.since|tostring) end'; }
all_since() { for i in 1.1 1.2 1.3 1.4 1.5 1.6; do printf '%s ' "$(S "$i")"; done; }
WANT="2030-01-05 2030-01-10 2030-01-05 2030-01-15 2030-01-15 2030-01-15 "
check "since: kept on edits and new revisions, restarts on a new who, a removed or struck marker; author date" '[ "$(all_since)" = "$WANT" ]'
for kv in diff.noprefix=true diff.mnemonicPrefix=true color.ui=always color.diff=always log.showSignature=true diff.external=false log.showRoot=false diff.context=5 diff.interHunkContext=9 log.date=relative; do
  git -C "$R3" config "${kv%%=*}" "${kv#*=}"
done
check "since: a hostile git configuration does not change it" '[ "$(all_since)" = "$WANT" ]'
sed_i 's/Who changes. ⇢ carol/Who changes. ⇢ dave/' "$W3/ROADMAP/2030-01-15.md"
printf -- '- **1.7** Not committed. ⇢ bob\n' >> "$W3/ROADMAP/2030-01-15.md"
check "since: null when the current who is not committed" '[ "$(S 1.2)" = null ] && [ "$(S 1.7)" = null ] && [ "$(S 1.1)" = 2030-01-05 ]'
cp -R "$R3" "$TMP/waits-nogit"; rm -rf "$TMP/waits-nogit/.git"
check "since: null without git" '[ "$(IAH_REPO="$TMP/waits-nogit" "$ROOT/bin/board" --json --no-check | jq -c "[.works[].roadmap.tasks[].waiting|select(.)|[has(\"since\"),.since]]|unique")" = "[[true,null]]" ]'

# ---- last change of the README and of the current ROADMAP, delegation -----------------------
D3() { (cd "$R3" && "$ROOT/bin/board" --json --no-check 2>/dev/null) | jq -r "$1"; }
check "dates: README and current ROADMAP" '[ "$(D3 ".works[0]|[.readme_last_change,.roadmap_last_change]|join(\",\")")" = "2030-01-05,2030-01-15" ]'
printf '\nmore\n' >> "$W3/README.md"; cm 2030-01-20 "Touch the README"
check "dates: follow the README" '[ "$(D3 ".works[0].readme_last_change")" = 2030-01-20 ]'
check "dates: null when not committed or without git" '[ "$(IAH_REPO="$TMP/waits-nogit" "$ROOT/bin/board" --json --no-check | jq -c ".works[0]|[has(\"readme_last_change\"),has(\"roadmap_last_change\"),.readme_last_change,.roadmap_last_change]")" = "[true,true,null,null]" ]'
DG() { D3 '.delegation|tostring'; }
check "delegation: off without the module" '[ "$(DG)" = false ]'
printf 'owner=alice\nmodules=evidence,architect-executor\n' > "$R3/.harness.conf"
check "delegation: on with architect-executor" '[ "$(DG)" = true ]'
printf 'owner=alice\nmodules=two-machine\n' > "$R3/.harness.conf"
check "delegation: the old module name counts" '[ "$(DG)" = true ]'

# ---- the pull command the page copies: only with an upstream, valid in a shell ----------------
PC() { (cd "$1" && HOME="$2" "$ROOT/bin/board" --json --no-check 2>/dev/null) | jq -r '.repo.pull|tostring'; }
check "pull: null without an upstream" '[ "$(PC "$R3" "$TMP")" = null ]'
git init -q --bare "$TMP/remote.git"; mkdir -p "$TMP/my home"
git -C "$R3" push -q "$TMP/remote.git" HEAD:refs/heads/main 2>/dev/null; git -C "$TMP/remote.git" symbolic-ref HEAD refs/heads/main
git clone -q "$TMP/remote.git" "$TMP/up" && git clone -q "$TMP/remote.git" "$TMP/my home/two words"
check "pull: short path under the home" '[ "$(PC "$TMP/up" "$TMP")" = "cd ~/up && git pull --ff-only" ]'
check "pull: full path outside the home" '[ "$(PC "$TMP/up" "$TMP/my home")" = "cd $TMP/up && git pull --ff-only" ]'
cm 2030-01-25 "New commit"; git -C "$R3" push -q "$TMP/remote.git" HEAD:refs/heads/main 2>/dev/null
check "pull: a path with spaces works when pasted" '(cd "$TMP" && HOME="$TMP/my home" bash -c "$(PC "$TMP/my home/two words" "$TMP/my home")") >/dev/null 2>&1 && [ "$(git -C "$TMP/my home/two words" log -1 --format=%s)" = "New commit" ]'

# ---- pull request links in the task lines (no network, no gh) --------------------------------
R4="$TMP/prs"; git init -q "$R4"; mkdir -p "$R4/contexts/acme"; printf 'owner=alice\n' > "$R4/.harness.conf"
(cd "$R4" && "$ROOT/bin/new-work" acme prj prs --date 2030-01-03 --title "Prs" >/dev/null)
W4="$R4/work/acme/2030-01-03.prs"; rm -f "$W4"/ROADMAP/*.md "$W4"/RECORD/*.md
cat > "$W4/ROADMAP/2030-01-05.md" <<'RM'
## New
- **1.1** One link. Fix it → [PR](https://github.com/acme/web/pull/12) ⇢ bob (2030-02-03)
- **1.2** Link in code only: `https://github.com/acme/web/pull/13` end
- **1.3** Two PR. https://github.com/acme/api/pull/7 and https://github.com/acme/web/pull/8, again https://github.com/acme/api/pull/7
- ~~**1.4** Struck. https://github.com/acme/web/pull/9~~ → [r](x.md)
- **1.5** No URL: PR #12 and PR-A of acme/web
- **1.6** A code span and a link. `https://github.com/acme/web/pull/20` then https://github.com/acme/web/pull/21. · needs: merge it (minutes)
- **1.7** Not a PR. https://github.com/acme/web/issues/5 and https://github.com/acme/web/pull/x and https://example.com/acme/web/pull/6
- **1.8** Marked. https://github.com/acme/web/pull/30 (merged) and [PR](https://github.com/acme/web/pull/31) (Merged) and https://github.com/acme/web/pull/32 (mezclada) ⇢ bob · needs: the next one (minutes)
- **1.9** Not marked. https://github.com/acme/web/pull/33 (not merged) and https://github.com/acme/web/pull/34 merged and https://github.com/acme/web/pull/35 `(merged)`
- **1.10** Marked in another task. https://github.com/acme/web/pull/30 and https://github.com/acme/web/pull/36
RM
P4() { (cd "$R4" && "$ROOT/bin/board" --json --no-check 2>/dev/null) | jq -r "$1"; }
check "prs: one link gives url, repo and number" '[ "$(P4 ".works[0].roadmap.tasks[]|select(.id==\"1.1\")|.prs|tojson")" = "[{\"url\":\"https://github.com/acme/web/pull/12\",\"repo\":\"acme/web\",\"number\":12,\"merged\":false,\"state\":null}]" ]'
check "prs: a link in a code span is text" '[ "$(P4 ".works[0].roadmap.tasks[]|select(.id==\"1.2\")|.prs|length")" = 0 ]'
check "prs: two PR in a task, in order, without repeats" '[ "$(P4 ".works[0].roadmap.tasks[]|select(.id==\"1.3\")|.prs|map(.repo+\"#\"+(.number|tostring))|join(\",\")")" = "acme/api#7,acme/web#8" ]'
check "prs: a struck task still carries its link (the page ignores it)" '[ "$(P4 ".works[0].roadmap.tasks[]|select(.id==\"1.4\")|[.state,(.prs|length)]|join(\",\")")" = "done,1" ]'
check "prs: PR #12 and PR-A without a URL do not count" '[ "$(P4 ".works[0].roadmap.tasks[]|select(.id==\"1.5\")|.prs|length")" = 0 ]'
check "prs: the code span is skipped and the next link counts" '[ "$(P4 ".works[0].roadmap.tasks[]|select(.id==\"1.6\")|.prs|map(.number)|tojson")" = "[21]" ]'
check "prs: issues, non-numeric and other hosts do not count" '[ "$(P4 ".works[0].roadmap.tasks[]|select(.id==\"1.7\")|.prs|length")" = 0 ]'
M4() { P4 ".works[0].roadmap.tasks[]|select(.id==\"$1\")|.prs|map((.number|tostring)+\":\"+(.merged|tostring))|join(\",\")"; }
check "prs: (merged) right after the link marks it, also after a Markdown link and in any case" '[ "$(M4 1.8)" = "30:true,31:true,32:false" ]'
check "prs: only the exact mark counts, outside code spans" '[ "$(M4 1.9)" = "33:false,34:false,35:false" ]'
check "prs: a mark in one task counts for the same link in the others" '[ "$(M4 1.10)" = "30:true,36:false" ]'
check "prs: the mark does not get in the way of the waiting marker and the needs field" '[ "$(P4 ".works[0].roadmap.tasks[]|select(.id==\"1.8\")|[.name,.waiting.who,.needs.text]|join(\",\")")" = "Marked,bob,the next one" ]'
printf 'owner=alice\nlanguage=es\n' > "$R4/.harness.conf"
check "prs: the mark is the word of the repository language, and merged always counts" '[ "$(M4 1.8)" = "30:true,31:true,32:true" ]'
printf 'owner=alice\n' > "$R4/.harness.conf"
check "prs: every task has the field" '[ "$(P4 "[.works[0].roadmap.tasks[]|has(\"prs\")]|all")" = true ]'
check "prs: the waiting marker and the needs field are read as before" '[ "$(P4 ".works[0].roadmap.tasks[]|select(.id==\"1.1\")|.waiting.who")" = bob ] && [ "$(P4 ".works[0].roadmap.tasks[]|select(.id==\"1.6\")|.needs.text")" = "merge it" ]'

# ---- guard blocks: read from the decision log of the hooks (read-only) -----------------------------
R5="$TMP/blocks"; git init -q "$R5"; mkdir -p "$R5/contexts/acme"; printf 'owner=alice\n' > "$R5/.harness.conf"
HL="$TMP/hook-decisions.jsonl"
{
  # 2030-01-31: seven times the same reason in real work (friction), twice in the harness clone
  for i in 1 2 3 4 5 6 7; do printf '{"ts":"2030-01-31T10:0%s:00Z","hook":"ro-guard","decision":"block","reason":"'"'"'ssh'"'"' outside bin/ro.","command":"ssh host%s","cwd":"/home/alice/work/acme"}\n' "$i" "$i"; done
  for i in 1 2; do printf '{"ts":"2030-01-31T11:0%s:00Z","hook":"ro-guard","decision":"block","reason":"'"'"'ssh'"'"' outside bin/ro.","command":"ssh dev","cwd":"/home/alice/infra-agent-harness"}\n' "$i"; done
  # a probable false positive (the command does not name .ssh) and a real one (it does)
  printf '{"ts":"2030-01-30T09:00:00Z","hook":"credential-guard","decision":"block","reason":"credential ~/.ssh/id_rsa: given to '"'"'awk'"'"'","command":"awk '"'"'$1 ~ /x/'"'"' f.txt","cwd":"/home/alice/work/acme"}\n'
  printf '{"ts":"2030-01-30T09:01:00Z","hook":"credential-guard","decision":"block","reason":"credential ~/.ssh/id_rsa: given to '"'"'awk'"'"'","command":"awk 1 ~/.ssh/id_rsa","cwd":"/home/alice/work/acme"}\n'
  printf '{"ts":"2030-01-30T09:02:00Z","hook":"credential-guard","decision":"block","reason":"credential **/*.key: given to '"'"'cat'"'"'","command":"cat tls.key","cwd":"/tmp/scratch"}\n'
  # other guards, other scopes (a worktree of the harness, /tmp)
  printf '{"ts":"2030-01-29T12:00:00Z","hook":"block-destructive-platform","decision":"block","reason":"kubectl-delete-drain-cordon","command":"kubectl delete pod x","cwd":"/home/alice/_worktrees/infra-agent-harness/feature"}\n'
  printf '{"ts":"2030-01-29T12:01:00Z","hook":"block-destructive-platform","decision":"block","reason":"kubectl-delete-drain-cordon","command":"kubectl drain n1","cwd":"/home/alice/work/acme"}\n'
  # outside the window (30 days up to 2030-02-01 start on 2030-01-03), not a block, not JSON, not an object
  printf '{"ts":"2030-01-02T12:00:00Z","hook":"ro-guard","decision":"block","reason":"too old","command":"x","cwd":"/home/alice/work/acme"}\n'
  printf '{"ts":"2030-01-03T12:00:00Z","hook":"ro-guard","decision":"block","reason":"first day","command":"x","cwd":"/home/alice/work/acme"}\n'
  printf '{"ts":"2030-01-31T12:00:00Z","hook":"ro-guard","decision":"allow","reason":"not a block","command":"x","cwd":"/home/alice/work/acme"}\n'
  printf 'this is not json\n\n[1,2]\n"text"\n{"ts":5}\n'
} > "$HL"
HLSUM="$(cksum < "$HL")"
BK() { (cd "$R5" && IAH_HOOK_LOG="$HL" "$ROOT/bin/board" --json --no-check 2>/dev/null) | jq -r "$1"; }
check "blocks: totals in the window, split by the cwd" '[ "$(BK ".blocks|[.window_days,.from,.to,.total,.real,.dev]|join(\",\")")" = "30,2030-01-03,2030-02-01,15,11,4" ]'
check "blocks: by guard" '[ "$(BK ".blocks.by_guard|map(.guard+\":\"+(.real|tostring)+\"/\"+(.dev|tostring))|join(\",\")")" = "ro-guard:8/2,credential-guard:2/1,block-destructive-platform:1/1" ]'
check "blocks: by day, oldest first, guards inside" '[ "$(BK ".blocks.by_day|map(.date+\":\"+(.real|tostring)+\"/\"+(.dev|tostring))|join(\",\")")" = "2030-01-03:1/0,2030-01-29:1/1,2030-01-30:2/1,2030-01-31:7/2" ] && [ "$(BK ".blocks.by_day[-1].guards[\"ro-guard\"]|[.real,.dev]|join(\"/\")")" = "7/2" ]'
check "blocks: reasons grouped with the tool they name" '[ "$(BK ".blocks.reasons|map(.guard+\"|\"+(.tool|tostring)+\"|\"+(.real|tostring)+\"/\"+(.dev|tostring))|join(\",\")")" = "ro-guard|ssh|7/2,credential-guard|awk|2/0,block-destructive-platform|kubectl|1/1,ro-guard|null|1/0,credential-guard|cat|0/1" ]'
check "blocks: friction is the same reason more than 5 times in a day of real work" '[ "$(BK ".blocks.reasons|map(select(.friction)|.reason)|join(\",\")")" = "'"'"'ssh'"'"' outside bin/ro." ] && [ "$(BK ".blocks.reasons[0]|[.peak,.peak_day]|join(\",\")")" = "7,2030-01-31" ]'
check "blocks: probable false positive is a credential block whose command does not name it" '[ "$(BK ".blocks.reasons|map(select(.false_positive>0)|(.tool|tostring)+\":\"+(.false_positive|tostring))|join(\",\")")" = "awk:1" ] && [ "$(BK "[.blocks.reasons[]|select(.guard!=\"credential-guard\")|.false_positive]|add")" = 0 ]'
check "blocks: commands apart, newest first, at most 5, with their scope" '[ "$(BK ".blocks.commands[\"1\"]|length")" = 5 ] && [ "$(BK ".blocks.commands[\"1\"][0]|[.ts,.scope]|join(\" \")")" = "2030-01-31T11:02:00Z dev" ] && [ "$(BK ".blocks.reasons|map(has(\"command\"))|any|tostring")" = false ]'
check "blocks: lines that are not blocks or not objects are skipped, no failure" '[ "$(BK ".blocks.reasons|map(.reason)|index(\"not a block\")|tostring")" = null ] && [ "$(BK ".blocks.reasons|map(.reason)|index(\"too old\")|tostring")" = null ]'
check "blocks: no log, no field" '[ "$(cd "$R5" && IAH_HOOK_LOG="$TMP/nowhere.jsonl" "$ROOT/bin/board" --json --no-check | jq -r ".blocks|tostring")" = null ]'
: > "$TMP/empty.jsonl"
check "blocks: an empty log gives zeros" '[ "$(cd "$R5" && IAH_HOOK_LOG="$TMP/empty.jsonl" "$ROOT/bin/board" --json --no-check | jq -r ".blocks|[.total,.real,.dev,(.reasons|length)]|join(\",\")")" = "0,0,0,0" ]'
check "blocks: long commands are cut at 300 characters" '{ printf "{\"ts\":\"2030-01-31T10:00:00Z\",\"hook\":\"ro-guard\",\"decision\":\"block\",\"reason\":\"long\",\"command\":\"%s\",\"cwd\":\"/home/alice/work\"}\n" "$(head -c 500 /dev/zero | tr "\0" a)" > "$TMP/long.jsonl"; [ "$(cd "$R5" && IAH_HOOK_LOG="$TMP/long.jsonl" "$ROOT/bin/board" --json --no-check | jq -r ".blocks.commands[\"1\"][0].command|length")" = 300 ]; }'
check "blocks: the log is only read" '[ "$(cksum < "$HL")" = "$HLSUM" ]'

# ---- posture: the summaries of the machines, read from local files (no network) ----------------------------
PD="$TMP/posture-state/infra-agent-harness/posture"; mkdir -p "$PD"
mkposture() { # $1 file name, $2 machine, $3 generated_at
  jq -n -c --arg m "$2" --arg g "$3" '{schema:1,machine:$m,platform:"macos",generated_at:$g,harness:{version:"0.4.0",commit:"abc1234"},ro_mode:true,
    doctor:{ok:4,warn:1,fail:0,issues:[{id:"k8s-none",level:"warn",message:"RO_CONTEXTS is empty",command:"SECRET-CMD"}]},
    blocks:{window_days:30,from:"2030-01-03",to:"2030-02-01",total:5,real:3,dev:2,friction:0,false_positive:1,by_guard:[{guard:"ro-guard",real:3,dev:2}]},token:"SECRET-TOKEN"}' > "$PD/$1"
}
mkposture host-b.json host-b 2030-01-29T10:00:00+01:00
mkposture host-a.json host-a 2030-02-01T08:00:00+01:00
printf 'not json' > "$PD/broken.json"; printf '{"schema":2}' > "$PD/other.json"
PS() { (cd "$R5" && XDG_STATE_HOME="$TMP/posture-state" IAH_MACHINE=host-a IAH_TODAY=2030-02-01 "$ROOT/bin/board" --json --no-check 2>/dev/null) | jq -r "$1"; }
check "posture: one entry per valid file, this machine first" '[ "$(PS ".posture|map(.machine)|join(\",\")")" = "host-a,host-b" ] && [ "$(PS ".posture|map(.self)|join(\",\")")" = "true,false" ]'
check "posture: age in days from generated_at" '[ "$(PS ".posture|map(.age_days)|join(\",\")")" = "0,3" ]'
check "posture: counts and issues kept, nothing else" '[ "$(PS ".posture[0]|[.doctor.warn,.blocks.total,.blocks.false_positive,(.doctor.issues|length)]|join(\",\")")" = "1,5,1,1" ] && ! PS ".posture" | grep -q SECRET'
check "posture: no directory, empty list" '[ "$(cd "$R5" && XDG_STATE_HOME="$TMP/nowhere" "$ROOT/bin/board" --json --no-check | jq -c ".posture")" = "[]" ]'
check "posture: the files are only read" '[ "$(ls "$PD" | wc -l | tr -d " ")" = 4 ]'

# ---- explanations, briefs, diagrams, real progress, dependencies, summary ---------------------------------
R6="$TMP/rich"; git init -q "$R6"; mkdir -p "$R6/contexts/acme"; printf 'owner=alice\n' > "$R6/.harness.conf"
(cd "$R6" && "$ROOT/bin/new-work" acme prj rich --date 2030-01-01 >/dev/null 2>&1 && "$ROOT/bin/new-work" acme prj plain --date 2030-01-01 >/dev/null 2>&1 \
  && "$ROOT/bin/new-work" acme prj leg --date 2030-01-01 >/dev/null 2>&1 && "$ROOT/bin/new-work" acme prj ren --date 2030-01-01 >/dev/null 2>&1 \
  && "$ROOT/bin/new-work" acme prj fin --date 2030-01-01 >/dev/null 2>&1)
RW="$R6/work/acme/2030-01-01.rich"
cat > "$RW/README.md" <<'RD'
---
id: 2030-01-01.rich
type: prj
company: acme
status: active
updated: 2030-01-20
---
# Rich work

## Goal

The mail of the test box reaches the new box. Then we close the old one.

## Objectives

| Id | Objective | Done when |
|---|---|---|
| **1** | Base | **1.1** One |
| **2** | More | **2.1** New task |

## Status

We are halfway there. The rest waits for the answer.

## In progress

- **1.2** Two

## Next steps

- **1.2** Two
- **2.1** New task
RD
printf '# Roadmap\n\n## Carried\n\n- **1.1** One\n- **1.2** Two\n- **1.3** Three, only in the old revision\n- **1.4** Four\n- **1.5** Five\n\n## Dropped\n\n- ~~**1.5** Five~~ — not needed\n' > "$RW/ROADMAP/2030-01-01.md"
cat > "$RW/ROADMAP/2030-01-10.md" <<'RM'
# Roadmap

## What landed since 2030-01-01

- **9.1** A line of the landed list that is not a task of this revision

## Carried

- ~~**1.1** One~~ → [r](../RECORD/2030-01-05.one.done.md)
- **1.2** [~] Two. ⇢ bob · needs: the answer (minutes)
  - Why: so that the mail reaches the new box.
  - Steps:
    1. Tell the backend team.
    2. Run `bash scripts/switch.sh status`
       and read the last line.
  - Done when: the test mail shows up in the box.
- ~~**1.4** Four~~ → [r](../RECORD/2030-01-06.four.done.md)
- **1.6** No explanation here.

## New

- **2.1** [~] New task. · needs: wait for 1.2 and 9.9, and not for 1.1 (one session)
  - Why: one.
  - Steps: do it.
  - Done when: done.

## Blocked

- **2.2** Blocked one, after 1.2. ⇢ carol

## Dropped

- ~~**1.5** Five~~ — not needed
RM
printf '# Brief one\n\n**Task:** 1.2 Two\n\nold brief\n' > "$RW/RECORD/2030-01-07.brief-old.done.md"
printf '# Brief two\n\n**Task:** 1.2 Two\n\nnew brief, with `code` and <b>html</b>\n' > "$RW/RECORD/2030-01-08.brief.done.md"
printf '# A decision\n\n**Task:** 1.2 Two\n\nolder result\n' > "$RW/RECORD/2030-01-09.decision-x.done.md"
printf '# Result\n\n**Task:** 1.2 Two\n\nlast result\n' > "$RW/RECORD/2030-01-12.result.done.md"
printf '# Brief for a done task\n\n**Task:** 1.1 One\n\nx\n' > "$RW/RECORD/2030-01-03.brief-one.done.md"
{ printf '# Long brief\n\n**Task:** 2.1 New task\n\n'; i=0; while [ "$i" -lt 400 ]; do printf 'line %03d of a very long brief with some words to fill it up\n' "$i"; i=$((i + 1)); done; } > "$RW/RECORD/2030-01-11.brief-long.done.md"
printf '# Old diagram\n\n![d][d]\n\n[d]: data:image/png;base64,AAAA\n' > "$RW/RECORD/2030-01-02.diagram-old.done.md"
printf '# Diagram\n\n![d](data:image/svg+xml;base64,PHN2Zy8+) and more\n' > "$RW/RECORD/2030-01-04.diagram-flow.done.md"
printf '# Not a diagram\n\n[d]: data:image/png;base64,ZZZZ\n' > "$RW/RECORD/2030-01-15.other.done.md"
cat > "$R6/work/acme/2030-01-01.plain/ROADMAP/2030-01-01.md" <<'RM'
# Roadmap

## Carried

- **1.1** TODO plain
- **1.2** Another. ⇢ bob
RM
printf -- '---\nstatus: active\n---\n# Plain\n\n## Next steps\n\n- Nothing\n' > "$R6/work/acme/2030-01-01.plain/README.md"
rm -f "$R6/work/acme/2030-01-01.plain/RECORD/"*
printf '# Doc\n\n![x](data:image/jpeg;base64,/9j/4AAQ)\n![y](data:text/html;base64,PHNjcmlwdD4=)\n' > "$R6/work/acme/2030-01-01.leg/README.md.tmp"
{ printf -- '---\nstatus: active\nnumbering: legacy\n---\n# Legacy\n\n[img]: data:image/jpeg;base64,/9j/4AAQ\n\n## Next steps\n\n- **1.1** x\n'; } > "$R6/work/acme/2030-01-01.leg/README.md"; rm -f "$R6/work/acme/2030-01-01.leg/README.md.tmp"
printf '# Roadmap\n\n## Carried\n\n- ~~**1.1** x~~\n- **1.2** y\n- **1.3** z\n' > "$R6/work/acme/2030-01-01.leg/ROADMAP/2030-01-01.md"
printf '# Roadmap\n\n## Carried\n\n- **1.2** y\n' > "$R6/work/acme/2030-01-01.leg/ROADMAP/2030-01-09.md"
printf -- '---\nstatus: active\n---\n# Renumbered\n' > "$R6/work/acme/2030-01-01.ren/README.md"
printf '# Roadmap\n\n## Carried\n\n- **1.1** a\n- **1.2** b\n' > "$R6/work/acme/2030-01-01.ren/ROADMAP/2030-01-01.md"
printf '# Roadmap\n\n## Carried\n\n- ~~**2.1** a~~\n- **2.2** b\n' > "$R6/work/acme/2030-01-01.ren/ROADMAP/2030-01-09.md"
printf '# Mapping\n\n> **Ids renumbered in:** [m](x.md)\n' > "$R6/work/acme/2030-01-01.ren/RECORD/2030-01-08.old.done.md"
printf -- '---\nstatus: closed\n---\n# Closed\n\n[d]: data:image/png;base64,AAAA\n' > "$R6/work/acme/2030-01-01.fin/README.md"
printf '# Roadmap\n\n## Carried\n\n- **1.1** open task\n' > "$R6/work/acme/2030-01-01.fin/ROADMAP/2030-01-01.md"
printf '# Brief\n\n**Task:** 1.1 open task\n\nx\n' > "$R6/work/acme/2030-01-01.fin/RECORD/2030-01-02.brief.done.md"
RB() { (cd "$R6" && IAH_TODAY=2030-02-01 "$ROOT/bin/board" --json --no-check 2>/dev/null) | jq -r "$1"; }
RT() { RB ".works[]|select(.slug==\"rich\")|.roadmap.tasks[]|select(.id==\"$1\")|$2"; }
RWK() { RB ".works[]|select(.slug==\"$1\")|$2"; }
check "explain: why, steps and done of a task" '[ "$(RT 1.2 ".explain.why")" = "so that the mail reaches the new box." ] && [ "$(RT 1.2 ".explain.done")" = "the test mail shows up in the box." ]'
check "explain: a numbered list is a list of steps, a continuation joins the step" '[ "$(RT 1.2 ".explain.steps|length")" = 2 ] && [ "$(RT 1.2 ".explain.steps[1]")" = "Run \`bash scripts/switch.sh status\` and read the last line." ]'
check "explain: one step on the same line" '[ "$(RT 2.1 ".explain.steps|join(\"|\")")" = "do it." ]'
check "explain: none -> empty, same shape" '[ "$(RT 1.6 ".explain|[.why,(.steps|length),.done]|join(\",\")")" = ",0," ] && [ "$(RT 1.1 ".explain.why")" = "" ]'
check "explain: the task line is the same with the extra lines" '[ "$(RT 1.2 ".name")" = "Two" ] && [ "$(RT 1.2 ".state")" = doing ] && [ "$(RT 1.2 "[.waiting.who,.needs.text]|join(\",\")")" = "bob,the answer" ]'
check "explain: Spanish labels are read too" '{ ES="$TMP/es-explain"; git init -q "$ES"; mkdir -p "$ES/contexts/acme"; (cd "$ES" && "$ROOT/bin/new-work" acme prj demo --date 2030-01-01 >/dev/null 2>&1); printf "# R\n\n## Carried\n\n- **1.1** T\n  - Para qué: que sí.\n  - Pasos: uno.\n  - Hecha cuando: ya.\n" > "$ES/work/acme/2030-01-01.demo/ROADMAP/2030-01-01.md"; [ "$(cd "$ES" && "$ROOT/bin/board" --json --no-check | jq -r ".works[0].roadmap.tasks[0].explain|[.why,.steps[0],.done]|join(\"|\")")" = "que sí.|uno.|ya." ]; }'
check "brief: the newest brief of an open task, with its text" '[ "$(RT 1.2 ".brief.file")" = "RECORD/2030-01-08.brief.done.md" ] && [ "$(RT 1.2 ".brief.text|contains(\"new brief, with\")")" = true ] && [ "$(RT 1.2 ".brief.truncated")" = false ]'
check "result: the newest record that is not a brief" '[ "$(RT 1.2 ".result.file")" = "RECORD/2030-01-12.result.done.md" ] && [ "$(RT 1.2 ".result.text|contains(\"last result\")")" = true ]'
check "brief: html stays text in the data" '[ "$(RT 1.2 ".brief.text|contains(\"<b>html</b>\")")" = true ]'
check "brief and result: null without them, and for tasks that are done" '[ "$(RT 1.6 "[.brief,.result]|map(tostring)|join(\",\")")" = "null,null" ] && [ "$(RT 1.1 "[.brief,.result]|map(tostring)|join(\",\")")" = "null,null" ]'
check "brief: a long one is cut at a whole line and flagged" '[ "$(RT 2.1 ".brief.truncated")" = true ] && [ "$(RT 2.1 ".brief.bytes>8000")" = true ] && [ "$(RT 2.1 ".brief.text|length<=8000")" = true ] && [ "$(RT 2.1 ".brief.text|endswith(\"fill it up\")")" = true ] && [ "$(RB ".doc_limit")" = 8000 ]'
check "brief: closed works carry none" '[ "$(RWK fin ".roadmap.tasks[0].brief|tostring")" = null ]'
check "diagram: the newest diagram record, only the image" '[ "$(RWK rich ".diagram.file")" = "RECORD/2030-01-04.diagram-flow.done.md" ] && [ "$(RWK rich ".diagram.src")" = "data:image/svg+xml;base64,PHN2Zy8+" ]'
check "diagram: a record that is not a diagram is ignored" '[ "$(RWK rich ".diagram.src|contains(\"ZZZZ\")")" = false ]'
check "diagram: none -> null" '[ "$(RWK plain ".diagram|tostring")" = null ]'
check "diagram: README image when no diagram record, only png jpeg svg" '[ "$(RWK leg ".diagram|[.file,.src]|join(\" \")")" = "README.md data:image/jpeg;base64,/9j/4AAQ" ]'
check "diagram: closed works carry none" '[ "$(RWK fin ".diagram|tostring")" = null ]'
check "progress: a done task counts from any revision, an open one only in the current, dropped out" '[ "$(RWK rich ".progress|[.done,.open,.total,.source]|join(\",\")")" = "2,4,6,all" ]'
check "progress: numbering legacy keeps the current revision" '[ "$(RWK leg ".progress|[.done,.open,.total,.source]|join(\",\")")" = "0,1,1,current" ]'
check "progress: renumbered ids keep the current revision" '[ "$(RWK ren ".progress|[.done,.open,.total,.source]|join(\",\")")" = "1,1,2,current" ]'
check "progress: no ROADMAP -> null" '[ "$(RWK fin ".progress.total")" = 1 ] && [ "$(cd "$R" && "$ROOT/bin/board" --json --no-check | jq -r ".works[]|select(.slug==\"bare\")|.progress|tostring")" = null ]'
check "after: a needs that cites another open task" '[ "$(RT 2.1 ".after|join(\",\")")" = "1.2" ]'
check "after: not a done task, not an unknown id, nothing by guessing the text" '[ "$(RT 2.1 ".after|index(\"1.1\")|tostring")" = null ] && [ "$(RT 2.2 ".after|length")" = 0 ] && [ "$(RT 1.6 ".after|length")" = 0 ]'
check "blocked: the section of the task" '[ "$(RT 2.2 ".section")" = Blocked ]'
check "summary: first sentence of Goal and Status, first next step with its id" '[ "$(RWK rich ".summary|[.what,.where,.next.id,.next.text]|join(\"|\")")" = "The mail of the test box reaches the new box.|We are halfway there.|1.2|Two" ]'
check "summary: no sections -> empty and null" '[ "$(RWK plain ".summary|[.what,.where,.next.id,.next.text]|map(tostring)|join(\"|\")")" = "||null|null" ] && [ "$(RWK ren ".summary.next|tostring")" = null ]'
check "data: the fields that were there do not change" '[ "$(RT 1.2 "[.id,.state,.section,.objective]|join(\",\")")" = "1.2,doing,Carried,1" ] && [ "$(RWK rich "[.title,.status,.records[0].file]|join(\"|\")")" = "Rich work|active|RECORD/2030-01-02.diagram-old.done.md" ]'

# --- review fixes: progress by objective, where we are, next
R7="$TMP/rev"; git init -q "$R7"; mkdir -p "$R7/contexts/acme"; printf 'owner=alice\n' > "$R7/.harness.conf"
mkw() {   # slug, Status text, Next steps text, roadmap text
  (cd "$R7" && "$ROOT/bin/new-work" acme prj "$1" --date 2030-01-01 >/dev/null 2>&1)
  printf -- '---\nstatus: active\n---\n# %s\n\n## Status\n\n%b\n\n## Next steps\n\n%b\n' "$1" "$2" "$3" > "$R7/work/acme/2030-01-01.$1/README.md"
  printf '# Roadmap\n\n%b\n' "$4" > "$R7/work/acme/2030-01-01.$1/ROADMAP/2030-01-01.md"
}
mkw dated '- Session 2030-01-05: first thing done. More text.\n- Session 2030-01-09: later thing done.\n- Session 2030-01-09: same day, later in the list.' '- Nothing' '## Carried\n\n- **1.1** A'
mkw plainfirst 'Plain first block. Then more.\n\nSession 2030-02-01: newer.' '- Nothing' '## Carried\n\n- **1.1** A'
mkw datedfirst '2030-01-05: **old** thing.\n\n- Later 2030-01-02 thing.' '- Nothing' '## Carried\n\n- **1.1** A'
mkw boldlabel '**2030-01-05: half of it is ready.** On return, the rest.' '- Nothing' '## Carried\n\n- **1.1** A'
mkw nxa 'ok.' '- **1.2** Two\n- **1.1** One' '## Carried\n\n- **1.1** One ⇢ alice\n- **1.2** Two ⇢ bob'
mkw nxb 'ok.' '- Some free text' '## Carried\n\n- **1.1** One ⇢ alice · needs: wait for 1.3 (one session)\n- **1.2** Two ⇢ alice\n- **1.3** Three ⇢ bob'
mkw nxc 'ok.' '- Some free text' '## Carried\n\n- **1.1** One ⇢ bob\n- **1.2** [~] Two ⇢ bob'
mkw nxd 'ok.' '- Some free text\n- **1.2** Two' '## Carried\n\n- **1.1** One ⇢ bob\n- **1.2** Two ⇢ bob'
mkw nxe 'ok.' '- Some free text' '## Carried\n\n- **1.1** One ⇢ bob'
mkw nxf 'ok.' '- Some free text' '## Carried\n\n- **1.1** One ⇢ alice\n- **1.2** [~] Two ⇢ alice'
mkw nxg 'ok.' '- Some free text' '## Blocked\n\n- **1.1** One ⇢ alice\n\n## Carried\n\n- **1.2** [~] Two ⇢ bob\n- **1.3** Three'
mkw nxh 'ok.' '- **1.1** Done one' '## Carried\n\n- ~~**1.1** Done one~~\n- **1.2** Two ⇢ alice'
RV() { (cd "$R7" && IAH_TODAY=2030-02-01 "$ROOT/bin/board" --json --no-check 2>/dev/null) | jq -r ".works[]|select(.slug==\"$1\")|$2"; }
NX() { RV "$1" '.summary.next|if . == null then "none" else .id + ":" + .text end'; }
check "objectives: done, open, total and the done names per objective, same rule as the total" '[ "$(RWK rich ".progress.objectives|map([.id,.done,.open,.total]|join(\",\"))|join(\";\")")" = "1,2,2,4;2,0,2,2" ] && [ "$(RWK rich ".progress.objectives[0].done_tasks|map(.id+\"=\"+.name)|join(\";\")")" = "1.1=One;1.4=Four" ]'
check "objectives: a done task that left the current revision still counts and is named" '[ "$(RWK leg ".progress.objectives[0]|[.done,.open,.total]|join(\",\")")" = "0,1,1" ]'
check "where: the latest dated block, the first on a tie, without bullet and dated label" '[ "$(RV dated ".summary|[.where,.where_date]|join(\"|\")")" = "later thing done.|2030-01-09" ]'
check "where: a first block without date stays, even when a later one has a date" '[ "$(RV plainfirst ".summary|[.where,(.where_date|tostring)]|join(\"|\")")" = "Plain first block.|null" ]'
check "where: a dated first block only gives way to a later date" '[ "$(RV datedfirst ".summary|[.where,.where_date]|join(\"|\")")" = "**old** thing.|2030-01-05" ]'
check "where: a dated label inside a bold text leaves the bold closed" '[ "$(RV boldlabel ".summary|[.where,.where_date]|join(\"|\")")" = "**half of it is ready.** On return, the rest.|2030-01-05" ]'
check "where: the field that was there (status_text) does not change" '[ "$(RV dated ".status_text|startswith(\"- Session 2030-01-05\")")" = true ] && [ "$(RV plainfirst ".status_text")" = "Session 2030-02-01: newer." ]'
check "next: the task the first Next steps item starts with" '[ "$(NX nxa)" = "1.2:Two" ]'
check "next: free text -> the first of the owner, not after another one" '[ "$(NX nxb)" = "1.2:Two" ]'
check "next: free text -> the first in progress when none is the owner" '[ "$(NX nxc)" = "1.2:Two" ]'
check "next: free text -> the first Next steps item that starts with an open task id" '[ "$(NX nxd)" = "1.2:Two" ]'
check "next: nothing to point at -> null" '[ "$(NX nxe)" = none ]'
check "next: the owner in progress comes before the first of theirs" '[ "$(NX nxf)" = "1.2:Two" ]'
check "next: a Blocked task of the owner is skipped" '[ "$(NX nxg)" = "1.2:Two" ]'
check "next: an id that is not open does not count" '[ "$(NX nxh)" = "1.2:Two" ]'

# ================= stages, short names, areas, unsaved, plan_behind, GitHub state =====================================
R8="$TMP/stages"; git init -q "$R8"; mkdir -p "$R8/contexts/acme" "$R8/contexts/home"
(cd "$R8" && "$ROOT/bin/new-work" acme prj gate --date 2030-01-01 >/dev/null 2>&1 && "$ROOT/bin/new-work" home prj garden --date 2030-01-02 >/dev/null 2>&1)
G="$R8/work/acme/2030-01-01.gate"; H="$R8/work/home/2030-01-02.garden"
printf -- '---\nstatus: active\n---\n# Gate\n' > "$G/README.md"; rm -f "$G/RECORD/"* "$G/ROADMAP/"*
printf -- '---\nstatus: active\n---\n# Garden\n' > "$H/README.md"; rm -f "$H/RECORD/"* "$H/ROADMAP/"*
printf '# Roadmap\n\n## Carried\n\n- **1.1** Water\n' > "$H/ROADMAP/2030-01-02.md"
cat > "$G/ROADMAP/2030-01-01.md" <<'RM'
# Roadmap

## Stages

1. **Prepare the gateway** — What must exist: before deploying: 1.2, 1.1 (first), 9.9,
   1.3.
   - note: not an id: 1.4
2. **Deploy and try** - The gateway answers in dev: 1.4, 1.2, 1.4
3. **Finished** – Nothing left: 1.1, 1.5
- **Training** — No date: 2.1
- **Bare**

## Carried

- ~~**1.1** One~~
- **1.2** [~] Two
  - Why: because.
  - Steps: do it.
  - Short: Create the database
    and the cache
  - Done when: done.
- **1.3** Three
  - En corto: Probar en dev
- **1.4** Four
- ~~**1.5** Five~~

## New

- **2.1** Lesson
RM
SB() { (cd "$R8" && IAH_TODAY=2030-02-01 "$ROOT/bin/board" --json --no-check 2>/dev/null) | jq -r "$1"; }
GW() { SB ".works[]|select(.slug==\"gate\")|$1"; }
GT() { GW ".roadmap.tasks[]|select(.id==\"$1\")|$2"; }
check "stages: names, in order, numbered are the path and bulleted are groups" '[ "$(GW ".stages|map(.name+\":\"+(.ordered|tostring))|join(\";\")")" = "Prepare the gateway:true;Deploy and try:true;Finished:true;Training:false;Bare:false" ]'
check "stages: the goal, with any of the three dashes, and colons inside it" '[ "$(GW ".stages|map(.goal)|join(\";\")")" = "What must exist: before deploying;The gateway answers in dev;Nothing left;No date;" ]'
check "stages: a continued line; unknown ids dropped; closed ids stay in ids" '[ "$(GW ".stages[0].ids|join(\",\")")" = "1.2,1.1,1.3" ] && [ "$(GW ".stages[0].open|join(\",\")")" = "1.2,1.3" ]'
check "stages: a repeated id stays in the first stage" '[ "$(GW ".stages[1].ids|join(\",\")")" = "1.4" ]'
check "stages: nothing open left means done" '[ "$(GW ".stages[2]|[(.ids|join(\"+\")),(.open|length)]|join(\",\")")" = "1.5,0" ]'
check "stages: a stage item is not a task" '[ "$(GW ".roadmap.tasks|map(.id)|join(\",\")")" = "1.1,1.2,1.3,1.4,1.5,2.1" ]'
check "stages: none -> []" '[ "$(SB ".works[]|select(.slug==\"garden\")|.stages|tostring")" = "[]" ]'
check "short: the line under the task, continued, in both languages, else empty" '[ "$(GT 1.2 .short)" = "Create the database and the cache" ] && [ "$(GT 1.3 .short)" = "Probar en dev" ] && [ "$(GT 1.4 .short)" = "" ]'
check "short: the explanation around it does not change" '[ "$(GT 1.2 ".explain|[.why,(.steps|join(\"+\")),.done]|join(\"|\")")" = "because.|do it.|done." ]'
ES8="$TMP/stages-es"; git init -q "$ES8"; mkdir -p "$ES8/contexts/acme"; printf 'language=es\n' > "$ES8/.harness.conf"
(cd "$ES8" && "$ROOT/bin/new-work" acme prj demo --date 2030-01-01 >/dev/null 2>&1)
printf '# R\n\n## Etapas\n\n1. **Preparar** — Antes: 1.1\n\n## Carried\n\n- **1.1** T\n  - En corto: Crear la base\n' > "$ES8/work/acme/2030-01-01.demo/ROADMAP/2030-01-01.md"
check "stages: Etapas and En corto in a Spanish repository" '[ "$(cd "$ES8" && "$ROOT/bin/board" --json --no-check | jq -r ".works[0]|[.stages[0].name,.stages[0].ids[0],.roadmap.tasks[0].short]|join(\"|\")")" = "Preparar|1.1|Crear la base" ]'

# --- areas
check "areas: without board_personal nothing is personal" '[ "$(SB "[(.areas|tostring),(.works|map(.personal|tostring)|join(\"+\"))]|join(\",\")")" = "false,false+false" ]'
printf 'board_personal=garden\n' > "$R8/.harness.conf"
check "areas: personal by the slug of a work" '[ "$(SB "[(.areas|tostring),(.works|map(.slug+\"=\"+(.personal|tostring))|join(\"+\"))]|join(\",\")")" = "true,gate=false+garden=true" ]'
printf 'board_personal=nothing, home\n' > "$R8/.harness.conf"
check "areas: personal by the name of a context" '[ "$(SB ".works|map(.slug+\"=\"+(.personal|tostring))|join(\"+\")")" = "gate=false+garden=true" ]'
printf 'board_personal=home,acme\n' > "$R8/.harness.conf"
check "areas: everything personal -> no areas" '[ "$(SB ".areas")" = false ]'
printf 'board_personal=\n' > "$R8/.harness.conf"
check "areas: empty list -> no areas" '[ "$(SB ".areas")" = false ]'

# --- unsaved and plan_behind
GC() { git -C "$R8" add -A && GIT_AUTHOR_DATE="$1T10:00:00Z" GIT_COMMITTER_DATE="$1T10:00:00Z" git -C "$R8" commit -qm "$2"; }
PB() { SB ".works[]|select(.slug==\"$1\")|.plan_behind|if . == null then \"null\" else \"\\(.commits),\\(.days)\" end"; }
rm -f "$R8/.harness.conf"; GC 2030-01-10 init
check "unsaved: nothing to commit -> 0" '[ "$(SB ".works|map(.unsaved)|add")" = 0 ]'
check "plan_behind: nothing after the plan -> null" '[ "$(PB gate),$(PB garden)" = "null,null" ]'
echo x > "$G/RECORD/2030-01-11.a b.done.md"; echo y > "$G/RECORD/2030-01-11.c.done.md"; mkdir -p "$G/scripts/deep"; echo z > "$G/scripts/deep/s.sh"
echo more >> "$G/README.md"; git -C "$R8" mv "work/home/2030-01-02.garden/ROADMAP/2030-01-02.md" "work/home/2030-01-02.garden/ROADMAP/2030-01-03.md"
check "unsaved: changed, untracked (spaces, deep folders) and renamed files of each work" '[ "$(GW .unsaved)" = 4 ] && [ "$(SB ".works[]|select(.slug==\"garden\")|.unsaved")" = 1 ]'
git -C "$R8" reset -q; git -C "$R8" checkout -q -- "$H"; rm -f "$H/ROADMAP/2030-01-03.md"; git -C "$R8" checkout -q -- "$G/README.md"
GC 2030-01-20 "a record"; echo w > "$G/RECORD/2030-01-21.d.done.md"; GC 2030-01-25 "another record"
check "plan_behind: commits after the last plan commit, days since that commit" '[ "$(PB gate)" = "2,22" ] && [ "$(PB garden)" = null ]'
printf -- '\n- note\n' >> "$G/ROADMAP/2030-01-01.md"; GC 2030-01-26 "plan"
check "plan_behind: a commit of the current ROADMAP brings it up to date" '[ "$(PB gate)" = null ]'
echo v > "$G/RECORD/2030-01-27.e.done.md"; GC 2030-01-27 "record"
check "plan_behind: counts again after it" '[ "$(PB gate)" = "1,6" ]'
echo u >> "$G/README.md"; echo t > "$G/RECORD/2030-01-28.f.done.md"; GC 2030-01-28 "record and README"
check "plan_behind: a commit with the README is a plan commit" '[ "$(PB gate)" = null ]'

# --- GitHub state from the cache files
GHD="$XDG_STATE_HOME/infra-agent-harness/board/github"; mkdir -p "$GHD"
u=https://github.com/acme/app/pull
pr() { jq -n -c --arg u "$u/$1" --argjson n "$1" --arg d "$2" --arg h "$3" '{url: $u, repo: "acme/app", number: $n, title: "T\($n)", date: $d, draft: false, review: "required", checks: "fail", failing: ["a", "b", "c", "d"], head: $h}'; }
br() { jq -n -c --arg r "$1" --arg b "$2" --arg d "$3" '{repo: $r, name: $b, date: $d, subject: "s", places: ["github"], unpushed: false, pr: null}'; }
src() { # account, prs, branches, links, [extra jq]
  jq -n --arg a "$1" --argjson p "$2" --argjson b "$3" --argjson l "$4" "{schema: 1, account: \$a, host: null, personal: false, at: \"2030-01-31T10:00:00Z\", ok: true, tried_at: \"2030-01-31T10:00:00Z\", error: \"\", branches_at: null, prs: \$p, branches: \$b, links: \$l} ${5:-}" > "$GHD/$1.json"
}
GH() { SB ".github|$1"; }
PR() { GH ".prs[]|select(.number==$1)|$2"; }
BR() { GH ".branches[]|select(.name==\"$1\" and .repo==\"${3:-acme/app}\")|$2"; }
LINK='.link|if . == null then "null" else "\(.path|split("/")[2])/\(.task)/\(.open)" end'
src alice "[$(pr 1 2030-01-01 feature/one)]" "[]" "{}"
check "github: null without board_github, even with a cache file" '[ "$(SB ".github|tostring")" = null ]'
printf 'board_github=alice\n' > "$R8/.harness.conf"; rm -f "$GHD/alice.json"
check "github: null when the source has no cache file" '[ "$(SB ".github|tostring")" = null ]'
printf 'not json{' > "$GHD/alice.json"
check "github: an invalid file is ignored" '[ "$(SB ".github|tostring")" = null ] && SB .schema | grep -qx 1'
printf '{"schema":2,"prs":[]}' > "$GHD/alice.json"
check "github: a file of another schema is ignored" '[ "$(SB ".github|tostring")" = null ]'
src alice "[$(pr 1 2030-01-01 feature/one)]" "[]" "{}"; printf '%*s' 5300000 " " >> "$GHD/alice.json"
check "github: a file over 5 MB is ignored" '[ "$(SB ".github|tostring")" = null ]'

# the four link rules and the word boundaries of a branch name
printf '# Roadmap\n\n## Stages\n\n1. **S** — see %s/8: 1.2\n\n## Carried\n\n- **1.1** One: %s/1 on `feat/in-task`\n- **1.2** [~] Two\n  - Why: the branch feat/in-lines.\n- ~~**1.3** Old~~ %s/2\n- **1.4** Four, both: feat/in-record and feat/two\n\nProse with %s/7.\n' "$u" "$u" "$u" "$u" > "$G/ROADMAP/2030-01-01.md"
printf '# Roadmap\n\n## Carried\n\n- **1.9** Gone %s/6 feat/in-old\n' "$u" > "$G/ROADMAP/2029-12-01.md"
printf '# A\n\n**Task:** 1.2 Two\n\n%s/3 and branch feat/in-record.\n' "$u" > "$G/RECORD/2030-01-02.older.done.md"
printf '# B\n\n**Task:** 1.4 Four\n\n%s/3, `feat/in-record`, %s/1\n' "$u" "$u" > "$G/RECORD/2030-01-05.newer.done.md"
printf '# C\n\nno task: %s/4 (feat/no-task)\n' "$u" > "$G/RECORD/2030-01-06.notask.done.md"
printf '\nSee %s/5 and the branch feat/in-readme. Also feat/dot. Not xfeat/pre, feat/suf-x, feat/slash/more, .feat/lead, feat/under_, feat/ext.sh; short a/bcd and nodashes; odd feat/plus+one, but not feat/plus+two-more.\nPR %s/90 only.\n' "$u" "$u" >> "$G/README.md"
prs="[$(pr 1 2030-01-01 h1),$(pr 2 2030-01-02 h2),$(pr 3 2030-01-03 h3),$(pr 4 2030-01-04 h4),$(pr 5 2030-01-05 h5),$(pr 6 2030-01-06 h6),$(pr 7 2030-01-07 h7),$(pr 8 2030-01-08 h8),$(pr 9 2030-01-09 feat/has-pr)]"
i=0; brs=""
for b in feat/in-task feat/in-lines feat/in-record feat/in-readme feat/no-task feat/in-old feat/dot feat/pre feat/suf feat/slash feat/lead feat/under feat/ext a/bcd nodashes feat/plus+one feat/plus+two feat/has-pr feat/nowhere; do
  i=$((i + 1)); brs="$brs${brs:+,}$(br acme/app "$b" "2030-01-$(printf '%02d' "$i")")"
done
links="{\"$u/1\": \"merged\", \"$u/2\": \"closed\"}"
src alice "$prs" "[$brs]" "$links"
check "github: sources with their state" '[ "$(GH ".sources|map([.account,(.host|tostring),.at,(.ok|tostring),.error]|join(\",\"))|join(\";\")")" = "alice,null,2030-01-31T10:00:00Z,true," ]'
check "github: pull requests newest first, at most 3 failing checks, only known fields" '[ "$(GH ".prs|map(.number|tostring)|join(\",\")")" = "9,8,7,6,5,4,3,2,1" ] && [ "$(PR 1 ".failing|length")" = 3 ] && [ "$(PR 1 "keys_unsorted|join(\",\")")" = "url,repo,number,title,date,draft,review,checks,failing,head,account,personal,link" ]'
check "link 1: the line of a task" '[ "$(PR 1 "$LINK")" = "2030-01-01.gate/1.1/true" ] && [ "$(BR feat/in-task "$LINK")" = "2030-01-01.gate/1.1/true" ]'
check "link 1: an indented line of a task" '[ "$(BR feat/in-lines "$LINK")" = "2030-01-01.gate/1.2/true" ]'
check "link 1: a struck task is not open; a task line beats a newer record" '[ "$(PR 2 "$LINK")" = "2030-01-01.gate/1.3/false" ] && [ "$(BR feat/in-record "$LINK")" = "2030-01-01.gate/1.4/true" ]'
check "link 2: the newest record with a task line" '[ "$(PR 3 "$LINK")" = "2030-01-01.gate/1.4/true" ]'
check "link 3: README, a record without task, an older ROADMAP, other lines of the plan" '[ "$(PR 5 "$LINK")|$(PR 4 "$LINK")|$(PR 6 "$LINK")|$(PR 7 "$LINK")|$(PR 8 "$LINK")" = "$(printf "2030-01-01.gate/null/false|%.0s" 1 2 3 4 | sed "s/|\$//")|2030-01-01.gate/null/false" ] && [ "$(BR feat/in-old "$LINK")" = "2030-01-01.gate/null/false" ]'
check "link 4: named nowhere -> null; a longer PR number is another one" '[ "$(PR 9 "$LINK")" = null ] && [ "$(BR feat/nowhere "$LINK")" = null ]'
check "branch names: a whole word, a final dot is fine" '[ "$(BR feat/dot "$LINK")" = "2030-01-01.gate/null/false" ]'
check "branch names: not inside a longer word" '[ "$(for b in feat/pre feat/suf feat/slash feat/lead feat/under feat/ext; do BR "$b" "$LINK"; done | sort -u)" = null ]'
check "branch names: too short, or without / and -, never match" '[ "$(BR a/bcd "$LINK")$(BR nodashes "$LINK")" = nullnull ]'
check "branch names: other characters are matched whole too" '[ "$(BR feat/plus+one "$LINK")" = "2030-01-01.gate/null/false" ] && [ "$(BR feat/plus+two "$LINK")" = null ]'
check "branches: those with an open pull request are left out; newest first" '[ "$(GH ".branches|map(.name)|index(\"feat/has-pr\")|tostring")" = null ] && [ "$(GH ".branches[0].name")" = feat/nowhere ]'
check "branches: the address only when it is in GitHub" '[ "$(GH "[.branches[]|(.url==null)==(.places|index(\"github\")==null)]|all")" = true ] && [ "$(BR feat/plus+one .url)" = "https://github.com/acme/app/tree/feat/plus%2Bone" ]'
check "github: links, and the state on the task links" '[ "$(GH ".links[\"$u/2\"]")" = closed ] && [ "$(GT 1.3 ".prs[0]|[.state,(.merged|tostring)]|join(\",\")")" = "closed,false" ] && [ "$(GT 1.1 ".prs[0]|[.state,(.merged|tostring)]|join(\",\")")" = "merged,true" ]'
src alice "[]" "[]" "{}"
check "github: without state the task link says null" '[ "$(GT 1.3 ".prs[0].state|tostring")" = null ]'

# two sources, one failed; same branch name in two repositories; personal
printf 'board_github=alice, box:alice-home!,missing\nboard_personal=garden\n' > "$R8/.harness.conf"
printf '\n- **1.2** water feat/garden-pots\n' >> "$H/ROADMAP/2030-01-02.md"
src alice "[$(pr 1 2030-01-01 h1)]" "[$(br acme/app fix/twin 2030-01-03),$(br acme/web fix/twin 2030-01-02),$(br acme/app fix/both 2030-01-01),$(br acme/web fix/both 2030-01-01),$(br acme/app feat/garden-pots 2030-01-01)]" "{\"$u/1\": \"open\"}"
src alice-home "[$(pr 30 2030-01-30 h30),$(pr 1 2030-01-01 h1)]" "[$(br alice/notes fix/own 2030-01-09)]" "{}" '| .ok = false | .error = "unreachable" | .tried_at = "2030-02-01T00:00:00Z"'
printf '\nThe other one: fix/twin, and fix/both.\n' >> "$G/README.md"
printf '# Roadmap\n\n## Carried\n\n- **1.1** web (acme/web): fix/twin\n- **1.2** Two\n' > "$G/ROADMAP/2030-01-01.md"
check "sources: two, in order, with host and the failed one keeping its data" '[ "$(GH ".sources|map([.account,(.host|tostring),(.personal|tostring),(.ok|tostring),.error]|join(\",\"))|join(\";\")")" = "alice,null,false,true,;alice-home,box,true,false,unreachable" ] && [ "$(PR 30 .account)" = alice-home ]'
check "sources: the same pull request seen twice is one" '[ "$(GH ".prs|map(.number|tostring)|join(\",\")")" = "30,1" ] && [ "$(PR 1 .account)" = alice ]'
check "two repositories: the line that names one is for that one" '[ "$(BR fix/twin "$LINK" acme/web)" = "2030-01-01.gate/1.1/true" ]'
check "two repositories: the other one keeps the lines that name neither" '[ "$(BR fix/twin "$LINK" acme/app)" = "2030-01-01.gate/null/false" ]'
check "two repositories: no line names one -> both get the link" '[ "$(BR fix/both "$LINK" acme/app)|$(BR fix/both "$LINK" acme/web)" = "2030-01-01.gate/null/false|2030-01-01.gate/null/false" ]'
check "personal: from a personal source" '[ "$(PR 30 .personal),$(PR 1 .personal),$(BR fix/own .personal alice/notes)" = "true,false,true" ]'
check "personal: from the work it is linked to" '[ "$(BR feat/garden-pots .personal),$(BR fix/twin .personal)" = "true,false" ]'
rm -f "$R8/.harness.conf"

if [ "$fail" = 0 ]; then echo "board: all tests passed"; else echo "board: tests FAILED"; exit 1; fi
