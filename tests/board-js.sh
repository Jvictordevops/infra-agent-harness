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
     "in_progress": ["**1.2** Inventory. Listing the hosts, half done", "**2.3** Not the one"], "next_steps": ["**2.1** Ask [the vendor](https://example.com/x)"],
     "objectives": [{"id": "1", "name": "Base", "criterion": "x"}, {"id": "2", "name": "Vendor", "criterion": "y"}],
     "roadmap": {"file": "ROADMAP/2030-01-02.md", "tasks": [
       {"id": "1.1", "name": "Finish the base", "text": "", "state": "done", "section": "Carried", "objective": "1", "waiting": null},
       {"id": "1.2", "name": "Inventory", "text": "Inventory: list every `host` ⇢ alice (2030-01-30)", "state": "doing", "section": "Carried", "objective": "1", "waiting": {"who": "alice", "date": "2030-01-30"}},
       {"id": "2.1", "name": "Ask the vendor", "text": "", "state": "open", "section": "New", "objective": "2", "waiting": {"who": "alice", "date": "2030-02-01"}, "needs": {"text": "call them and confirm (`host`)", "size": "minutes"}},
       {"id": "2.2", "name": "Sign off", "text": "", "state": "open", "section": "New", "objective": "2", "waiting": {"who": "ALICE", "date": "2030-02-04"}, "needs": {"text": "build it", "size": "session"}},
       {"id": "2.3", "name": "Undated one", "text": "Undated one. Do it with **care** and see [the doc](https://example.com/d) ⇢ alice", "state": "open", "section": "New", "objective": "2", "waiting": {"who": "alice", "date": null}, "needs": {"text": "write the guide", "size": "days"}},
       {"id": "3.1", "name": "Delegated done", "text": "", "state": "open", "section": "New", "objective": "3", "waiting": {"who": "executor", "date": null}},
       {"id": "3.2", "name": "Delegated waiting", "text": "", "state": "doing", "section": "New", "objective": "3", "waiting": {"who": "executor", "date": null}},
       {"id": "3.3", "name": "Delegated nothing", "text": "", "state": "open", "section": "New", "objective": "3", "waiting": {"who": "executor", "date": null}},
       {"id": "4.1", "name": "Bob one", "text": "", "state": "open", "section": "Blocked", "objective": "4", "waiting": {"who": "bob", "date": "2030-02-10"}},
       {"id": "4.2", "name": "Bob two", "text": "", "state": "open", "section": "Blocked", "objective": "4", "waiting": {"who": "bob", "date": null}, "needs": {"text": "an answer", "size": null}},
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
const P = hoy.projects;
// Projects: active works only (paused apart, closed never), nearest date within 7 days first, then most recently touched
check('projects: order', P.active.map(c => c.work.slug).join() === 'demo,fresh,demo-two' && P.paused.map(c => c.work.slug).join() === 'paused', P.active.map(c => c.work.slug));
const dm0 = P.active[0];
check('projects: open tasks by id, dropped never, closed works never', dm0.items.map(i => i.task.id).join() === '1.2,2.1,2.2,2.3,3.1,3.2,3.3,4.1,4.2,4.3' && !P.active.some(c => c.work.slug === 'shut'));
check('projects: progress counts done vs done+open, dropped excluded', dm0.done === 1 && dm0.total === 11 && dm0.pct === 9 && P.active[1].total === 0, [dm0.done, dm0.total]);
check('projects: facts', dm0.doing === 2 && dm0.waits === 6 && dm0.nearest.task.id === '1.2' && dm0.nextDue.delta === -2 && dm0.dueSoon === true && dm0.lastChange === '2030-01-30', [dm0.doing, dm0.waits]);
check('projects: default open when doing or dated within 7 days or overdue', dm0.defaultOpen === true && P.active[1].defaultOpen === false && P.active[2].defaultOpen === false);
const farOnly = B.viewProjects(Object.assign({}, data, { works: data.works.map(w => w.slug === 'demo' ? Object.assign({}, w, { roadmap: { tasks: [
  { id: '1.1', name: 'Far', text: '', state: 'open', section: 'New', objective: '1', waiting: { who: 'alice', date: '2030-02-20' } },
  { id: '1.2', name: 'Near', text: '', state: 'open', section: 'New', objective: '1', waiting: { who: 'alice', date: '2030-02-08' } }] } }) : w) }), today);
check('projects: date exactly 7 days away opens and sorts first, 8 days does not', farOnly.active[0].work.slug === 'demo' && farOnly.active[0].defaultOpen === true && farOnly.active[0].nearest.task.id === '1.2');
const farOnly2 = B.viewProjects(Object.assign({}, data, { works: data.works.map(w => w.slug === 'demo' ? Object.assign({}, w, { roadmap: { tasks: [{ id: '1.1', name: 'Far', text: '', state: 'open', section: 'New', objective: '1', waiting: { who: 'alice', date: '2030-02-10' } }] } }) : w) }), today);
check('projects: 9 days away is not soon, order falls back to last change', farOnly2.active[0].work.slug === 'demo' && farOnly2.active[0].dueSoon === false && farOnly2.active.map(c => c.work.slug).join() === 'demo,fresh,demo-two', farOnly2.active.map(c => c.work.slug));
check('projects: groups by objective, other last', dm0.groups.map(g => g.objective + ':' + g.items.length).join() === '1:1,2:3,:6', dm0.groups.map(g => g.objective + ':' + g.items.length));
check('projects: a project without open tasks still appears', P.active[2].items.length === 0 && P.active[2].nextSteps.length === 0 && B.buildCards(data, today).find(c => c.work.slug === 'demo-two').allCount === 0);
check('projects: next steps kept for the empty body', B.buildCards(Object.assign({}, data, { works: data.works.map(w => w.slug === 'fresh' ? Object.assign({}, w, { next_steps: ['**3.1** Do it', 'Nothing.'] }) : w) }), today).find(c => c.work.slug === 'fresh').nextSteps.length === 1);
check('projects: context filter', B.viewProjects(data, today, { ctx: ['other'] }).active.length === 0 && B.viewProjects(data, today, { ctx: ['acme'] }).active.length === 3 && P.contexts.join() === 'acme');
// descriptions, items
const dI = dm0.items;
check('description: name and marker removed, markdown kept', dI[0].desc === 'list every `host`' && dI[3].desc === 'Do it with **care** and see [the doc](https://example.com/d)', [dI[0].desc, dI[3].desc]);
check('description: empty when the text is only the name', dI[1].desc === '' && B.taskDesc({ name: 'Same', text: 'Same ⇢ bob' }) === '' && B.taskDesc({ name: 'X', text: 'Other words' }) === 'Other words');
check('objective label comes from work.objectives', dI[3].objective.id === '2' && dI[3].objective.name === 'Vendor' && B.taskItem(data.works[0], { id: '9.9', name: 'n', text: '', waiting: null }, today, 'en', 'alice').objective === null);
check('context colours: alphabetical, fixed, 9th neutral', B.ctxSlot(data, 'acme') === 1 && B.ctxSlot({ works: 'abcdefghi'.split('').map(c => ({ context: c })) }, 'h') === 8 && B.ctxSlot({ works: 'abcdefghi'.split('').map(c => ({ context: c })) }, 'i') === 0);
check('task item: owner is "mine" whatever the case, others are not', dI[0].mine && dI[2].mine && !dI[7].mine && dI[7].who === 'bob', dI.map(i => i.mine));
check('task item: phrase', dI[0].phrase === "let's continue with demo, task 1.2 Inventory", dI[0].phrase);
// strip and sentence
const k = hoy.kpi;
check('tiles: projects, in progress, dates (7 days), alerts', k.proyectos.n === 3 && k.proyectos.paused === 1 && k.curso.n === 2 && k.curso.projects === 1 && k.fechas.n === 3 && k.fechas.total === 4 && k.fechas.nearest === '2030-01-30' && k.fechas.overdue === 1 && k.avisos.n === 8 && k.avisos.incoh === 4 && k.avisos.dormidos === 1 && k.avisos.revisar === 3, k);
check('summary sentence', B.summaryText(hoy) === '3 open projects · 2 tasks in progress · 3 with a date this week (Wednesday 30) · 6 tasks wait for other teams' && B.headTitle(hoy) === 'Today, Friday 1 February', [B.summaryText(hoy), B.headTitle(hoy)]);
check('summary: singular and none', B.summaryText(B.viewHoy(Object.assign({}, data, { works: data.works.filter(w => w.slug === 'fresh') }), today)) === '1 open project · 0 tasks in progress' && B.summaryText(B.viewHoy(Object.assign({}, data, { works: [] }), today)) === 'There are no open projects.');
check('upcoming dates: all dated open tasks of active works, mine and others', hoy.fechas.map(x => x.task.id).join() === '1.2,2.1,2.2,4.1', hoy.fechas.map(x => x.task.id));
check('"Nothing" style items count as empty', ['Nothing', 'Nothing.', 'nothing yet.', 'Nada', 'Nada.', 'Nada todavía', 'NINGUNO', '—', '-', '- Nothing.', ''].every(x => B.isNothing(x) || x === '- Nothing.') && !B.isNothing('Nothing to report here') && !B.isNothing('Ninguno de los dos'));
// executor
check('results to review: only with a done record', hoy.resultados.length === 1 && hoy.resultados[0].task.id === '3.1' && hoy.resultados[0].phrase === 'you are the architect, review demo');
check('delegated: WIP brief and none', hoy.delegado.length === 2 && hoy.delegado[0].task.id === '3.2' && hoy.delegado[0].since === 7 && hoy.delegado[1].task.id === '3.3' && hoy.delegado[1].since === null, hoy.delegado.map(x => [x.task.id, x.since]));
// others
check('waiting: by team with counts, executor included', JSON.stringify(hoy.esperando.map(g => g.who + ':' + g.items.length)) === JSON.stringify(['executor:3', 'bob:2', 'carol:1']), hoy.esperando.map(g => g.who));
check('dropped tasks never show up', !JSON.stringify([hoy.fechas, hoy.resultados, hoy.delegado, hoy.esperando, P.active].map(l => JSON.stringify(l, (k, v) => k === 'work' ? undefined : v))).match(/5\.[12]/));
// dormant
check('dormant: threshold 15, active only', JSON.stringify(hoy.dormidos.map(x => x.work.slug)) === JSON.stringify(['demo-two']), hoy.dormidos.map(x => x.work.slug));
check('dormant: phrase', hoy.dormidos[0].phrase === "let's continue with demo-two");
check('dormant: threshold comes from data', B.viewHoy(Object.assign({}, data, { dormant_days: 14 }), today).dormidos.length === 2);
// inconsistencies and the merged alerts
const inc = hoy.incoherencias.map(x => x.level + ':' + (x.work ? x.work.slug : x.message));
check('inconsistencies: ERROR first, then WARN, then closed with doing', JSON.stringify(inc.slice(0, 3)) === JSON.stringify(['ERROR:error one', 'WARN:warn one', 'WARN:warn two']) && inc.length === 4 && inc[3] === 'WARN:shut', inc);
check('alerts: one list, inconsistencies then results, delegated, sleeping', hoy.avisos.map(a => a.kind).join() === 'incoh,incoh,incoh,incoh,result,deleg,deleg,dorm', hoy.avisos.map(a => a.kind));
check('closed work with only "Nothing." in progress is not inconsistent', !hoy.incoherencias.some(x => x.work && x.work.slug === 'calm'));
check('inconsistency explained with the work title', hoy.incoherencias[0].plain.length > 0 && B.viewHoy(Object.assign({}, data, { check: [{ level: 'WARN', path: 'work/acme/2030-01-02.demo/prompts', message: 'legacy folder (kept)' }] }), today).incoherencias[0].work.title === 'Demo work');
// needs field: line, size, fallback, filter
const byId = Object.fromEntries(dm0.items.map(i => [i.task.id, i]));
check('needs: own field, size key kept', byId['2.1'].needs.text === 'call them and confirm (`host`)' && byId['2.1'].needs.size === 'minutes' && byId['2.2'].needs.size === 'session' && byId['2.3'].needs.size === 'days' && byId['4.2'].needs.size === null, byId['2.1'].needs);
check('needs: none for a task without field that is not in progress', byId['2.3'].needs !== null && byId['4.1'].needs === null && byId['3.1'].needs === null);
check('needs: in progress without field falls back to the README line, id and name stripped, no size', JSON.stringify(byId['1.2'].needs) === '{"text":"Listing the hosts, half done","size":null,"fallback":true}', byId['1.2'].needs);
check('needs: fallback only for state doing and an exact id', byId['3.2'].needs === null && B.needsOf({ in_progress: ['**2.3** Not the one'], objectives: [] }, { id: '2.30', name: 'x', state: 'doing' }) === null && B.needsOf({ in_progress: ['**2.3** Not the one'] }, { id: '2.3', name: 'x', state: 'open' }) === null);
check('needs: fallback drops the [~] mark too', B.needsOf({ in_progress: ['**1.2** [~] Inventory. Rest of it'] }, { id: '1.2', name: 'Inventory', state: 'doing' }).text === 'Rest of it');
check('needs: its own field wins over the README line', B.needsOf({ in_progress: ['**1.2** Inventory. other'] }, { id: '1.2', name: 'Inventory', state: 'doing', needs: { text: 'mine', size: 'days' } }).text === 'mine');
const nv = (n, lg) => JSON.stringify(B.needsView(n, lg));
check('needs: words en and es, label first', nv({ text: 'x', size: 'minutes' }, 'en') === '{"label":"Needs","text":"x","size":"minutes","sizeLabel":"minutes"}' && nv({ text: 'x', size: 'session' }, 'en').includes('"sizeLabel":"one session"') && nv({ text: 'x', size: 'days' }, 'en').includes('"sizeLabel":"several days"') && nv({ text: 'x', size: 'minutes' }, 'es') === '{"label":"Falta","text":"x","size":"minutes","sizeLabel":"minutos"}' && nv({ text: 'x', size: 'session' }, 'es').includes('"sizeLabel":"una sesión"') && nv({ text: 'x', size: 'days' }, 'es').includes('"sizeLabel":"varios días"') && nv({ text: 'x', size: null }, 'es').includes('"sizeLabel":null') && B.needsView(null, 'es') === null);
check('needs: search finds the needs text', B.viewProjects(data, today, { q: 'write the guide' }).active[0].items.map(i => i.task.id).join() === '2.3');
check('description: a marker inside a code span is not the end of the text', B.taskDesc({ name: 'Age', text: 'Age. Days of each `⇢ <who>` without answer → [d](x.md)' }) === 'Days of each `⇢ <who>` without answer → [d](x.md)' && B.taskDesc({ name: 'Age', text: 'Age. About `⇢ x` ⇢ bob' }) === 'About `⇢ x`');
const qk = B.viewProjects(data, today, { quick: true });
check('quick wins: only tasks that need minutes, cards forced open and narrowed', qk.active.length === 1 && qk.active[0].forceOpen && qk.active[0].narrowed && qk.active[0].items.map(i => i.task.id).join() === '2.1' && qk.active[0].groups.length === 1 && qk.counts.tasks === 1 && qk.paused.length === 0, qk.active.map(c => c.items.length));
check('quick wins: show all tasks drops the narrowing, keeps the card', B.viewProjects(data, today, { quick: true, showAll: { 'work/acme/2030-01-02.demo': true } }).active[0].items.length === 10);
check('quick wins: combines with search and context', B.viewProjects(data, today, { quick: true, q: 'zzz' }).counts.projects === 0 && B.viewProjects(data, today, { quick: true, q: 'confirm' }).counts.tasks === 1 && B.viewProjects(data, today, { quick: true, ctx: ['other'] }).counts.projects === 0 && B.viewProjects(data, today, { quick: false }).active.length === 3);
check('quick wins: no closed list', B.viewProjects(data, today, { quick: true, q: 'closed' }).closed.length === 0);
check('quick wins: label en and es', B.I18N.en.f_quick === 'Quick wins: minutes' && B.I18N.es.f_quick === 'Lo que cuesta minutos');
// Spanish
const es = B.viewHoy(Object.assign({}, data, { language: 'es', executor_word: 'ejecutor' }), today);
check('es: headline and plurals', B.headTitle(es) === 'Hoy, viernes 1 de febrero' && B.summaryText(es) === '3 proyectos abiertos · 2 tareas en curso · 3 con fecha esta semana (miércoles 30) · 6 tareas esperan a otros equipos', [B.headTitle(es), B.summaryText(es)]);
check('es: phrases and dates', es.projects.active[0].items[0].phrase === 'seguimos con demo, tarea 1.2 Inventory' && es.fechas[0].due.rel === 'atrasada 2 días' && es.fechas[1].due.text === 'vie 01-02 · hoy', [es.fechas[0].due.rel, es.fechas[1].due.text]);
// Search
check('search: accents and case are ignored', B.norm('Árbol Cañón ÉL') === 'arbol canon el' && JSON.stringify(B.terms('  Gestión   CAFÉ ')) === '["gestion","cafe"]');
const acc = Object.assign({}, data, { works: data.works.map(w => w.slug === 'fresh' ? Object.assign({}, w, { title: 'Gestión del Café', repos: ['example/cafe-repo'] }) : w) });
check('search: project found without accents and with other case', B.viewProjects(acc, today, { q: 'gestion cafe' }).active.map(c => c.work.slug).join() === 'fresh' && B.viewProjects(acc, today, { q: 'CAFÉ' }).active.length === 1 && B.viewProjects(acc, today, { q: 'cafe-repo' }).active.length === 1);
check('search: all terms must match (AND)', B.viewProjects(acc, today, { q: 'gestion zzz' }).counts.projects === 0 && B.viewProjects(data, today, { q: 'demo work' }).active.map(c => c.work.slug).join() === 'demo');
check('search: project fields are title, slug, id, context, goal, tickets', ['demo-two', '2030-01-03', 'ACME', 'goal', 'acme-1'].every(q => B.viewProjects(data, today, { q }).counts.projects > 0));
const sv = B.viewProjects(data, today, { q: 'vendor' });
check('search: only a task matches, the project narrows to it and is forced open', sv.active.length === 1 && sv.active[0].narrowed && sv.active[0].forceOpen && sv.active[0].items.map(i => i.task.id).join() === '2.1' && sv.active[0].allCount === 10 && sv.counts.tasks === 1 && sv.active[0].groups.length === 1, sv.active.map(c => c.items.length));
check('search: show all tasks drops the narrowing', B.viewProjects(data, today, { q: 'vendor', showAll: { 'work/acme/2030-01-02.demo': true } }).active[0].items.length === 10);
check('search: project match shows all its tasks and is not forced open', (() => { const c = B.viewProjects(data, today, { q: 'demo work' }).active[0]; return c.items.length === 10 && !c.narrowed && !c.forceOpen; })());
const mixed = B.viewProjects(data, today, { q: 'demo inventory' });
check('search: terms may split between project and task', mixed.active.length === 1 && mixed.active[0].items.map(i => i.task.id).join() === '1.2', mixed.active.map(c => c.items.length));
check('search: task fields are id, name, text and who', ['2.2', 'sign off', 'bob', 'care'].every(q => B.viewProjects(data, today, { q }).counts.tasks > 0));
check('search: paused works are found apart', B.viewProjects(data, today, { q: 'paused' }).paused.length === 1);
check('search: closed works listed, most recent first, with their matching tasks', (() => { const v = B.viewProjects(data, today, { q: 'closed' }); return v.closed.map(c => c.work.slug + ':' + c.tasks.length).join() === 'calm:0,shut:1' && v.counts.closed === 2; })());
check('search: no query means no closed list and every project', B.viewProjects(data, today, {}).closed.length === 0 && B.viewProjects(data, today, { q: '   ' }).counts.projects === 4);
check('search: highlight pieces ignore accents', JSON.stringify(B.hlParts('Árbol y arbol', ['arbol'])) === '[{"s":"Árbol","hit":true},{"s":" y ","hit":false},{"s":"arbol","hit":true}]' && B.hlParts('abc', []).length === 1 && B.hlParts('aaa', ['aa', 'a']).map(p => p.s).join('') === 'aaa', B.hlParts('aaa', ['aa', 'a']));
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
check('cartera: status filter and text (accents ignored, terms ANDed)', B.viewCartera(data, today, { status: 'closed' }).total === 2 && B.viewCartera(data, today, { q: 'acme-1' }).total === 1 && B.viewCartera(data, today, { q: 'PÁUSED' }).total === 1 && B.viewCartera(data, today, { q: 'second DEMO' }).total === 1 && B.viewCartera(data, today, { q: 'second zzz' }).total === 0 && B.viewCartera(data, today, { context: 'other', status: 'all' }).total === 0);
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
// review freshness (check_info): text per source, es + en
const now = Date.parse('2030-02-01T12:00:00+00:00');
const rv = (lang, ci) => B.reviewNote(Object.assign({}, data, { language: lang, check_info: ci }), now);
const at = (min) => new Date(now - min * 60000).toISOString();
check('review: ok, minutes (en, es)', rv('en', { source: 'cache', at: at(5), stale: false }).text === 'Reviewed 5 min ago' && rv('es', { source: 'run', at: at(5), stale: false }).text === 'Revisado hace 5 min', rv('en', { source: 'cache', at: at(5), stale: false }));
check('review: just now', rv('en', { source: 'run', at: at(0), stale: false }).text === 'Reviewed just now' && rv('es', { source: 'run', at: at(0), stale: false }).text === 'Revisado ahora mismo');
check('review: hours and days', rv('en', { source: 'cache', at: at(180), stale: false }).text === 'Reviewed 3 h ago' && rv('es', { source: 'cache', at: at(3 * 1440), stale: false }).text === 'Revisado hace 3 días' && rv('en', { source: 'cache', at: at(59), stale: false }).text === 'Reviewed 59 min ago');
check('review: stale is a muted note with the age', rv('es', { source: 'cache', at: at(120), stale: true }).text === 'Revisado antes del último cambio (hace 2 h)' && rv('en', { source: 'cache', at: at(120), stale: true }).state === 'stale' && rv('en', { source: 'cache', at: at(120), stale: true }).text === 'Reviewed before the last change (2 h ago)');
check('review: none shows the command', rv('es', { source: 'none', at: null, stale: false }).text === 'Revisión sin pasar todavía:' && rv('es', { source: 'none', at: null, stale: false }).cmd === 'board --check' && rv('en', { source: 'none', at: null, stale: false }).text === 'Review not run yet:');
check('review: off and old data show nothing', rv('en', { source: 'off', at: null, stale: false }).state === 'off' && rv('en', { source: 'off', at: null, stale: false }).text === '' && rv('en', undefined).state === 'off');
check('review: in the Today view model', hoy.review.state === 'off' && B.viewHoy(Object.assign({}, data, { check_info: { source: 'none', at: null, commit: null, stale: false } }), today).review.state === 'none');
check('ids: natural order', ['2.10', '2.2', '1.5.1', '1.5'].sort(B.cmpId).join(',') === '1.5,1.5.1,2.2,2.10');
process.exit(fail);
JS

if node "$TMP/run.js" "$TMP"; then echo "board-js: all tests passed"; else echo "board-js: tests FAILED"; exit 1; fi
