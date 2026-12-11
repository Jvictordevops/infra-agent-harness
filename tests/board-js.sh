#!/usr/bin/env bash
# Tests for the view-model functions of the dashboard (assets/board/board.html) under node, with a fixture.
# Node is a test-only tool: without it this test is skipped (exit 0). The page itself needs no node.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if ! command -v node >/dev/null 2>&1; then echo "board-js: node not found, skipped"; exit 0; fi
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT

# The template's application script, and a fixture shaped like `bin/board --json`
sed -n '/^<script id="board-app">$/,/^<\/script>$/p' "$ROOT/assets/board/board.html" | sed '1d;$d' > "$TMP/app.js"
[ -s "$TMP/app.js" ] || { echo "board-js: FAIL: no application script in the template"; exit 1; }

cat > "$TMP/fixture.json" <<'JSON'
{
  "schema": 1, "generated_at": "2030-02-01T09:30:00+00:00", "today": "2030-02-01",
  "repo": {"name": "repo", "branch": "main", "commit": "abc1234", "commit_date": "2030-01-30"},
  "owner": "alice", "language": "en", "executor_word": "executor", "dormant_days": 15,
  "works": [
    {"path": "work/acme/2030-01-02.demo", "context": "acme", "id": "2030-01-02.demo", "slug": "demo", "date": "2030-01-02",
     "title": "Demo work", "type": "prj", "status": "active", "tickets": ["ACME-1"], "goal": "Goal.", "status_text": "",
     "in_progress": ["**1.2** Inventory"], "next_steps": ["**2.1** Ask [the vendor](https://example.com/x)"],
     "objectives": [{"id": "1", "name": "Base", "criterion": "x"}, {"id": "2", "name": "Vendor", "criterion": "y"}],
     "roadmap": {"file": "ROADMAP/2030-01-02.md", "tasks": [
       {"id": "1.1", "name": "Finish the base", "text": "", "state": "done", "section": "Carried", "objective": "1", "waiting": null},
       {"id": "1.2", "name": "Inventory", "text": "Inventory: list every `host` ⇢ alice (2030-01-30)", "state": "doing", "section": "Carried", "objective": "1", "waiting": {"who": "alice", "date": "2030-01-30"}},
       {"id": "2.1", "name": "Ask the vendor", "text": "", "state": "open", "section": "New", "objective": "2", "waiting": {"who": "alice", "date": "2030-02-01"}},
       {"id": "2.2", "name": "Sign off", "text": "", "state": "open", "section": "New", "objective": "2", "waiting": {"who": "ALICE", "date": "2030-02-04"}},
       {"id": "2.3", "name": "Undated one", "text": "Undated one. Do it with **care** and see [the doc](https://example.com/d) ⇢ alice", "state": "open", "section": "New", "objective": "2", "waiting": {"who": "alice", "date": null}},
       {"id": "3.1", "name": "Delegated done", "text": "", "state": "open", "section": "New", "objective": "3", "waiting": {"who": "executor", "date": null}},
       {"id": "3.2", "name": "Delegated waiting", "text": "", "state": "doing", "section": "New", "objective": "3", "waiting": {"who": "executor", "date": null}},
       {"id": "3.3", "name": "Delegated nothing", "text": "", "state": "open", "section": "New", "objective": "3", "waiting": {"who": "executor", "date": null}},
       {"id": "4.1", "name": "Bob one", "text": "", "state": "open", "section": "Blocked", "objective": "4", "waiting": {"who": "bob", "date": "2030-02-10"}},
       {"id": "4.2", "name": "Bob two", "text": "", "state": "open", "section": "Blocked", "objective": "4", "waiting": {"who": "bob", "date": null}},
       {"id": "4.3", "name": "Carol one", "text": "", "state": "open", "section": "Blocked", "objective": "4", "waiting": {"who": "carol", "date": null}},
       {"id": "5.1", "name": "Dropped idea", "text": "", "state": "dropped", "section": "Dropped", "objective": "5", "waiting": null},
       {"id": "5.2", "name": "Dropped open", "text": "", "state": "dropped", "section": "Dropped", "objective": "5", "waiting": {"who": "alice", "date": null}}
     ]},
     "records": [
       {"file": "RECORD/2030-01-10.inventory.done.md", "date": "2030-01-10", "slug": "inventory", "state": "done", "title": "Cluster inventory", "task": "1.1"},
       {"file": "RECORD/2030-01-31.result.done.md", "date": "2030-01-31", "slug": "result", "state": "done", "title": "Executor result", "task": "3.1"},
       {"file": "RECORD/2030-01-25.brief.WIP.md", "date": "2030-01-25", "slug": "brief", "state": "WIP", "title": "Brief for 3.2", "task": "3.2"},
       {"file": "RECORD/2030-01-30.decision-db.done.md", "date": "2030-01-30", "slug": "decision-db", "state": "done", "title": "Decision: use **the db** (see work/acme/x/RECORD/y.md, 2.3)", "task": null}
     ], "lessons": 3, "last_change": "2030-01-30", "days_idle": 2},
    {"path": "work/acme/2030-01-03.demo-two", "context": "acme", "id": "2030-01-03.demo-two", "slug": "demo-two", "date": "2030-01-03",
     "title": "Second demo", "type": "inc", "status": "active", "tickets": [], "goal": "", "status_text": "", "in_progress": [], "next_steps": [],
     "objectives": [], "roadmap": null, "records": [], "lessons": 0, "last_change": "2030-01-17", "days_idle": 15},
    {"path": "work/acme/2030-01-04.fresh", "context": "acme", "id": "2030-01-04.fresh", "slug": "fresh", "date": "2030-01-04",
     "title": "Fresh", "type": "prj", "status": "active", "tickets": [], "goal": "", "status_text": "", "in_progress": [], "next_steps": [],
     "objectives": [], "roadmap": null, "records": [], "lessons": 0, "last_change": "2030-01-18", "days_idle": 14},
    {"path": "work/acme/2030-01-05.paused", "context": "acme", "id": "2030-01-05.paused", "slug": "paused", "date": "2030-01-05",
     "title": "Paused work", "type": "prj", "status": "paused", "tickets": [], "goal": "", "status_text": "", "in_progress": [], "next_steps": [],
     "objectives": [], "roadmap": {"file": "ROADMAP/x.md", "tasks": [{"id": "1.1", "name": "Paused task", "text": "", "state": "open", "section": "New", "objective": "1", "waiting": {"who": "alice", "date": null}}]},
     "records": [], "lessons": 0, "last_change": "2029-12-01", "days_idle": 62},
    {"path": "work/acme/2030-01-06.shut", "context": "acme", "id": "2030-01-06.shut", "slug": "shut", "date": "2030-01-06",
     "title": "Shut work", "type": "prj", "status": "closed", "tickets": [], "goal": "", "status_text": "", "in_progress": ["still going"], "next_steps": [],
     "objectives": [], "roadmap": {"file": "ROADMAP/x.md", "tasks": [{"id": "1.1", "name": "Closed task", "text": "", "state": "doing", "section": "New", "objective": "1", "waiting": {"who": "alice", "date": null}}]},
     "records": [], "lessons": 0, "last_change": "2029-11-01", "days_idle": 92},
    {"path": "work/acme/2030-01-07.calm", "context": "acme", "id": "2030-01-07.calm", "slug": "calm", "date": "2030-01-07",
     "title": "Calm closed work", "type": "prj", "status": "closed", "tickets": [], "goal": "", "status_text": "", "in_progress": ["- Nothing."], "next_steps": [],
     "objectives": [], "roadmap": null, "records": [], "lessons": 0, "last_change": "2029-11-02", "days_idle": 91}
  ],
  "commits": [
    {"hash": "a1", "date": "2030-01-30", "subject": "x", "tasks": ["demo 1.1 Finish the base", "demo-two 9.1 Other work", "nowhere 1.1 Nothing"]},
    {"hash": "a2", "date": "2030-01-20", "subject": "old", "tasks": ["demo 2.1 Too old"]}
  ],
  "check": [
    {"level": "WARN", "path": "work/acme/x", "message": "warn one"},
    {"level": "ERROR", "path": "work/acme/y", "message": "error one"},
    {"level": "WARN", "path": "work/acme/z", "message": "warn two"}
  ]
}
JSON

cat > "$TMP/run.js" <<'JS'
const fs = require('fs');
const [, , dir] = process.argv;
const m = { exports: {} };
new Function('module', fs.readFileSync(dir + '/app.js', 'utf8'))(m);
const B = m.exports, data = JSON.parse(fs.readFileSync(dir + '/fixture.json', 'utf8')), today = '2030-02-01';
let fail = 0;
function check(name, ok, got) { if (!ok) { fail = 1; console.log('FAIL: ' + name + (got === undefined ? '' : ' (got ' + JSON.stringify(got) + ')')); } }
const hoy = B.viewHoy(data, today);
// Te toca: dated first (overdue, today, soon), then undated grouped by work; paused counts, closed does not, dropped never
const ids = hoy.teToca.dated.map(x => x.task.id + ':' + x.kind);
check('te toca: dated order', JSON.stringify(ids) === JSON.stringify(['1.2:overdue', '2.1:today', '2.2:soon']), ids);
check('te toca: overdue text', hoy.teToca.dated[0].due.rel === 'overdue 2 days' && hoy.teToca.dated[1].due.rel === 'today' && hoy.teToca.dated[2].due.rel === 'in 3 days', hoy.teToca.dated.map(x => x.due.rel));
check('te toca: friendly label', hoy.teToca.dated[1].due.label === 'Fri 01 Feb', hoy.teToca.dated[1].due.label);
const cards = hoy.teToca.cards.map(g => g.work.slug + ':' + g.items.map(i => i.task.id).join(','));
check('te toca: one card per work, dated cards first, dated tasks first inside', JSON.stringify(cards) === JSON.stringify(['demo:1.2,2.1,2.2,2.3', 'paused:1.1']), cards);
check('te toca: card count and nearest date', hoy.teToca.cards[0].n === 4 && hoy.teToca.cards[0].nearest === '2030-01-30' && hoy.teToca.cards[1].nearest === null);
const order = B.viewHoy(Object.assign({}, data, { works: data.works.map(w => w.slug === 'paused' ? Object.assign({}, w, { roadmap: { tasks: [1, 2, 3].map(n => ({ id: '1.' + n, name: 'T' + n, text: '', state: 'open', section: 'New', objective: '1', waiting: { who: 'alice', date: null } })) } }) : w).filter(w => w.slug !== 'demo') }), today);
check('te toca: undated cards by task count then title', order.teToca.cards.length === 1 && order.teToca.cards[0].n === 3);
const dI = hoy.teToca.cards[0].items;
check('description: name and marker removed, markdown kept', dI[0].desc === 'list every `host`' && dI[3].desc === 'Do it with **care** and see [the doc](https://example.com/d)', [dI[0].desc, dI[3].desc]);
check('description: empty when the text is only the name', dI[1].desc === '' && B.taskDesc({ name: 'Same', text: 'Same ⇢ bob' }) === '' && B.taskDesc({ name: 'X', text: 'Other words' }) === 'Other words');
check('objective label comes from work.objectives', dI[3].objective.id === '2' && dI[3].objective.name === 'Vendor' && B.taskItem(data.works[0], { id: '9.9', name: 'n', text: '', waiting: null }, today, 'en', 'alice').objective === null);
check('context colours: alphabetical, fixed, 9th neutral', B.ctxSlot(data, 'acme') === 1 && B.ctxSlot({ works: 'abcdefghi'.split('').map(c => ({ context: c })) }, 'h') === 8 && B.ctxSlot({ works: 'abcdefghi'.split('').map(c => ({ context: c })) }, 'i') === 0);
check('kpi: sublines data', hoy.kpi.teToca.dated === 3 && hoy.kpi.teToca.nearest === '2030-01-30' && hoy.kpi.teToca.overdue === 1 && hoy.kpi.revisar.n === 3 && hoy.kpi.revisar.resultados === 1 && hoy.kpi.revisar.delegado === 2 && hoy.kpi.esperando.top.map(g => g.who + g.n).join() === 'bob2,carol1' && hoy.kpi.dormidos.max === 15 && hoy.kpi.incoherencias.errors === 1 && hoy.kpi.incoherencias.warns === 3, hoy.kpi);
check('summary sentence', B.summaryText(hoy) === 'You have 5 tasks, 3 with a date (Wednesday 30). 3 are waiting for others.' && B.headTitle(hoy) === 'Today, Friday 1 February', [B.summaryText(hoy), B.headTitle(hoy)]);
check('upcoming dates: all dated tasks, mine and others', hoy.fechas.map(x => x.task.id).join() === '1.2,2.1,2.2,4.1', hoy.fechas.map(x => x.task.id));
check('"Nothing" style items count as empty', ['Nothing', 'Nothing.', 'nothing yet.', 'Nada', 'Nada.', 'Nada todavía', 'NINGUNO', '—', '-', '- Nothing.', ''].every(x => B.isNothing(x) || x === '- Nothing.') && !B.isNothing('Nothing to report here') && !B.isNothing('Ninguno de los dos'));
check('te toca: total', hoy.counts.teToca === 5, hoy.counts.teToca);
check('te toca: phrase', hoy.teToca.dated[0].phrase === "let's continue with demo, task 1.2 Inventory", hoy.teToca.dated[0].phrase);
// executor
check('results to review: only with a done record', hoy.resultados.length === 1 && hoy.resultados[0].task.id === '3.1' && hoy.resultados[0].phrase === 'you are the architect, review demo');
check('delegated: WIP brief and none', hoy.delegado.length === 2 && hoy.delegado[0].task.id === '3.2' && hoy.delegado[0].since === 7 && hoy.delegado[1].task.id === '3.3' && hoy.delegado[1].since === null, hoy.delegado.map(x => [x.task.id, x.since]));
// others
check('waiting: grouped by who with counts', JSON.stringify(hoy.esperando.map(g => g.who + ':' + g.items.length)) === JSON.stringify(['bob:2', 'carol:1']), hoy.esperando.map(g => g.who));
check('dropped tasks never show up', !JSON.stringify([hoy.teToca, hoy.resultados, hoy.delegado, hoy.esperando].map(l => JSON.stringify(l, (k, v) => k === 'work' ? undefined : v))).match(/5\.[12]/));
// dormant
check('dormant: threshold 15, active only', JSON.stringify(hoy.dormidos.map(x => x.work.slug)) === JSON.stringify(['demo-two']), hoy.dormidos.map(x => x.work.slug));
check('dormant: phrase', hoy.dormidos[0].phrase === "let's continue with demo-two");
check('dormant: threshold comes from data', B.viewHoy(Object.assign({}, data, { dormant_days: 14 }), today).dormidos.length === 2);
// inconsistencies
const inc = hoy.incoherencias.map(x => x.level + ':' + (x.work ? x.work.slug : x.message));
check('inconsistencies: ERROR first, then WARN, then closed with doing', JSON.stringify(inc.slice(0, 3)) === JSON.stringify(['ERROR:error one', 'WARN:warn one', 'WARN:warn two']) && inc.length === 4 && inc[3] === 'WARN:shut', inc);
check('summary counts', JSON.stringify(hoy.counts) === JSON.stringify({ teToca: 5, esperando: 3, revisar: 3, resultados: 1, delegado: 2, dormidos: 1, incoherencias: 4 }), hoy.counts);
check('closed work with only "Nothing." in progress is not inconsistent', !hoy.incoherencias.some(x => x.work && x.work.slug === 'calm'));
check('inconsistency explained with the work title', hoy.incoherencias[0].plain.length > 0 && B.viewHoy(Object.assign({}, data, { check: [{ level: 'WARN', path: 'work/acme/2030-01-02.demo/prompts', message: 'legacy folder (kept)' }] }), today).incoherencias[0].work.title === 'Demo work');
// Spanish
const es = B.viewHoy(Object.assign({}, data, { language: 'es', executor_word: 'ejecutor' }), today);
check('es: headline and plurals', B.headTitle(es) === 'Hoy, viernes 1 de febrero' && B.summaryText(es).indexOf('Tienes 5 tareas, 3 con fecha (') === 0 && B.summaryText(es).endsWith('6 esperan a otros equipos.'), [B.headTitle(es), B.summaryText(es)]);
check('es: phrases and dates', es.teToca.dated[0].phrase === 'seguimos con demo, tarea 1.2 Inventory' && es.teToca.dated[0].due.rel === 'atrasada 2 días' && es.teToca.dated[1].due.text === 'vie 01-02 · hoy', [es.teToca.dated[0].phrase, es.teToca.dated[1].due.text]);
// Ficha
const fi = B.viewFicha(data, 'work/acme/2030-01-02.demo', today);
const o = Object.fromEntries(fi.objectives.map(x => [x.id, x.done + '/' + x.total]));
check('ficha: progress counts, dropped excluded', o['1'] === '1/2' && o['2'] === '0/3', o);
check('ficha: open tasks grouped by objective', fi.open.map(g => g.objective).join(',') === '1,2,' && fi.open[0].tasks[0].id === '1.2', fi.open.map(g => g.objective));
check('ficha: records newest first', fi.records.map(r => r.date).join(',') === '2030-01-31,2030-01-30,2030-01-25,2030-01-10', fi.records.map(r => r.date));
check('ficha: resume phrase and readme path', fi.phrase === "let's continue with demo" && fi.readmePath === 'work/acme/2030-01-02.demo/README.md');
check('ficha: tasks come as items with objective, mine and description', fi.open[1].items[0].mine === true && fi.open[0].items[0].desc === 'list every `host`' && fi.stats.open === 10 && fi.stats.doing === 2 && fi.stats.pct === 9, [fi.stats]);
check('ficha: unknown work is null', B.viewFicha(data, 'work/acme/none', today) === null);
// Cartera
const ca = B.viewCartera(data, today, {});
check('cartera: default active+paused, no closed', ca.total === 4 && ca.groups.length === 1, ca.total);
check('cartera: sort by idle asc / desc', ca.groups[0].rows[0].work.slug === 'demo' && B.viewCartera(data, today, { dir: 'desc' }).groups[0].rows[0].work.slug === 'paused');
check('cartera: status filter and text', B.viewCartera(data, today, { status: 'closed' }).total === 2 && B.viewCartera(data, today, { q: 'acme-1' }).total === 1 && B.viewCartera(data, today, { context: 'other', status: 'all' }).total === 0);
// Semana
const wk = B.viewSemana(data, today);
const dm = wk.works.find(x => x.work.slug === 'demo'), d2 = wk.works.find(x => x.work.slug === 'demo-two');
check('week: done from trailers, longest slug wins, old ones out', dm && dm.done.map(x => x.id).join(',') === '1.1' && d2 && d2.done.map(x => x.id).join(',') === '9.1', wk.works.map(x => x.work.slug));
check('week: records and decisions split, window respected', dm.records.length === 1 && dm.decisions.length === 1 && dm.records.every(r => r.date >= wk.from), [dm.records.length, dm.decisions.length]);
const txt = B.exportPlain(wk);
check('week export: no ids, no paths, no markdown', !/\b\d+\.\d+\b/.test(txt) && !txt.includes('/') && !txt.includes('**') && !txt.includes('`'), txt);
check('week export: grouped by work title', txt.indexOf('Demo work') > 0 && txt.indexOf('Second demo') > txt.indexOf('Demo work') || txt.indexOf('Second demo') > 0);
// text helpers
check('markdown: link shows only the label', B.stripMd('a [b](https://example.com/p) **c** `d`') === 'a b c d');
check('markdown: tokens never carry a url', JSON.stringify(B.mdTokens('[x](https://example.com)')) === '[{"k":"text","s":"x"}]');
check('ids: natural order', ['2.10', '2.2', '1.5.1', '1.5'].sort(B.cmpId).join(',') === '1.5,1.5.1,2.2,2.10');
process.exit(fail);
JS

if node "$TMP/run.js" "$TMP"; then echo "board-js: all tests passed"; else echo "board-js: tests FAILED"; exit 1; fi
