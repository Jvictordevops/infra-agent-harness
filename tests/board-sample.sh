#!/usr/bin/env bash
# Tests for docs/img/make-board-sample.sh: the made-up "acme" repository behind docs/img/board-today.png has every signal
# of the Today screen, and the page builds from it. Node is a test-only tool: without it the view-model part is skipped.
# shellcheck disable=SC2016,SC2034
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
unset IAH_LANG IAH_REPO IAH_METHOD IAH_OWNER IAH_TODAY
fail=0
check() { if eval "$2"; then :; else echo "FAIL: $1"; fail=1; fi; }

S="$ROOT/docs/img/make-board-sample.sh"
check "sample: builds in a new folder" 'bash "$S" "$TMP/s" >"$TMP/out" 2>&1 && [ -s "$TMP/s/board.html" ] && [ -d "$TMP/s/works/.git" ]'
check "sample: refuses a folder that is not empty" '! bash "$S" "$TMP/s" >/dev/null 2>&1'
J() { IAH_TODAY=2030-02-01 IAH_REPO="$TMP/s/works" XDG_STATE_HOME="$TMP/s/state" "$ROOT/bin/board" --json 2>/dev/null | jq -r "$1"; }
check "sample: four works, one paused, day fixed" '[ "$(J "[.works[]|.slug+\":\"+.status]|join(\",\")")" = "old-inventory:active,web-refresh:active,api-migration:active,docs-cleanup:paused" ] && [ "$(J .today)" = 2030-02-01 ]'
check "sample: the page is not old data (generated_at follows IAH_TODAY)" '[ "$(J ".generated_at[0:10]")" = 2030-02-01 ] && [ "$(J ".check_info.source")" = cache ] && [ "$(J ".check_info.stale|tostring")" = false ]'
check "sample: one check-work warning, no error" '[ "$(J "[.check[].level]|join(\",\")")" = WARN ]'
check "sample: every link goes to github.com/acme" '[ "$(grep -o "https://github.com/[A-Za-z0-9_.-]*" "$TMP/s/board.html" | sort -u)" = "https://github.com/acme" ] && grep -q "github.com/acme/web/pull/12" "$TMP/s/board.html"'
check "sample: the only e-mail is the made-up author" '[ "$(git -C "$TMP/s/works" log --format="%ae%n%ce" | sort -u)" = "dana@example.com" ] && ! grep -Eq "[A-Za-z0-9._-]+@[A-Za-z0-9.-]+" "$TMP/s/board.html"'
check "sample: the author is Dana Doe, on fixed dates" '[ "$(git -C "$TMP/s/works" log --format="%an %ae" | sort -u)" = "Dana Doe dana@example.com" ] && [ "$(git -C "$TMP/s/works" log -1 --format=%ad --date=short)" = 2030-01-31 ]'
check "sample: two PR on open tasks" '[ "$(J "[.works[].roadmap.tasks[]|select(.state!=\"done\")|.prs[].url]|join(\",\")")" = "https://github.com/acme/web/pull/12,https://github.com/acme/web/pull/14" ]'
check "sample: the three sizes of needs" '[ "$(J "[.works[].roadmap.tasks[]|.needs.size|select(.)]|unique|join(\",\")")" = "days,minutes,session" ]'
check "sample: waits with days, the executor and a team" '[ "$(J "[.works[].roadmap.tasks[]|select(.waiting)|.waiting.who+\":\"+.waiting.since]|sort|join(\",\")")" = "alice:2030-01-08,alice:2030-01-10,alice:2030-01-31,bob:2030-01-08,bob:2030-01-20,executor:2030-01-20,executor:2030-01-27,ops-team:2030-01-12" ]'

if command -v node >/dev/null 2>&1; then
  sed -n '/^<script id="board-app">$/,/^<\/script>$/p' "$ROOT/assets/board/board.html" | sed '1d;$d' > "$TMP/app.js"
  IAH_TODAY=2030-02-01 IAH_REPO="$TMP/s/works" XDG_STATE_HOME="$TMP/s/state" "$ROOT/bin/board" --json > "$TMP/s.json" 2>/dev/null
  cat > "$TMP/run.js" <<'JS'
const fs = require('fs'), dir = process.argv[2];
const m = { exports: {} };
new Function('module', fs.readFileSync(dir + '/app.js', 'utf8'))(m);
const B = m.exports, data = JSON.parse(fs.readFileSync(dir + '/s.json', 'utf8')), h = B.viewHoy(data, data.today);
let fail = 0;
const check = (n, ok, got) => { if (!ok) { fail = 1; console.log('FAIL: sample view: ' + n + (got === undefined ? '' : ' (got ' + JSON.stringify(got) + ')')); } };
check('projects: three open and one paused', h.projects.paused.length === 1 && h.projects.active.map(c => c.work.slug).join() === 'old-inventory,web-refresh,api-migration', h.projects.active.map(c => c.work.slug));
check('your turn: tasks of the owner', h.projects.active.some(c => c.items.some(i => i.mine)) && h.projects.active.flatMap(c => c.items).filter(i => i.mine).length === 3);
check('in progress and dates, one overdue', h.curso.length === 4 && h.fechas.length === 3 && h.fechas.filter(x => x.due.delta < 0).length === 1, [h.curso.length, h.fechas.length]);
check('result to review and delegated with no answer', h.resultados.length === 1 && h.delegado.length === 1 && h.delegado[0].task.id === '1.2' && h.delegado[0].since === 5, [h.resultados.length, h.delegado.length]);
check('waiting for others, with the longest first, the executor is not there', h.esperando.map(g => g.who + ':' + g.items.length + ':' + g.max).join() === 'bob:2:24,ops-team:1:20', h.esperando.map(g => g.who));
check('sleeping work', h.dormidos.length === 1 && h.dormidos[0].work.slug === 'old-inventory' && h.dormidos[0].days === 22);
check('one inconsistency, alerts, no health in the number', h.avisos.length === 5 && h.avisos.some(a => a.kind === 'plan') && h.incoherencias.length === 1, h.avisos.map(a => a.kind));
check('open pull requests, longest wait first', h.prs.map(x => x.label + ':' + x.age.days).join() === 'acme/web#12:12,acme/web#14:1', h.prs.map(x => x.label));
check('GitHub: the forgotten branch of a project, with its task; the one of no project is not there', h.branches.length === 1 && h.branches[0].task && h.branches[0].branch.name === 'feat/quota-alerts', h.branches.length);
check('stages: the path of the plan and the plain names', data.works.some(w => w.slug === 'web-refresh' && w.stages.map(s => s.name).join() === 'Review,Sign-off,Launch') && h.projects.active.find(c => c.work.slug === 'web-refresh').items.some(i => i.task.short === 'Get the header merged'));
check('method health: every kind', h.health.map(x => x.kind).sort().join() === 'lessons,pr,readme,readme,wip' && h.health.length === 5, h.health.map(x => x.kind));
check('the review is fresh', h.review.state === 'ok');
process.exit(fail);
JS
  node "$TMP/run.js" "$TMP" || fail=1
else
  echo "board-sample: node not found, view-model part skipped"
fi

if [ "$fail" = 0 ]; then echo "board-sample: all tests passed"; else echo "board-sample: tests FAILED"; exit 1; fi
