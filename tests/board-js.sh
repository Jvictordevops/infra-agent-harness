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
cp "$ROOT/assets/board/board.html" "$TMP/board.html"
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
check('projects: facts', dm0.doing === 2 && dm0.waits === 3 && dm0.nearest.task.id === '1.2' && dm0.nextDue.delta === -2 && dm0.dueSoon === true && dm0.lastChange === '2030-01-30', [dm0.doing, dm0.waits]);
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
// heading
check('heading: the lists behind its numbers', hoy.projects.active.length === 3 && hoy.projects.paused.length === 1 && hoy.curso.length === 2 && hoy.espFlat.length === 3 && hoy.fechas.length === 4 && hoy.avisos.length === 7 && hoy.incoherencias.length === 4 && hoy.dormidos.length === 1 && hoy.resultados.length === 1 && hoy.delegado.length === 1, hoy.curso.length);
check('headline', B.headTitle(hoy) === 'Today, Friday 1 February', B.headTitle(hoy));
check('upcoming dates: all dated open tasks of active works, mine and others', hoy.fechas.map(x => x.task.id).join() === '1.2,2.1,2.2,4.1', hoy.fechas.map(x => x.task.id));
check('"Nothing" style items count as empty', ['Nothing', 'Nothing.', 'nothing yet.', 'Nada', 'Nada.', 'Nada todavía', 'NINGUNO', '—', '-', '- Nothing.', ''].every(x => B.isNothing(x) || x === '- Nothing.') && !B.isNothing('Nothing to report here') && !B.isNothing('Ninguno de los dos'));
// executor
check('results to review: only with a done record', hoy.resultados.length === 1 && hoy.resultados[0].task.id === '3.1' && hoy.resultados[0].phrase === 'you are the architect, review demo');
check('delegated: only after 3 days from the last brief, never without a brief date', hoy.delegado.length === 1 && hoy.delegado[0].task.id === '3.2' && hoy.delegado[0].since === 7, hoy.delegado.map(x => [x.task.id, x.since]));
const brf = (d, st, task, slug) => ({ file: 'RECORD/' + d + '.' + slug + '.' + st + '.md', date: d, slug: slug, state: st, title: slug, task: task });
const hbr = B.viewHoy(Object.assign({}, data, { works: data.works.map(w => w.slug === 'demo' ? Object.assign({}, w, { records: [
  brf('2030-01-20', 'done', '3.1', 'brief-a'),
  brf('2030-01-20', 'done', '3.2', 'brief-b'), brf('2030-01-31', 'done', '3.2', 'moved'),
  brf('2030-01-20', 'done', '3.3', 'brief-c'), brf('2030-01-25', 'done', '3.3', 'first-result'), brf('2030-01-28', 'done', '3.3', 'brief-c2')] }) : w) }), today);
check('briefs: only a .done brief goes to delegated, with the days since it', hbr.delegado.map(x => x.task.id + ':' + x.since).join() === '3.1:12,3.3:4' && hbr.resultados.map(x => x.task.id).join() === '3.2', [hbr.delegado.map(x => [x.task.id, x.since]), hbr.resultados.map(x => x.task.id)]);
// others
check('waiting: by team with counts, the executor is an agent of the owner and does not wait', JSON.stringify(hoy.esperando.map(g => g.who + ':' + g.items.length)) === JSON.stringify(['bob:2', 'carol:1']), hoy.esperando.map(g => g.who));
check('dropped tasks never show up', !JSON.stringify([hoy.fechas, hoy.resultados, hoy.delegado, hoy.esperando, P.active].map(l => JSON.stringify(l, (k, v) => k === 'work' ? undefined : v))).match(/5\.[12]/));
// dormant
check('dormant: threshold 15, active only', JSON.stringify(hoy.dormidos.map(x => x.work.slug)) === JSON.stringify(['demo-two']), hoy.dormidos.map(x => x.work.slug));
check('dormant: phrase', hoy.dormidos[0].phrase === "let's continue with demo-two");
check('dormant: threshold comes from data', B.viewHoy(Object.assign({}, data, { dormant_days: 14 }), today).dormidos.length === 2);
// inconsistencies and the merged alerts
const inc = hoy.incoherencias.map(x => x.level + ':' + (x.work ? x.work.slug : x.message));
check('inconsistencies: ERROR first, then WARN, then closed with doing', JSON.stringify(inc.slice(0, 3)) === JSON.stringify(['ERROR:error one', 'WARN:warn one', 'WARN:warn two']) && inc.length === 4 && inc[3] === 'WARN:shut', inc);
check('alerts: one list, inconsistencies then results, delegated, sleeping', hoy.avisos.map(a => a.kind).join() === 'incoh,incoh,incoh,incoh,result,deleg,dorm', hoy.avisos.map(a => a.kind));
// one classification for every count and list of waits: review, mine, agent, others
const cw = (tasks, recs, owner) => ({ path: 'work/acme/2030-01-09.cw', context: 'acme', id: '2030-01-09.cw', slug: 'cw', date: '2030-01-09', title: 'cw', type: 'prj', status: 'active', tickets: [], goal: '', status_text: '', in_progress: [], next_steps: [],
  objectives: [{ id: '1', name: 'One' }], roadmap: { tasks: tasks }, records: recs || [], lessons: 0, last_change: '2030-01-30', days_idle: 2 });
const ct = (id, who, more) => Object.assign({ id: id, name: 'Task ' + id, text: 'Task ' + id, state: 'open', section: 'Carried', objective: '1', waiting: who ? { who: who, date: null, since: null } : null }, more);
const rc = (d, slug, task, st) => ({ file: 'RECORD/' + d + '.' + slug + '.' + (st || 'done') + '.md', date: d, slug: slug, state: st || 'done', title: slug, task: task });
const cd = ws => Object.assign({}, data, { works: ws });
const cardOfW = (w) => B.viewHoy(cd([w]), today).projects.active[0];
const clsOf = (w, id) => cardOfW(w).items.filter(i => i.task.id === id)[0].cls;
check('classify: given to the executor with a result to review', clsOf(cw([ct('1.1', 'executor')], [rc('2030-01-20', 'brief', '1.1'), rc('2030-01-25', 'result', '1.1')]), '1.1') === 'review');
check('classify: given to the owner, free', clsOf(cw([ct('1.1', 'alice')]), '1.1') === 'mine');
check('classify: given to the executor, no result: an agent has it', clsOf(cw([ct('1.1', 'executor')], [rc('2030-01-30', 'brief', '1.1')]), '1.1') === 'agent');
check('classify: given to anybody else', clsOf(cw([ct('1.1', 'bob')]), '1.1') === 'others');
check('classify: the owner task that depends on another or is Blocked is nobody', clsOf(cw([ct('1.1', 'alice', { after: ['1.2'] }), ct('1.2', null)]), '1.1') === null && clsOf(cw([ct('1.1', 'alice', { section: 'Blocked' })]), '1.1') === null);
check('classify: a result to review is the owner turn even when it depends on another', clsOf(cw([ct('1.1', 'executor', { after: ['1.2'] }), ct('1.2', null)], [rc('2030-01-25', 'result', '1.1')]), '1.1') === 'review');
const counts = w => { const c = cardOfW(w); return c.mineN + '/' + c.waits; };   // yours / waiting for others
check('counts: an executor order without result is neither yours nor waiting for others', counts(cw([ct('1.1', 'executor')], [rc('2030-01-30', 'brief', '1.1')])) === '0/0');
check('counts: a result to review is yours, whoever else waits', counts(cw([ct('1.1', 'executor'), ct('1.2', 'bob')], [rc('2030-01-25', 'result', '1.1')])) === '1/1');
check('counts: a task of another waits; an own free task is yours', counts(cw([ct('1.1', 'bob')])) === '0/1' && counts(cw([ct('1.1', 'bob'), ct('1.2', 'alice')])) === '1/1');
check('counts: the owner task after another is not yours yet', counts(cw([ct('1.1', 'alice', { after: ['1.2'] }), ct('1.2', 'bob')])) === '0/1');
const cmw = cw([ct('1.1', 'executor'), ct('1.2', 'alice'), ct('1.3', 'bob'), ct('1.4', 'executor')], [rc('2030-01-25', 'result', '1.1'), rc('2030-01-20', 'brief', '1.4')]);
const cmc = cardOfW(cmw), cmh = B.viewHoy(cd([cmw]), today);
check('counters: Te tocan, esperan and the lists use the same classes', cmc.mineN === 2 && cmc.waits === 1 && cmh.espFlat.length === 1 && cmh.espFlat[0].task.id === '1.3' && cmh.resultados.length === 1, [cmc.mineN, cmc.waits]);
check('next: a result to review comes first when the chosen next is not the owner', (() => { const c = cardOfW(cw([ct('1.1', 'executor'), ct('1.2', 'bob')], [rc('2030-01-25', 'result', '1.1')])); return c.next.id === '1.1' && c.next.text === 'Review the result: Task 1.1' && c.next.mine === true; })());
check('next: the next of the data stays when it is the owner own', (() => { const c = cardOfW(Object.assign(cw([ct('1.1', 'executor'), ct('1.2', 'alice')], [rc('2030-01-25', 'result', '1.1')]), { summary: { what: '', where: '', next: { id: '1.2', text: 'Task 1.2' } } })); return c.next.id === '1.2' && c.next.text === 'Task 1.2'; })());
const nrw = (briefDate, more) => B.viewHoy(cd([cw([ct('1.1', 'executor', more)], [rc(briefDate, 'brief', '1.1')])]), today).delegado.length;
check('alerts: no answer after more than 3 days from the last brief (3 no, 4 yes), none without a brief', nrw('2030-01-29') === 0 && nrw('2030-01-28') === 1 && B.viewHoy(cd([cw([ct('1.1', 'executor')], [])]), today).delegado.length === 0);
check('alerts: an order after another open task or Blocked does not warn', nrw('2030-01-10', { section: 'Blocked' }) === 0 && B.viewHoy(cd([cw([ct('1.1', 'executor', { after: ['1.2'] }), ct('1.2', null)], [rc('2030-01-10', 'brief', '1.1')])]), today).delegado.length === 0);
check('alerts: the counter is the list: only results and answered-nothing orders, no answer shown only if any', (() => { const h = B.viewHoy(cd([cmw]), today); return h.avisos.filter(a => a.kind === 'result' || a.kind === 'deleg').length === h.resultados.length + h.delegado.length && h.delegado.length === 1; })());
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
const min = B.viewHoy(data, today).minutos;
check('quick wins: the tasks that need minutes, of the active works', min.map(i => i.task.id).join() === '2.1', min.map(i => i.task.id));
check('quick wins: label en and es', B.I18N.en.f_quick === 'Quick wins: minutes' && B.I18N.es.f_quick === 'Lo que cuesta minutos');
// Spanish
const es = B.viewHoy(Object.assign({}, data, { language: 'es', executor_word: 'ejecutor' }), today);
check('es: headline', B.headTitle(es) === 'Hoy, viernes 1 de febrero', B.headTitle(es));
check('es: phrases and dates', es.projects.active[0].items[0].phrase === 'seguimos con demo, tarea 1.2 Inventory' && es.fechas[0].due.rel === 'atrasada 2 días' && es.fechas[1].due.text === 'vie 01-02 · hoy', [es.fechas[0].due.rel, es.fechas[1].due.text]);
// Search
check('search: accents and case are ignored', B.norm('Árbol Cañón ÉL') === 'arbol canon el' && JSON.stringify(B.terms('  Gestión   CAFÉ ')) === '["gestion","cafe"]');
const acc = Object.assign({}, data, { works: data.works.map(w => w.slug === 'fresh' ? Object.assign({}, w, { title: 'Gestión del Café', repos: ['example/cafe-repo'] }) : w) });
check('search: project found without accents and with other case', B.viewProjects(acc, today, { q: 'gestion cafe' }).active.map(c => c.work.slug).join() === 'fresh' && B.viewProjects(acc, today, { q: 'CAFÉ' }).active.length === 1 && B.viewProjects(acc, today, { q: 'cafe-repo' }).active.length === 1);
check('search: all terms must match (AND)', B.viewProjects(acc, today, { q: 'gestion zzz' }).counts.projects === 0 && B.viewProjects(data, today, { q: 'demo work' }).active.map(c => c.work.slug).join() === 'demo');
check('search: project fields are title, slug, id, context, goal, tickets', ['demo-two', '2030-01-03', 'ACME', 'goal', 'acme-1'].every(q => B.viewProjects(data, today, { q }).counts.projects > 0));
const sv = B.viewProjects(data, today, { q: 'vendor' });
check('search: only a task matches, the project narrows to it', sv.active.length === 1 && sv.active[0].narrowed && sv.active[0].items.map(i => i.task.id).join() === '2.1' && sv.active[0].allCount === 10 && sv.counts.tasks === 1 && sv.active[0].groups.length === 1, sv.active.map(c => c.items.length));
check('search: show all tasks drops the narrowing', B.viewProjects(data, today, { q: 'vendor', showAll: { 'work/acme/2030-01-02.demo': true } }).active[0].items.length === 10);
check('search: project match shows all its tasks', (() => { const c = B.viewProjects(data, today, { q: 'demo work' }).active[0]; return c.items.length === 10 && !c.narrowed; })());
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
const wo = B.viewSemana(Object.assign({}, data, { commits: [{ hash: 'x', date: today, subject: 's', tasks: ['demo 1.2 Inventory', 'demo 1.1 First'] }] }), today).works.find(x => x.work.slug === 'demo');
check('week: a task a commit names is done only when the plan says so', wo.done.map(x => x.id).join() === '1.1' && wo.moved.map(x => x.id).join() === '1.2', [wo.done, wo.moved]);
const caR = ca.rows.find(r => r.work.slug === 'demo'), caC = hoy.projects.active.find(c => c.work.slug === 'demo');
check('cartera: the same count and next step as the project', caR.inProgress.length === caC.doing && caR.next === caC.next.text, [caR.inProgress, caR.next, caC.next && caC.next.text]);
const txt = B.exportPlain(wk);
check('week export: no ids, no paths, no markdown', !/\b\d+\.\d+\b/.test(txt) && !txt.includes('/') && !txt.includes('**') && !txt.includes('`'), txt);
check('week export: grouped by work title', txt.indexOf('Demo work') > 0 && txt.indexOf('Second demo') > txt.indexOf('Demo work') || txt.indexOf('Second demo') > 0);
// orders to copy
const demo = data.works[0], nm = { id: '7.1', name: 'Add the `acme` **bridge**', waiting: null };
const ord = (lg, w, t, d) => (t ? B.taskOrders(lg, w, t, d) : B.workOrders(lg, w)).map(o => o.key).join();
check('orders: project: resume, pause, close', ord('en', demo) === 'resume,pause,close', ord('en', demo));
check('orders: no pause when paused, only resume when closed', ord('en', data.works[3]) === 'resume,close' && ord('en', data.works[4]) === 'resume');
check('orders: project phrases en', B.workOrders('en', demo).map(o => o.text).join('|') === "let's continue with demo|pause the work demo (work/acme/2030-01-02.demo): status paused, README up to date, check-work, commit and push|close the work demo (work/acme/2030-01-02.demo): first tell me which tasks are still open and wait for my yes; then status closed, closing record, check-work, commit and push", B.workOrders('en', demo).map(o => o.text));
check('orders: project phrases es', B.workOrders('es', demo).map(o => o.text).join('|') === 'seguimos con demo|pon en pausa el trabajo demo (work/acme/2030-01-02.demo): status paused, README al día, check-work, commit y push|cierra el trabajo demo (work/acme/2030-01-02.demo): dime antes qué tareas quedan abiertas y espera mi sí; después status closed, record de cierre, check-work, commit y push', B.workOrders('es', demo).map(o => o.text));
check('orders: task phrases en, name in plain text', B.taskOrders('en', demo, nm, true).map(o => o.text).join('|') === "let's continue with demo, task 7.1 Add the acme bridge|I consider task 7.1 Add the acme bridge of the work demo (work/acme/2030-01-02.demo) done: strike it, remove it from In progress, record if needed, check-work, commit and push|you are the architect of demo (work/acme/2030-01-02.demo): delegate task 7.1 Add the acme bridge; show me the brief before saving it", B.taskOrders('en', demo, nm, true).map(o => o.text));
check('orders: task phrases es', B.taskOrders('es', demo, nm, true).slice(1).map(o => o.text).join('|') === 'doy por hecha la tarea 7.1 Add the acme bridge del trabajo demo (work/acme/2030-01-02.demo): táchala, quítala de In progress, record si hace falta, check-work, commit y push|eres el arquitecto de demo (work/acme/2030-01-02.demo): delega la tarea 7.1 Add the acme bridge; enséñame el brief antes de guardarlo', B.taskOrders('es', demo, nm, true).map(o => o.text));
check('orders: delegate only with the module and nobody waited on', ord('en', demo, nm, true) === 'continue,done,delegate' && ord('en', demo, nm, false) === 'continue,done' && ord('en', demo, Object.assign({}, nm, { waiting: { who: 'alice' } }), true) === 'continue,done');
// waiting age
const age = (lg, since) => B.waitAge(lg, since, today);
check('age: words', ['2030-02-01', '2030-01-31', '2030-01-20'].map(d => age('en', d).label).join('|') === 'since today|for 1 day|for 12 days' && ['2030-02-01', '2030-01-31', '2030-01-20'].map(d => age('es', d).label).join('|') === 'desde hoy|desde hace 1 día|desde hace 12 días' && age('en', null) === null);
check('age: warns from 7 days', age('en', '2030-01-25').warn === true && age('en', '2030-01-26').warn === false);
const wt = (id, who, since) => ({ id, name: id, text: '', state: 'open', section: 'New', objective: '1', waiting: { who, date: null, since } });
const aged = B.viewHoy(Object.assign({}, data, { works: [Object.assign({}, demo, { roadmap: { tasks: [
  wt('1.1', 'bob', '2030-01-30'), wt('1.2', 'bob', null), wt('1.3', 'bob', '2030-01-20'), wt('1.4', 'carol', '2030-01-10'), wt('1.5', 'dan', null), wt('1.6', 'dan', null), wt('1.7', 'erin', '2030-01-31')] } })] }), today);
check('age: teams by their oldest wait, unknown last', aged.esperando.map(g => g.who + ':' + g.max).join() === 'carol:22,bob:12,erin:1,dan:null', aged.esperando.map(g => g.who + ':' + g.max));
check('age: tasks of a team oldest first, unknown last', aged.esperando[1].items.map(i => i.task.id).join() === '1.3,1.1,1.2', aged.esperando[1].items.map(i => i.task.id));
// method health
const rec = (n, date, state) => ({ file: 'RECORD/' + date + '.r' + n + '.' + state + '.md', date, state, title: 'R' + n, task: null });
const hw = o => Object.assign({ path: 'work/acme/2030-01-02.h', context: 'acme', slug: 'h', date: '2030-01-25', status: 'active', records: [], lessons: 0 }, o);
const health = o => B.viewHealth(Object.assign({}, data, { works: [hw(o)] }), today);
const kinds = o => health(o).map(h => h.kind).join();
check('health: WIP record at 15 days, not at 14', kinds({ records: [rec(1, '2030-01-17', 'WIP')] }) === 'wip' && kinds({ records: [rec(1, '2030-01-18', 'WIP')] }) === '' && kinds({ records: [rec(1, '2030-01-01', 'done')] }) === '');
const two = health({ records: [rec(1, '2030-01-17', 'WIP'), rec(2, '2030-01-02', 'WIP'), rec(3, '2030-01-31', 'WIP')] })[0];
check('health: WIP count, oldest and names', two.text === '2 records half done, the oldest from 30 days ago' && two.names.join() === '2030-01-02.r2.WIP.md,2030-01-17.r1.WIP.md' && two.phrase === "let's continue with h", two);
check('health: README behind at 7 days, not at 6', kinds({ readme_last_change: '2030-01-10', roadmap_last_change: '2030-01-17' }) === 'readme' && kinds({ readme_last_change: '2030-01-11', roadmap_last_change: '2030-01-17' }) === '' && kinds({ roadmap_last_change: '2030-01-17' }) === '');
const ten = n => Array.from({ length: n }, (_, i) => rec(i, '2030-01-30', 'done'));
check('health: no lessons at 30 days and 10 records', kinds({ date: '2030-01-02', records: ten(10) }) === 'lessons');
check('health: not at 29 days, 9 records or with a lesson', kinds({ date: '2030-01-03', records: ten(10) }) === '' && kinds({ date: '2030-01-02', records: ten(9) }) === '' && kinds({ date: '2030-01-02', records: ten(10), lessons: 1 }) === '');
check('health: active works only', kinds({ status: 'paused', records: [rec(1, '2030-01-01', 'WIP')] }) === '' && kinds({ status: 'closed', records: [rec(1, '2030-01-01', 'WIP')] }) === '');
const sick = B.viewHoy(Object.assign({}, data, { works: data.works.map(w => w.slug === 'demo' ? Object.assign({}, w, { readme_last_change: '2030-01-01', roadmap_last_change: '2030-01-20' }) : w) }), today);
check('health: outside the number of alerts', sick.health.length === 1 && sick.avisos.length === hoy.avisos.length, sick.health);
// open pull requests
const prl = (repo, n) => ({ url: 'https://github.com/' + repo + '/pull/' + n, repo, number: n });
const pt = (id, who, since, prs, state) => ({ id, name: 'Task ' + id, text: '', state: state || 'open', section: 'New', objective: '1', waiting: who ? { who, date: null, since } : null, prs });
const prw = (o, tasks) => Object.assign({}, demo, o || {}, { roadmap: { tasks } });
const prHoy = tasks => B.viewHoy(Object.assign({}, data, { works: [prw({}, tasks)] }), today).prs;
check('prs: none, the section is empty (also with tasks that have no prs field)', prHoy([pt('1.1', 'bob', '2030-01-20', [])]).length === 0 && prHoy([{ id: '1.1', name: 'n', text: '', state: 'open', section: 'New', objective: '1', waiting: null }]).length === 0 && hoy.prs.length === 0);
const some = prHoy([pt('1.1', 'bob', '2030-01-30', [prl('acme/web', 12)]), pt('1.2', 'alice', '2030-01-10', [prl('acme/api', 7), prl('acme/web', 8)]), pt('1.3', null, null, [prl('acme/web', 3)]), pt('1.4', 'bob', '2030-01-30', [prl('acme/web', 30)], 'done'), pt('1.5', 'bob', '2030-01-30', [prl('acme/web', 31)], 'dropped')]);
check('prs: open tasks only, longest wait first, unknown last', some.map(x => x.label).join() === 'acme/api#7,acme/web#8,acme/web#12,acme/web#3', some.map(x => x.label));
check('prs: wait, who and owner', some[0].age.days === 22 && some[0].age.warn === true && some[0].who === 'alice' && some[0].mine === true && some[2].age.days === 2 && some[2].age.warn === false && some[2].mine === false && some[3].age === null && some[3].who === null, some.map(x => [x.label, x.who, x.mine, x.age && x.age.days]));
check('prs: a link that is not a github pull request is ignored', prHoy([pt('1.1', 'bob', '2030-01-20', [{ url: 'https://example.com/acme/web/pull/1', repo: 'acme/web', number: 1 }, { url: 'javascript:alert(1)', repo: 'x/y', number: 2 }])]).length === 0);
check('prs: paused and closed works do not list them', B.viewHoy(Object.assign({}, data, { works: [prw({ status: 'paused' }, [pt('1.1', 'bob', '2030-01-20', [prl('acme/web', 1)])]), prw({ status: 'closed', slug: 'z', path: 'work/acme/z' }, [pt('1.1', 'bob', '2030-01-20', [prl('acme/web', 2)])])] }), today).prs.length === 0);
const hp = tasks => B.viewHealth(Object.assign({}, data, { works: [prw({ path: 'work/acme/2030-01-02.h', slug: 'h', date: '2030-01-25', status: 'active', records: [], lessons: 0 }, tasks)] }), today).filter(h => h.kind === 'pr');
check('prs health: warns from 7 days, not at 6, not without a date', hp([pt('1.1', 'bob', '2030-01-25', [prl('acme/web', 1)])]).length === 1 && hp([pt('1.1', 'bob', '2030-01-26', [prl('acme/web', 1)])]).length === 0 && hp([pt('1.1', 'bob', null, [prl('acme/web', 1)])]).length === 0 && hp([pt('1.1', null, null, [prl('acme/web', 1)])]).length === 0);
const hw1 = hp([pt('1.1', 'bob', '2030-01-10', [prl('acme/web', 1)]), pt('1.2', 'bob', '2030-01-01', [prl('acme/api', 2), prl('acme/web', 3)]), pt('1.3', 'bob', '2030-01-30', [prl('acme/web', 4)])])[0];
check('prs health: one entry per work with its count and the PR names', hw1.text === '3 pull requests waiting 7 days or more' && hw1.names.map(n => n.text).join() === 'acme/web#1,acme/api#2,acme/web#3' && hw1.names[0].href === 'https://github.com/acme/web/pull/1', hw1);
check('prs health: singular, and in Spanish', hp([pt('1.1', 'bob', '2030-01-10', [prl('acme/web', 1)])])[0].text === '1 pull request waiting 7 days or more' && B.viewHealth(Object.assign({}, data, { language: 'es', works: [prw({ slug: 'h', status: 'active', records: [], lessons: 0 }, [pt('1.1', 'bob', '2030-01-10', [prl('acme/web', 1)])])] }), today).filter(h => h.kind === 'pr')[0].text === '1 PR esperando 7 días o más');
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
// Harness: view model of the blocks
const hb = { window_days: 30, from: '2030-01-03', to: '2030-02-01', total: 15, real: 11, dev: 4, by_guard: [{ guard: 'ro-guard', real: 8, dev: 2 }],
  by_day: [{ date: '2030-01-31', real: 7, dev: 2, guards: {} }, { date: '2030-01-03', real: 1, dev: 0, guards: {} }],
  reasons: [{ id: '1', guard: 'ro-guard', reason: 'r1', tool: 'ssh', real: 7, dev: 2, last: '2030-01-31', peak: 7, peak_day: '2030-01-31', friction: true, false_positive: 0 },
    { id: '2', guard: 'credential-guard', reason: 'r2', tool: 'awk', real: 2, dev: 0, last: '2030-01-30', peak: 2, peak_day: '2030-01-30', friction: false, false_positive: 1 },
    { id: '3', guard: 'credential-guard', reason: 'r3', tool: 'cat', real: 0, dev: 1, last: '2030-01-30', peak: 0, peak_day: null, friction: false, false_positive: 0 }],
  commands: { '1': [{ ts: 't', cwd: '/x', scope: 'real', command: 'c1' }] } };
const hv = B.viewHarness(Object.assign({}, data, { blocks: hb }), today);
check('harness: no log, no view', B.viewHarness(Object.assign({}, data, { blocks: null }), today) === null && B.viewHarness(data, today) === null);
check('harness: every day of the window, in order, zeros included', hv.days.length === 30 && hv.days[0].date === '2030-01-03' && hv.days[29].date === '2030-02-01' && hv.days[28].real === 7 && hv.days[10].real === 0 && hv.maxDay === 9, [hv.days.length, hv.maxDay]);
check('harness: totals, friction and false positives counted over the reasons', hv.total === 15 && hv.real === 11 && hv.dev === 4 && hv.friction === 1 && hv.fp === 1, [hv.friction, hv.fp]);
check('harness: real-work reasons apart from development-only, commands attached by id', hv.reasons.map(r => r.id).join() === '1,2' && hv.devOnly.map(r => r.id).join() === '3' && hv.reasons[0].commands.length === 1 && hv.reasons[1].commands.length === 0);
const tpm = (m, o) => Object.assign({ schema: 1, machine: m, generated_at: '2030-02-01T08:00:00+01:00', harness: {}, doctor: {}, self: false }, o || {});
const ttv = B.viewTeams(Object.assign({}, data, { posture: [tpm('host-a', { self: true }), tpm('host-b', { generated_at: '2030-01-29T10:00:00+01:00' }), tpm('host-c', { generated_at: '2030-01-30T10:00:00+01:00' })] }), today);
check('machines: view model keeps the order, the age and flags old data after 2 days', ttv.map(t => t.machine).join() === 'host-a,host-b,host-c' && ttv[0].self === true && ttv[0].old === false && ttv[1].age === 3 && ttv[1].old === true && ttv[2].age === 2 && ttv[2].old === false, ttv.map(t => [t.machine, t.age, t.old]));
check('machines: no posture, no cards', B.viewTeams(data, today).length === 0 && B.viewTeams(Object.assign({}, data, { posture: [] }), today).length === 0);
// ---- the redesigned Hoy and ficha: groups, next, counters that filter, news, documents
const cardOf = (dd, slug) => B.buildCards(dd, today).find(c => c.work.slug === slug);
const mkWork = (slug, tasks, extra) => Object.assign({ path: 'work/acme/2030-01-09.' + slug, context: 'acme', id: '2030-01-09.' + slug, slug, date: '2030-01-09', title: slug, type: 'prj', status: 'active', tickets: [], goal: '', status_text: '',
  in_progress: [], next_steps: [], objectives: [{ id: '1', name: 'One' }, { id: '2', name: 'Two' }], roadmap: { tasks }, records: [], lessons: 0, last_change: '2030-01-30', days_idle: 2 }, extra || {});
const tk = (id, who, more) => Object.assign({ id, name: 'Task ' + id, text: 'Task ' + id, state: 'open', section: 'Carried', objective: id.split('.')[0], waiting: who ? { who, date: null } : null }, more);
const gd = Object.assign({}, data, { works: [
  mkWork('need', [tk('1.1', 'alice'), tk('1.2', 'bob')]), mkWork('after', [tk('1.1', 'alice', { after: ['1.2'] }), tk('1.2', 'bob')]), mkWork('blocked', [tk('1.1', 'alice', { section: 'Blocked' }), tk('1.2', 'bob')]),
  mkWork('wait', [tk('1.1', 'bob')]), mkWork('run', [tk('1.1', null)]), mkWork('empty', [])] });
check('counts: yours only with an open task that is not after another one and not blocked', ['need', 'after', 'blocked', 'wait', 'run', 'empty'].map(x => cardOf(gd, x).mineN).join() === '1,0,0,0,0,0', ['need', 'after', 'blocked'].map(x => cardOf(gd, x).mineN));
check('task item: after, blocked, explanation and documents come from the data', (() => { const it = B.taskItem(gd.works[1], Object.assign({}, gd.works[1].roadmap.tasks[0], { explain: { why: 'w', steps: ['a', 'b'], done: 'd' }, brief: { file: 'f' } }), today, 'en', 'alice'); return it.after.join() === '1.2' && it.exp.any && it.exp.steps.length === 2 && it.exp.why === 'w' && it.brief.file === 'f' && it.result === null && !B.taskItem(gd.works[2], gd.works[2].roadmap.tasks[0], today, 'en', 'alice').exp.any && B.taskItem(gd.works[2], gd.works[2].roadmap.tasks[0], today, 'en', 'alice').blocked; })());
const nx = B.nextOf({ summary: { next: { id: '1.2', text: 'Ignored, the task name wins' } } }, cardOf(gd, 'need').items, 'alice');
check('next: the open task it names, who has it and how big', nx.id === '1.2' && nx.text === 'Task 1.2' && nx.who === 'bob' && !nx.mine && nx.item.task.id === '1.2', nx);
check('next: a text without a known open task stays as text, none without data', (() => { const n = B.nextOf({ summary: { next: { id: null, text: 'Free **words**' } } }, [], 'alice'); return n.id === null && n.text === 'Free words' && n.item === null && B.nextOf({}, [], 'alice') === null && B.nextOf({ summary: { next: null } }, [], 'alice') === null; })());
const sg = B.stagesOf({ objectives: [{ id: '1', name: 'A' }, { id: '1.1', name: 'sub' }, { id: '2', name: 'B' }, { id: '3', name: 'C' }, { id: '4', name: 'D' }] }, [{ objective: '1', state: 'done' }, { objective: '1', state: 'done' }, { objective: '2', state: 'done' }, { objective: '2', state: 'open' }, { objective: '3', state: 'open' }]);
check('stages: one per top-level objective with its share, the first unfinished is the current one', sg.map(x => x.id + ':' + x.state + ':' + x.pct).join() === '1:done:100,2:now:50,3:later:0,4:later:0', sg.map(x => x.id + x.state));
check('progress: the real count of the data replaces the current revision only when there is one', (() => { const c = cardOf(Object.assign({}, data, { works: [mkWork('p', [tk('1.1', null)], { progress: { done: 30, open: 16, total: 46, source: 'all' } })] }), 'p'); return c.done === 30 && c.total === 46 && c.pct === 65 && cardOf(gd, 'run').total === 1; })());
const opw = Object.assign({}, mkWork('op', [tk('1.1', 'alice'), tk('1.2', null, { state: 'doing' })], { objectives: [{ id: '1', name: 'One' }, { id: '2', name: 'Two' }, { id: '3', name: 'Three' }],
  progress: { done: 4, open: 2, total: 6, source: 'current', objectives: [{ id: '1', done: 1, open: 2, total: 3, done_tasks: [{ id: '1.7', name: 'Old done' }] }, { id: '2', done: 2, open: 0, total: 2, done_tasks: [{ id: '2.1', name: 'A' }, { id: '2.2', name: 'B' }] }] } }));
check('stages: done and total per objective come from the data count, not from the current revision', B.stagesOf(opw, opw.roadmap.tasks).map(x => x.id + ':' + x.done + '/' + x.total + ':' + x.state).join() === '1:1/3:now,2:2/2:done,3:0/0:later', B.stagesOf(opw, opw.roadmap.tasks).map(x => x.id + x.state));
check('objectives: the done names come from the data, the finished objective has none open', (() => { const p = B.objProgress(opw, []); return p['1'].doneTasks[0].name === 'Old done' && p['2'].open === 0 && p['2'].doneTasks.length === 2; })());
check('objectives: without the count of the data, the current revision', (() => { const p = B.objProgress(mkWork('x', [tk('1.1', null, { state: 'done' }), tk('1.2', null)]), [tk('1.1', null, { state: 'done' }), tk('1.2', null)]); return p['1'].done === 1 && p['1'].open === 1 && p['1'].doneTasks[0].id === '1.1'; })());
check('next: carries the objective of the task', B.nextOf(mkWork('n', [tk('1.2', 'bob')], { summary: { next: { id: '1.2', text: 'Two' } } }), [], 'alice').obj.name === 'One' && B.nextOf(mkWork('n', [], { summary: { next: { id: '2.5', text: 'x' } } }), [], 'alice').obj.name === 'Two');
const pw = mkWork('pz', [tk('1.1', null, { state: 'doing' })], { status: 'paused' });
check('counters: a paused project is in no list', B.viewHoy(Object.assign({}, data, { works: [pw, mkWork('lv', [tk('1.1', null, { state: 'doing' })])] }), today).curso.map(x => x.work.slug).join() === 'lv');
check('ficha: a finished objective is listed with its done tasks and no open ones', (() => { const f = B.viewFicha(Object.assign({}, data, { works: [opw] }), opw.path, today); const g = f.open.filter(x => x.objective === '2')[0]; return !!g && g.items.length === 0 && g.prog.doneTasks.length === 2 && f.open.map(x => x.objective).join() === '1,2' && f.objectives.filter(o => o.id === '1')[0].total === 3 && f.planNow === true; })());
check('ficha: the date of where we are comes apart', B.viewFicha(Object.assign({}, data, { works: [Object.assign({}, opw, { summary: { what: '', where: 'x.', where_date: '2030-01-03', next: null } })] }), opw.path, today).whereDate === '2030-01-03');
const nw = { records: [{ file: 'a', slug: 'x' }, { file: 'b', slug: 'brief-y' }, { file: 'c', slug: 'result' }, { file: 'd', slug: 'brief' }] };
check('news: records not seen, never a brief, none when nothing is known', B.newsOf(nw, ['a']).map(r => r.file).join() === 'c' && B.newsOf(nw, null).length === 0 && B.newsOf(nw, undefined).length === 0 && B.newsOf(nw, ['a', 'c']).length === 0);
check('images: only base64 png, jpeg and svg', B.safeImg('data:image/png;base64,AAAA') === 'data:image/png;base64,AAAA' && B.safeImg('data:image/svg+xml;base64,PHN2Zy8+') !== null && B.safeImg('data:image/jpeg;base64,/9j/4A==') !== null && B.safeImg('data:text/html;base64,AAAA') === null && B.safeImg('javascript:alert(1)') === null && B.safeImg('data:image/png;base64,AA"AA') === null && B.safeImg('https://example.com/x.png') === null && B.safeImg(null) === null);
check('documents: blocks of text, lists and code, html stays text', JSON.stringify(B.docBlocks('# T\n\nplain <b>x</b>\n- a\n- b\n1. one\n```\n<script>alert(1)</script>\n```\n> quote')) === JSON.stringify([{ k: 'h', t: 'T' }, { k: 'p', t: 'plain <b>x</b>' }, { k: 'li', t: 'a' }, { k: 'li', t: 'b' }, { k: 'oli', t: 'one' }, { k: 'pre', t: '<script>alert(1)</script>' }, { k: 'p', t: 'quote' }]));
check('compact waiting list: one list, the longest wait first', hoy.espFlat.map(x => x.who).join() === hoy.esperando.flatMap(g => g.items).sort((a, b) => (b.age ? b.age.days : -1) - (a.age ? a.age.days : -1) || (a.who < b.who ? -1 : a.who > b.who ? 1 : 0)).map(x => x.who).join() && hoy.espFlat.length === hoy.esperando.reduce((n, g) => n + g.items.length, 0));
check('texts: columns, explanation and filters exist in both languages', ['col_backlog', 'col_sprint', 'col_development', 'col_done', 'col_label', 't_todo', 'x_mine', 'x_news', 'x_next', 'x_why', 'x_steps', 'x_done_when', 'x_unexplained', 'x_brief', 'x_result', 'x_after', 'x_blocked', 'x_back_hoy', 'x_back_cart'].every(k => B.I18N.en[k] && B.I18N.es[k]) && B.I18N.es.x_why === 'Para qué' && B.I18N.es.x_done_when === 'Hecha cuando' && B.I18N.es.col_label === 'Columna');
// ---- the columns of Hoy
const wat = (status, last) => ({ path: 'p', status, last_change: last });
check('columns: the one each work has by itself, with changes of the last three days in Development', [wat('closed', '2030-02-01'), wat('dropped', null), wat('paused', '2030-02-01'), wat('active', '2030-02-01'), wat('active', '2030-01-29'), wat('active', '2030-01-28'), wat('active', null), wat(undefined, '2030-02-01')].map(w => B.autoColumn(w, null, today)).join() === 'done,done,backlog,development,development,sprint,sprint,development');
check('columns: a project that waits for others is in Sprint although it has changes', B.autoColumn(wat('active', '2030-02-01'), { state: { k: 'wait' } }, today) === 'sprint' && B.autoColumn(wat('active', '2030-02-01'), { state: { k: 'you' } }, today) === 'development');
const live1 = mkWork('a', [], { last_change: '2030-01-10' }), mvd = { [live1.path]: { col: 'development', from: 'sprint' } };
check('columns: a card moved by hand stays while the project keeps its own column, and goes back when that changes', B.columnOf(live1, null, mvd, today) === 'development' && B.columnOf(Object.assign({}, live1, { status: 'paused' }), null, mvd, today) === 'backlog' && B.columnOf(Object.assign({}, live1, { status: 'closed' }), null, mvd, today) === 'done' && B.movedTo(Object.assign({}, live1, { last_change: today }), null, mvd, today) === null);
check('columns: only between Sprint and Development, whatever is stored', B.canMove('sprint', 'development') && B.canMove('development', 'sprint') && !B.canMove('sprint', 'done') && !B.canMove('backlog', 'sprint') && B.columnOf(live1, null, { [live1.path]: { col: 'done', from: 'sprint' } }, today) === 'sprint' && B.columnOf(live1, null, { [live1.path]: 'done' }, today) === 'sprint');
const shut = (slug, last, extra) => mkWork(slug, [tk('1.1', null)], Object.assign({ status: 'closed', last_change: last }, extra));
const bd = Object.assign({}, data, { works: [mkWork('open', [tk('1.1', null, { state: 'doing' })]), mkWork('moved', [])].concat([1, 2, 3, 4, 5, 6, 7].map(n => shut('c' + n, '2030-01-0' + n)), [shut('gone', '2030-01-31', { status: 'dropped' }), shut('other', '2030-01-30', { context: 'zeta' })]) });
const colsOf = (f, moves, order) => B.boardColumns(bd, B.viewProjects(bd, today, f), moves || {}, today, f, order);
const names = (cols, k) => cols.filter(c => c.key === k)[0].items.map(x => x.work.slug).join();
check('columns: the four of them, in order', colsOf({}).map(c => c.key).join() === 'backlog,sprint,development,done');
check('columns: Done has the five latest closed works, never a dropped one', names(colsOf({}), 'done') === 'other,c7,c6,c5,c4', names(colsOf({}), 'done'));
check('columns: the order made by hand wins, and a card nobody placed goes first', (() => { const two = Object.assign({}, bd, { works: ['a', 'b', 'c'].map(n => mkWork(n, [], { last_change: '2030-01-01' })) }), pth = n => 'work/acme/2030-01-09.' + n; const v = o => names(B.boardColumns(two, B.viewProjects(two, today, {}), {}, today, {}, o), 'sprint'); return v() === 'a,b,c' && v({ sprint: two.works.map(w => w.path).reverse() }) === 'c,b,a' && v({ sprint: [two.works[2].path, two.works[0].path] }) === 'b,c,a'; })());
check('columns: a search brings the closed works that match, however old', names(colsOf({ q: 'c1' }), 'done') === 'c1' && names(colsOf({ q: 'gone' }), 'done') === 'gone');
check('columns: the context filter counts for closed works', names(colsOf({ ctx: ['zeta'] }), 'done') === 'other');
check('card title: without the [tag] it starts with', B.shortTitle('[Acme] Web') === 'Web' && B.shortTitle('Web [old]') === 'Web [old]' && B.shortTitle('[Only]') === '[Only]');
const twice = B.viewHoy(Object.assign({}, data, { works: [prw({}, [pt('1.1', 'bob', '2030-01-30', [prl('acme/web', 1)]), pt('1.2', 'bob', '2030-01-10', [prl('acme/web', 1), prl('acme/web', 1)]), pt('1.3', null, null, [prl('acme/web', 2)])])] }), today).prs;
check('prs: one entry per link, with every task that names it and the longest wait', twice.map(x => x.label).join() === 'acme/web#1,acme/web#2' && twice[0].tasks.map(y => y.task.id).join() === '1.2,1.1' && twice[0].age.days === 22, twice.map(x => [x.label, x.tasks.length]));
check('prs health: a link named by two tasks counts once', hp([pt('1.1', 'bob', '2030-01-10', [prl('acme/web', 1)]), pt('1.2', 'bob', '2030-01-10', [prl('acme/web', 1)])])[0].text === '1 pull request waiting 7 days or more');
const mg = (repo, n) => Object.assign(prl(repo, n), { merged: true });
check('prs: a merged one is not in the list of open ones, also when its task is open', prHoy([pt('1.1', 'bob', '2030-01-10', [mg('acme/web', 1), prl('acme/web', 2)])]).map(x => x.label).join() === 'acme/web#2');
check('prs health: a merged one does not wait', hp([pt('1.1', 'bob', '2030-01-10', [mg('acme/web', 1)])]).length === 0 && hp([pt('1.1', 'bob', '2030-01-10', [mg('acme/web', 1), prl('acme/web', 2)])])[0].text === '1 pull request waiting 7 days or more');
check('texts: open pull requests in both languages', B.I18N.en.s_prs_open === 'Open pull requests' && B.I18N.es.s_prs_open === 'PR abiertas');
check('texts: the two languages have the same words', Object.keys(B.I18N.en).sort().join() === Object.keys(B.I18N.es).sort().join(), Object.keys(B.I18N.en).filter(x => !(x in B.I18N.es)).concat(Object.keys(B.I18N.es).filter(x => !(x in B.I18N.en))));
// ---- whose turn it is, the path, areas and GitHub
const stw = mkWork('st', [tk('1.1', 'alice', { short: 'Plain one' }), tk('1.2', 'bob'), tk('1.3', null, { after: ['1.1'] }), tk('2.1', null, { state: 'doing' }), tk('2.2', null)], {
  stages: [{ name: 'First', goal: 'Base', ordered: true, ids: ['1.9'], open: [] }, { name: 'Second', goal: '', ordered: true, ids: ['2.1', '1.2', '1.1'], open: ['2.1', '1.2', '1.1'] }, { name: 'Third', goal: '', ordered: true, ids: ['1.3'], open: ['1.3'] }, { name: 'Aside', goal: '', ordered: false, ids: [], open: [] }] });
const stc = o => B.buildCards(Object.assign({}, data, { works: [Object.assign({}, stw, o)] }), today)[0], st0 = stc({});
check('path: the stages in order, each with its tasks as the plan lists them, and the tasks nobody listed', st0.route.plan && st0.route.ord.map(s => s.n + s.name + ':' + s.state + ':' + s.items.map(i => i.task.id).join('+')).join() === '1First:done:,2Second:now:2.1+1.2+1.1,3Third:later:1.3' && st0.route.out.map(s => s.name + ':' + s.items.map(i => i.task.id).join('+')).join() === 'Aside:,Without a stage:2.2', st0.route);
check('path: every open task is there once', st0.inOrder.map(i => i.task.id).join() === '2.1,1.2,1.1,1.3,2.2');
check('path: without stages, the objectives', (() => { const r = stc({ stages: [] }).route; return !r.plan && r.ord[0].n === '1' && r.ord[0].items.length > 0 && r.ord.concat(r.out).reduce((n, s) => n + s.items.length, 0) === 5; })());
check('task state: yours, waiting, after another, started, nothing', st0.inOrder.map(i => B.taskState(i, 'en')).map(s => s.k + ':' + s.text).join() === 'doing:Started,wait:Waiting for bob,you:Your turn,next:After: Plain one,:', st0.inOrder.map(i => B.taskState(i, 'en')));
check('card: whose turn it is and the action, in plain words', st0.state.k === 'you' && st0.state.line === 'Plain one', st0.state);
check('card: the next step decides: a project whose next step waits for others waits, although there is something of yours', stc({ summary: { next: { id: '1.2', text: 'x' } } }).state.k === 'wait' && stc({ status: 'paused' }).state.k === 'off');
check('card: with nobody in turn, moving or stopped by the days without changes', (() => { const f = d => B.buildCards(Object.assign({}, data, { works: [mkWork('q', [tk('1.1', null)], { days_idle: d })] }), today)[0].state.k; return f(1) === 'go' && f(4) === 'idle'; })());
const ghp = (n, o) => Object.assign({ url: 'https://github.com/acme/web/pull/' + n, repo: 'acme/web', number: n, title: 'T' + n, date: '2030-01-25', draft: false, review: 'none', checks: 'none', failing: [], head: 'b', account: 'alice', personal: false, link: null }, o);
const ghw = mkWork('gh', [tk('1.1', 'bob', { waiting: { who: 'bob', date: null, since: '2030-01-02' }, prs: [prl('acme/web', 1)] }), tk('1.2', null)]), own = mkWork('own', [], { personal: true, context: 'home' });
const ghd = Object.assign({}, data, { works: [ghw, own], areas: true, github: { sources: [{ account: 'alice', host: null, at: '2030-02-01T08:00:00+00:00', ok: true, error: '' }],
  prs: [ghp(1), ghp(2, { link: { path: ghw.path, task: null, open: false } }), ghp(3), ghp(4, { personal: true }), ghp(5, { url: 'javascript:alert(1)' })],
  branches: [{ repo: 'acme/web', name: 'feat/x', date: '2030-01-20', subject: 's', account: 'alice', personal: false, places: ['github'], unpushed: false, pr: null, link: { path: ghw.path, task: '1.2', open: true } }, { repo: 'acme/web', name: 'old/y', date: '2030-01-15', subject: 's', account: 'alice', personal: false, places: ['github'], unpushed: false, pr: { number: 9, state: 'merged' }, link: { path: ghw.path, task: null, open: false } }, { repo: 'bad repo', name: 'z', places: [], link: null }], links: {} } });
const gprs = B.openPrs(ghd, today);
check('github: each open pull request once, the ones of the tasks first, a link that is not one never', gprs.map(x => x.pr.number).join() === '1,4,3,2' && gprs[0].tasks.length === 1 && gprs[3].work === ghw && gprs[3].tasks.length === 0 && gprs[1].work === null, gprs.map(x => x.pr.number));
check('github: a pull request does not wait since before it was opened', gprs[0].age.days === 7, gprs[0].age);
check('github: a branch finds its task, and one already merged is only there to delete', B.branchList(ghd, today).map(b => b.branch.name + ':' + (b.task ? b.task.id : '-') + ':' + b.left).join() === 'feat/x:1.2:false,old/y:-:true', B.branchList(ghd, today).map(b => b.branch.name));
check('github: only branches of works that are not closed, not older than the work nor with their pull request closed', (() => {
  const w = (s, o) => mkWork(s, [], Object.assign({ path: 'work/acme/2030-01-10.' + s, date: '2030-01-10' }, o)), b = (n, s, o) => Object.assign({ repo: 'acme/web', name: n, date: '2030-01-20', places: ['laptop'], unpushed: true, pr: null, link: s && { path: 'work/acme/2030-01-10.' + s, task: null, open: false } }, o);
  const d = Object.assign({}, ghd, { works: [w('on'), w('off', { status: 'paused' }), w('end', { status: 'closed' }), w('out', { status: 'dropped' })], github: { sources: [], prs: [], links: {}, branches: [b('mine', 'on'), b('paused', 'off'), b('closed', 'end'), b('dropped', 'out'), b('none', null), b('older', 'on', { date: '2030-01-09' }), b('refused', 'on', { unpushed: false, pr: { number: 1, state: 'closed' } }), b('refused-new', 'on', { pr: { number: 2, state: 'closed' } })] } });
  const got = B.branchList(d, today).map(x => x.branch.name).join(); return got === 'mine,paused,refused-new' || got; })() === true);
const wa = B.partData(ghd, { area: 'work' }), pa = B.partData(ghd, { area: 'personal' }), wc = B.partData(ghd, { area: 'work', ctx: ['acme'] });
check('areas: works, pull requests and branches of each side, with the colours of the whole', wa.works.length === 1 && wa.github.prs.filter(p => p.personal).length === 0 && pa.works[0] === own && pa.github.prs.length === 1 && pa.github.branches.length === 0 && B.ctxSlot(pa, 'home') === B.ctxSlot(ghd, 'home'));
check('pull requests: (merged) in the plan wins over an older reading of GitHub', (() => { const u = ghd.github.prs[0].url, w = Object.assign({}, ghd.works[0], { roadmap: { tasks: [Object.assign({}, ghd.works[0].roadmap.tasks[0], { prs: [{ url: u, repo: 'acme/web', number: 1, merged: true }] })] } }); return !B.viewHoy(Object.assign({}, ghd, { works: [w] }), today).prs.some(x => x.pr.url === u); })());
check('areas: with a context, only what belongs to its works', wc.github.prs.map(p => p.number).join() === '2' && wc.github.branches.map(b => b.name).join() === 'feat/x,old/y' && B.partData(ghd, {}) === ghd);
const note = (o, h) => B.githubNote(Object.assign({}, ghd, { today, github: { sources: [Object.assign({}, ghd.github.sources[0], o)] } }), Date.parse('2030-02-01T' + (h || '09') + ':00:00Z'));
check('github: the time of the reading, and a warning when it failed or is old', note({}).text === 'GitHub 08:00' && !note({}).bad && note({ ok: false, error: 'unreachable' }).bad && note({ ok: false, error: 'unreachable' }).why === 'alice: the other machine does not answer' && note({ at: '2030-01-30T08:00:00+00:00' }).bad && note({ at: null }).text === 'GitHub not read yet' && B.githubNote(data, 0) === null, note({}));
check('alerts: a plan three days behind the project', B.viewHoy(Object.assign({}, data, { works: [mkWork('bh', [], { plan_behind: { days: 3, commits: 2 } }), mkWork('ok', [], { plan_behind: { days: 1, commits: 1 } })] }), today).avisos.filter(a => a.kind === 'plan').map(a => a.work.slug).join() === 'bh');
process.exit(fail);
JS

# The page itself, on a minimal DOM: what is rendered and what the buttons copy
cat > "$TMP/dom.js" <<'JS'
const fs = require('fs');
const [, , dir] = process.argv;
let fail = 0;
function check(name, ok, got) { if (!ok) { fail = 1; let g = ''; try { g = got === undefined ? '' : ' (got ' + JSON.stringify(got) + ')'; } catch (e) { g = ''; } console.log('FAIL: ' + name + g); } }
class Node {
  constructor(tag) { this.tagName = tag; this.children = []; this.attrs = {}; this.className = ''; this.style = {}; this.dataset = {}; this.listeners = {}; this.parent = null; }
  get classList() { const n = this, l = () => n.className.split(' ').filter(Boolean); return {
    add: c => { if (!l().includes(c)) n.className = l().concat(c).join(' '); }, remove: c => { n.className = l().filter(x => x !== c).join(' '); },
    contains: c => l().includes(c), toggle: (c, on) => { const add = on === undefined ? !l().includes(c) : on; if (add) n.classList.add(c); else n.classList.remove(c); } }; }
  setAttribute(k, v) { this.attrs[k] = v; if (k === 'class') this.className = v; }
  getAttribute(k) { return k in this.attrs ? this.attrs[k] : null; }
  appendChild(c) { c.parent = this; this.children.push(c); return c; }
  get parentNode() { return this.parent; }
  removeChild(c) { this.children = this.children.filter(x => x !== c); c.parent = null; return c; }
  addEventListener(k, f) { this.listeners[k] = f; }
  set textContent(v) { this.children = []; if (v !== '') this.appendChild(text(v)); }
  get textContent() { return this.tagName === '#text' ? this.value : this.children.map(c => c.textContent).join(''); }
  contains(n) { while (n) { if (n === this) return true; n = n.parent; } return false; }
  focus() {} scrollIntoView() {} closest(t) { let n = this; while (n && n.tagName !== t) n = n.parent; return n; }
  querySelectorAll(sel) { return sel[0] === '.' ? all(this, x => x.className.split(' ').includes(sel.slice(1))) : []; }
  getBoundingClientRect() { return { left: 100 }; }
}
function text(v) { const n = new Node('#text'); n.value = String(v); return n; }
function all(n, f, out = []) { if (f(n)) out.push(n); n.children.forEach(c => all(c, f, out)); return out; }
const cls = (n, c) => all(n, x => x.className.split(' ').includes(c));
const tag = (n, t) => all(n, x => x.tagName === t);
function page(data, hash, store = {}, local) {
  const ticks = [];
  const ids = {}; ['top', 'main', 'foot', 'toast', 'board-data', 'dlg', 'dlgx', 'dlgimg', 'pdlg', 'pwin'].forEach(i => { ids[i] = new Node('div'); });
  ids['board-data'].textContent = JSON.stringify(data);
  const on = {}, copied = [];
  const document = { createElement: t => new Node(t), createElementNS: (_, t) => new Node(t), createTextNode: text, getElementById: i => ids[i] || null,
    addEventListener: (k, f) => { on[k] = f; }, documentElement: new Node('html'), body: new Node('body'), activeElement: null, visibilityState: 'visible' };
  const win = { addEventListener() {}, scrollTo() {}, scrollY: 0 }, loc = { hash, pathname: '/', search: '', reloads: 0, reload() { this.reloads++; } };
  const session = { getItem: k => k in store ? JSON.stringify(store[k]) : null, setItem: (k, v) => { store[k] = JSON.parse(v); } };
  const lst = local === undefined ? { getItem: () => null, setItem() {} } : local && local.fail ? { getItem() { throw new Error('denied'); }, setItem() { throw new Error('denied'); } } : { getItem: k => k in local ? JSON.stringify(local[k]) : null, setItem: (k, v) => { local[k] = JSON.parse(v); } };
  const navigator = { clipboard: { writeText: t => { copied.push(t); return Promise.resolve(); } } };
  new Function('document', 'window', 'location', 'navigator', 'sessionStorage', 'localStorage', 'setInterval', 'setTimeout', 'history',
    fs.readFileSync(dir + '/app.js', 'utf8'))(document, win, loc, navigator, session, lst, f => { ticks.push(f); return 0; }, () => 0, {});
  return { main: ids.main, top: ids.top, win: ids.pwin, dlg: ids.pdlg, toast: ids.toast, loc, on, copied, ticks, body: document.body, root: document.documentElement };
}
// the card of a project and its window: press the card and give back what the window shows
const cardBtn = (pg, name) => cls(pg.main, 'kcard').find(c => c.textContent.includes(name)) || new Node('none');
const openCard = (pg, name) => { const c = cardBtn(pg, name); if (c.onclick) c.onclick(); return pg.win; };
const colName = c => c.attrs['data-col'], colCards = (pg, k) => cls(cls(pg.main, 'kcol').find(c => colName(c) === k) || new Node('none'), 'kcard');
const colOf = (pg, name) => ['backlog', 'sprint', 'development', 'done'].find(k => colCards(pg, k).some(c => c.textContent.includes(name)));
const data = JSON.parse(fs.readFileSync(dir + '/fixture.json', 'utf8'));
// the line under the date: tasks in progress, waiting for others, pull requests, upcoming dates, alerts
const hbtn = pg => cls(pg.main, 'hbtn'), LISTS = { curso: 0, esperando: 1, prs: 2, fechas: 3, avisos: 4 };
const htext = (pg, i) => (hbtn(pg)[i] || new Node('none')).textContent;
const openList = (pg, id) => { const b = hbtn(pg)[LISTS[id]]; if (b && b.getAttribute('aria-expanded') !== 'true') b.onclick(); return cls(pg.main, 'side-card')[0] || new Node('none'); };
const task = (id, name, waiting, more) => Object.assign({ id, name, text: name, state: 'open', section: 'New', objective: '1', waiting }, more);
const demo = Object.assign({}, data.works[0], { in_progress: [], records: [{ file: 'RECORD/2030-01-01.old.WIP.md', date: '2030-01-01', state: 'WIP', title: 'Old', task: null }],
  roadmap: { tasks: [
    task('1.1', 'Free `acme` task', null),
    task('1.2', 'Waiting `acme` task', { who: 'bob', date: '2030-02-03', since: '2030-01-20' }, { needs: { text: 'a very long answer', size: 'minutes' } }),
    task('1.3', 'Delegated `acme` task', { who: 'executor', date: null, since: '2030-02-01' })] } });
const d = Object.assign({}, data, { delegation: true, works: [demo], check: [], commits: [] });
const rows = n => cls(n, 'prow'), frows = p => cls(p.main, 'trow');   // the tasks of the window and of the work page
const menu = n => cls(n, 'menu')[0], labels = n => tag(menu(n), 'button').map(b => b.textContent).join();
const toggle = n => cls(n, 'more')[0].children[0];
const p = page(d, '#hoy'), pw = openCard(p, 'Demo');
const names = cls(pw, 'tname');
check('page: names render code, without backticks', names.length === 3 && names.every(n => tag(n, 'code')[0].textContent === 'acme' && !n.textContent.includes('`')), names.map(n => n.textContent));
const inList = id => { const c = openList(p, id); return cls(c, 'li-sub').concat(cls(c, 'wname')).filter(n => /task/.test(n.textContent)); };
const side = inList('esperando').concat(inList('fechas'));
check('page: names render code in the side lists and alerts too', side.length >= 2 && side.every(n => tag(n, 'code').length === 1 && !n.textContent.includes('`')), side.map(n => n.textContent));
const marked = page(d, '#hoy', { 'board.q': 'acme' });
check('page: search still highlights inside a name', cls(openCard(marked, 'Demo'), 'tname').some(n => tag(tag(n, 'code')[0], 'mark').length === 1));
check('page: task menu, delegate only when nobody is waited on', labels(rows(pw)[0]) === 'Mark as done,Delegate' && labels(rows(pw)[1]) === 'Mark as done', [labels(rows(pw)[0]), labels(rows(pw)[1])]);
check('page: no delegate without the module', labels(rows(openCard(page(Object.assign({}, d, { delegation: false }), '#hoy'), 'Demo'))[0]) === 'Mark as done');
const foot = cls(pw, 'pc-foot')[0];
check('page: project window has resume visible, pause and close in the menu', foot.textContent.includes('Copy phrase to resume') && labels(foot) === 'Pause,Close', [foot.textContent]);
const ficha = page(d, '#w/' + encodeURIComponent(demo.path));
check('page: work page has both menus', labels(cls(ficha.main, 'btns')[0]) === 'Pause,Close' && labels(frows(ficha)[0]) === 'Mark as done,Delegate');
check('page: closed menu, labelled button', toggle(foot).getAttribute('aria-expanded') === 'false' && toggle(foot).getAttribute('aria-label') === 'More orders' && menu(foot).classList.contains('hidden'));
const open = () => { toggle(foot).onclick(); return toggle(foot).getAttribute('aria-expanded') === 'true' && !menu(foot).classList.contains('hidden'); };
const closed = () => toggle(foot).getAttribute('aria-expanded') === 'false' && menu(foot).classList.contains('hidden');
check('page: menu opens and the button closes it', open() && (toggle(foot).onclick(), closed()));
check('page: Esc closes it', open() && (p.on.keydown({ key: 'Escape', preventDefault() {} }), closed()));
check('page: a click outside closes it, a click inside does not', open() && (p.on.click({ target: menu(foot) }), !closed()) && (p.on.click({ target: p.main }), closed()));
toggle(rows(pw)[0]).onclick(); tag(menu(rows(pw)[0]), 'button')[1].onclick();
check('page: copying a menu order closes the menu, plain name', p.copied.pop() === 'you are the architect of demo (work/acme/2030-01-02.demo): delegate task 1.1 Free acme task; show me the brief before saving it' && menu(rows(pw)[0]).classList.contains('hidden'), p.copied);
openList(p, 'esperando');
const ages = cls(p.main, 'wage');
check('page: waiting age with its date, warning from 7 days', ages.map(a => a.textContent + '/' + a.getAttribute('title') + '/' + a.classList.contains('warnt')).join() === 'for 12 days/2030-01-20/true', ages.map(a => a.textContent));
check('page: waiting list is one compact list, the oldest first', cls(p.main, 'wwho').map(n => n.textContent).join() === 'bob:', cls(p.main, 'wwho').map(n => n.textContent));
openList(p, 'fechas');
const li = cls(p.main, 'sz-li')[0];
check('page: only the needs text is cut, the size stays whole', !li.className.includes('clamp1') && cls(li, 'ntext').length === 1 && cls(cls(li, 'ntext')[0], 'sz').length === 0 && cls(li, 'sz').length === 1);
const avisos = openList(p, 'avisos');
const health = cls(p.main, 'health')[0];
check('page: health block folded, outside the alerts number', !!health && health.getAttribute('open') === null && tag(health, 'summary')[0].textContent === 'Method health (1)' && health.textContent.includes('2030-01-01.old.WIP.md'), health && health.textContent);
check('page: the method health comes with the alerts list, after it', cls(avisos, 'health').length === 1 && cls(avisos, 'count')[0].textContent === htext(p, 4).split(' ').pop(), avisos.textContent);
const prl = (repo, n) => ({ url: 'https://github.com/' + repo + '/pull/' + n, repo, number: n });
const prd = Object.assign({}, d, { works: [Object.assign({}, demo, { records: [], roadmap: { tasks: [
  task('1.1', 'Fix `acme` thing', { who: 'bob', date: null, since: '2030-01-10' }, { prs: [prl('acme/web', 12)] }),
  task('1.2', 'Review it', { who: 'alice', date: null, since: '2030-01-31' }, { prs: [prl('acme/api', 7)] }),
  task('1.3', 'No PR here', null, { prs: [] })] } })] });
const isPr = a => /\/pull\/\d+$/.test(a.getAttribute('href') || '');
const pp = page(prd, '#hoy'), prCard = openList(pp, 'prs');
check('page: the pull request card lists them, linked, longest wait first', !!prCard && cls(prCard, 'count')[0].textContent === '2' && tag(prCard, 'a').filter(isPr).map(a => a.textContent + '>' + a.getAttribute('href')).join() === 'web #12>https://github.com/acme/web/pull/12,api #7>https://github.com/acme/api/pull/7', prCard && tag(prCard, 'a').map(a => a.textContent));
check('page: the pull request links are safe and say who and how long', tag(prCard, 'a').filter(isPr).every(a => a.getAttribute('rel') === 'noopener noreferrer' && a.getAttribute('target') === '_blank') && prCard.textContent.includes('⇢ bob') && prCard.textContent.includes('You') && prCard.textContent.includes('for 22 days') && prCard.textContent.includes('Fix acme thing · 1.1'), prCard && prCard.textContent);
openList(pp, 'avisos');
const prHealth = cls(pp.main, 'health')[0];
check('page: a pull request waiting 7 days or more shows in the health block, linked', !!prHealth && prHealth.textContent.includes('1 pull request waiting 7 days or more') && tag(prHealth, 'a').filter(isPr).map(a => a.getAttribute('href')).join() === 'https://github.com/acme/web/pull/12', prHealth && prHealth.textContent);
const nopr = page(d, '#hoy');
check('page: no pull requests is a zero and an empty list', htext(nopr, 2) === 'Open pull requests 0' && tag(openList(nopr, 'prs'), 'li').length === 0, hbtn(nopr).map(b => b.textContent));
const PULL = 'cd ~/works && git pull --ff-only', refresh = pg => cls(pg.top, 'right')[0].children.slice(-1)[0];
const up = page(Object.assign({}, d, { repo: Object.assign({}, d.repo, { pull: PULL }) }), '#hoy'), local = page(d, '#hoy');
refresh(up).onclick(); refresh(local).onclick();
check('page: the refresh button copies the pull command and does not reload', up.copied.join() === PULL && up.loc.reloads === 0 && refresh(up).getAttribute('aria-label').endsWith(': ' + PULL), up.copied);
check('page: without a pull command the refresh button reloads', local.copied.length === 0 && local.loc.reloads === 1 && refresh(local).getAttribute('aria-label') === 'Reload');
// Harness screen: what the guards blocked (data.blocks), commands hidden until a row is opened
const mk = (n, reason, o) => Object.assign({ id: String(n), guard: 'ro-guard', reason, tool: null, real: 0, dev: 0, last: '2030-01-31', peak: 0, peak_day: null, friction: false, false_positive: 0 }, o);
const blocks = { window_days: 30, from: '2030-01-03', to: '2030-02-01', total: 15, real: 11, dev: 4,
  by_guard: [{ guard: 'ro-guard', real: 8, dev: 2 }, { guard: 'credential-guard', real: 2, dev: 1 }],
  by_day: [{ date: '2030-01-30', real: 2, dev: 1, guards: {} }, { date: '2030-01-31', real: 7, dev: 2, guards: {} }],
  reasons: [mk(1, "'ssh' outside bin/ro.", { tool: 'ssh', real: 7, dev: 2, peak: 7, peak_day: '2030-01-31', friction: true }),
    mk(2, "credential ~/.ssh/id_rsa: given to 'awk'", { guard: 'credential-guard', tool: 'awk', real: 2, false_positive: 1 }),
    mk(3, 'kubectl-delete-drain-cordon', { guard: 'block-destructive-platform', tool: 'kubectl', real: 1, dev: 1 }),
    mk(4, "credential **/*.key: given to 'cat'", { guard: 'credential-guard', tool: 'cat', dev: 1 })],
  commands: { '1': [{ ts: '2030-01-31T11:02:00Z', cwd: '/home/alice/infra-agent-harness', scope: 'dev', command: 'ssh host-secret' }], '2': [{ ts: '2030-01-30T09:00:00Z', cwd: '/home/alice/work/acme', scope: 'real', command: 'awk x f' }], '3': [], '4': [] } };
const hd = Object.assign({}, d, { blocks });
const hp = page(hd, '#harness');
check('harness: four tabs, the new one current', tag(cls(hp.top, 'seg')[0], 'a').map(a => a.textContent).join() === 'Today,Portfolio,Week,Harness' && tag(cls(hp.top, 'seg')[0], 'a')[3].getAttribute('aria-current') === 'page');
check('harness: five tiles with the numbers', cls(hp.main, 'kpi').map(t => cls(t, 'num')[0].textContent).join() === '15,11,4,1,1', cls(hp.main, 'kpi').map(t => cls(t, 'num')[0].textContent));
check('harness: one bar per day of the window, a title and aria-label on each', cls(hp.main, 'hbar').length === 30 && cls(hp.main, 'hbar').every(b => b.getAttribute('aria-label') === b.getAttribute('title')) && cls(hp.main, 'hbar').filter(b => b.className.includes('zero')).length === 28);
check('harness: the reasons of real work in the table, development-only ones folded', cls(hp.main, 'hz-row').length === 4 && tag(cls(hp.main, 'health')[0], 'summary')[0].textContent === 'Only in harness development (1)' && cls(cls(hp.main, 'health')[0], 'hz-row').length === 1, cls(hp.main, 'hz-row').length);
const hzr = cls(hp.main, 'hz-row')[0], hzd = cls(hp.main, 'detail')[0];
check('harness: friction and false-positive signals', cls(hzr, 'chip')[0].textContent.startsWith('Friction: 7 on ') && cls(cls(hp.main, 'hz-row')[1], 'chip')[0].textContent === 'Probable false positive (1)' && cls(cls(hp.main, 'hz-row')[2], 'chip').length === 0);
check('harness: the commands are hidden until the row is opened', hzd.classList.contains('hidden') && tag(hzr, 'button')[0].getAttribute('aria-expanded') === 'false');
tag(hzr, 'button')[0].onclick();
check('harness: the button shows them, and hides them again', !hzd.classList.contains('hidden') && tag(hzr, 'button')[0].getAttribute('aria-expanded') === 'true' && hzd.textContent.includes('ssh host-secret') && hzd.textContent.includes('Harness development') && (tag(hzr, 'button')[0].onclick(), hzd.classList.contains('hidden')));
check('harness: a reason without commands has no button', tag(cls(hp.main, 'hz-row')[2], 'button').length === 0);
check('harness: no commands outside the hidden rows', !cls(hp.main, 'hz-row').some(r => r.textContent.includes('host-secret')) && !cls(hp.main, 'hbars')[0].textContent.includes('host-secret'));
const hn = page(Object.assign({}, d, { blocks: null }), '#harness');
check('harness: no decision log is said in words, not as zeros', cls(hn.main, 'empty')[0].textContent.startsWith('There is no decision log') && cls(hn.main, 'kpi').length === 0);
const hz = page(Object.assign({}, d, { blocks: Object.assign({}, blocks, { total: 0, real: 0, dev: 0, by_guard: [], by_day: [], reasons: [], commands: {} }) }), '#harness');
check('harness: a log without blocks in the window', cls(hz.main, 'kpi').length === 5 && cls(hz.main, 'empty')[0].textContent === 'No blocks in these days.' && cls(hz.main, 'hbar').length === 0);
const he = page(Object.assign({}, hd, { language: 'es' }), '#harness');
check('harness: Spanish', tag(cls(he.top, 'seg')[0], 'a')[3].textContent === 'Harness' && cls(he.main, 'kpi').map(t => cls(t, 'lab')[0].textContent).join() === 'Bloqueos,Trabajo real,Desarrollo del harness,Fricción,Falsos positivos probables' && cls(he.main, 'hz-row')[1].textContent.includes('Falso positivo probable (1)'), cls(he.main, 'kpi').map(t => cls(t, 'lab')[0].textContent));
// Harness screen: one card per machine (data.posture), this machine first, old data flagged after 2 days
const tpm = (m, o) => Object.assign({ schema: 1, machine: m, platform: 'macos', generated_at: '2030-02-01T08:00:00+01:00', harness: { version: '0.4.0', commit: 'abc1234' }, ro_mode: true, self: false,
  doctor: { ok: 4, warn: 1, fail: 0, issues: [{ id: 'k8s-none', level: 'warn', message: 'RO_CONTEXTS is empty' }] },
  blocks: { window_days: 30, from: '2030-01-03', to: '2030-02-01', total: 5, real: 3, dev: 2, friction: 1, false_positive: 2, by_guard: [] } }, o || {});
const tpd = Object.assign({}, hd, { posture: [tpm('host-a', { self: true, ro_mode: false }), tpm('host-b', { generated_at: '2030-01-29T10:00:00+01:00', doctor: { ok: 3, warn: 0, fail: 2, issues: [{ id: 'sandbox', level: 'fail', message: 'sandbox off' }] }, blocks: null })] });
check('machines: no posture, no cards', cls(hp.main, 'team').length === 0 && !hp.main.textContent.includes('Machines'));
const tpg = page(tpd, '#harness'), tcs = cls(tpg.main, 'team');
check('machines: one card per machine, this machine first and marked', tcs.length === 2 && tag(tcs[0], 'h3')[0].textContent === 'host-a' && tcs[0].textContent.includes('This machine') && !tcs[1].textContent.includes('This machine'));
check('machines: read-only mode, harness version and doctor counts', tcs[0].textContent.includes('Read-only mode off') && tcs[1].textContent.includes('Read-only mode on') && tcs[0].textContent.includes('0.4.0 · abc1234 · macos') && tcs[1].textContent.includes('ok 3 · warnings 0 · failures 2'));
check('machines: warnings and failures listed with their message', tcs[0].textContent.includes('RO_CONTEXTS is empty') && tcs[1].textContent.includes('sandbox off') && tcs[1].textContent.includes('Failures: 2'));
check('machines: block counts, or the lack of a log said in words', tcs[0].textContent.includes('5 in total · 3 real work · 2 development · 1 with friction · 2 probable false positives') && tcs[1].textContent.includes('No decision log on that machine'));
check('machines: only the old summary carries the age warning', !tcs[0].textContent.includes('Old data') && tcs[1].textContent.includes('Old data: 3 days'));
check('machines: the blocks of this machine still follow', cls(tpg.main, 'kpi').length === 5 && cls(tpg.main, 'hbar').length === 30);
const tpn = page(Object.assign({}, tpd, { blocks: null }), '#harness');
check('machines: cards without a decision log on this machine', cls(tpn.main, 'team').length === 2 && cls(tpn.main, 'empty').some(e => e.textContent.startsWith('There is no decision log')) );
const tpe = page(Object.assign({}, tpd, { language: 'es' }), '#harness'), tce = cls(tpe.main, 'team');
check('machines: Spanish', tce[0].textContent.includes('Este equipo') && tce[0].textContent.includes('Modo de solo lectura apagado') && tce[1].textContent.includes('Dato antiguo: 3 días') && tce[1].textContent.includes('ok 3 · avisos 0 · fallos 2'));
{
// ---- the new Hoy and ficha on the minimal DOM
const mkw = (slug, tasks, extra) => Object.assign({ path: 'work/acme/2030-01-09.' + slug, context: 'acme', id: '2030-01-09.' + slug, slug, date: '2030-01-09', title: slug, type: 'prj', status: 'active', tickets: [], goal: 'A goal.', status_text: '',
  in_progress: [], next_steps: [], objectives: [{ id: '1', name: 'One' }], roadmap: { tasks }, records: [], lessons: 0, last_change: '2030-01-30', days_idle: 2 }, extra || {});
const t1 = (id, who, more) => Object.assign({ id, name: 'Task ' + id, text: 'Task ' + id, state: 'open', section: 'Carried', objective: '1', waiting: who ? { who, date: null } : null }, more);
const EVIL = '<img src=x onerror=alert(1)>\n<script>alert(2)</script>\n[click](javascript:alert(3))\n- item <b>bold</b>';
const bad = { file: 'RECORD/2030-01-20.brief.done.md', date: '2030-01-20', slug: 'brief', state: 'done', title: 'Brief <i>one</i>', task: '1.1', text: EVIL, bytes: 9000, truncated: true };
const wmine = mkw('mine', [
  t1('1.1', 'alice', { explain: { why: 'So that it works.', steps: ['Do `one`.', 'Do two.'], done: 'It works.' }, brief: bad, result: Object.assign({}, bad, { slug: 'result', title: 'Result', text: 'plain result' }) }),
  t1('1.2', 'alice', { after: ['1.1'] }), t1('1.3', 'bob', { section: 'Blocked' }), t1('1.4', null)],
  { objectives: [{ id: '1', name: 'One' }, { id: '2', name: 'Two' }], summary: { what: 'It does X.', where: 'Halfway.', where_date: '2030-01-20', next: { id: '1.1', text: 'Task 1.1' } },
    progress: { done: 5, open: 4, total: 9, source: 'all', objectives: [{ id: '1', done: 3, open: 4, total: 7, done_tasks: [{ id: '1.9', name: 'Old done' }] }, { id: '2', done: 2, open: 0, total: 2, done_tasks: [{ id: '2.1', name: 'Finished one' }, { id: '2.2', name: 'Finished two' }] }] },
    diagram: { file: 'README.md', src: 'data:image/png;base64,AAAA' },
    records: [{ file: 'RECORD/2030-01-01.old.done.md', date: '2030-01-01', slug: 'old', state: 'done', title: 'Old', task: null }, { file: 'RECORD/2030-01-29.new.done.md', date: '2030-01-29', slug: 'new', state: 'done', title: 'New one', task: null }, { file: 'RECORD/2030-01-29.brief-z.done.md', date: '2030-01-29', slug: 'brief-z', state: 'done', title: 'A brief', task: null }] });
const wwait = mkw('wait', [t1('1.1', 'bob')]), wrun = mkw('run', [t1('1.1', null, { explain: { why: '', steps: [], done: '' } })], { diagram: { file: 'README.md', src: 'javascript:alert(1)' }, summary: { what: 'Runs.', where: '', next: null } });
const nd = Object.assign({}, data, { delegation: false, check: [], commits: [], works: [wrun, wwait, wmine] });
const hp = page(nd, '#hoy', {}, { 'board.seen': { [wmine.path]: ['RECORD/2030-01-01.old.done.md'] } });
check('hoy: four columns in order, each with its count', cls(hp.main, 'kcol').map(c => tag(c, 'h2')[0].children[0].textContent + '=' + tag(c, 'h2')[0].children[1].textContent).join() === 'Backlog=0,Sprint=1,Development=2,Done=0', cls(hp.main, 'kcol').map(c => tag(c, 'h2')[0].textContent));
check('hoy: no task on the board and no window until a card is pressed', cls(hp.main, 'kcard').length === 3 && cls(hp.main, 'prow').length === 0 && !hp.dlg.open);
const cmb = cardBtn(hp, 'mine');
check('hoy: a card with the name, whose turn it is, the action, the context, the last activity and the done tasks', cmb.getAttribute('role') === 'button' && cmb.getAttribute('tabindex') === '0' && cmb.textContent === 'mineYour turnTask 1.1acme2 days ago5/9' && cmb.getAttribute('draggable') === 'true', cmb.textContent);
check('hoy: a card opens with the keyboard too', (() => { const q = page(nd, '#hoy'), c = cardBtn(q, 'mine'); c.onkeydown({ target: c, currentTarget: c, key: 'Enter', preventDefault() {} }); return q.dlg.open === true; })());
const cm = openCard(hp, 'mine');
const metaOf = c => cls(c, 'pc-meta')[0] || new Node('none');
check('hoy: the window is open and says its column', hp.dlg.open === true && cls(cls(cm, 'pcols')[0], 'tog').map(b => b.textContent + (b.getAttribute('aria-pressed') === 'true' ? '*' : '')).join() === 'Backlog,Sprint,Development*,Done');
check('hoy: the window starts with yours, waits, news, how much is done and the next step', metaOf(cm).textContent.includes('acme · 2 days ago') && metaOf(cm).textContent.includes('Yours: 1') && metaOf(cm).textContent.includes('1 new record') && metaOf(cm).textContent.includes('1 waits for others') && cls(metaOf(cm), 'ahora')[0].textContent === '5 of 9 tasks' && cls(metaOf(cm), 'nbtn')[0].textContent === 'Task 1.1', metaOf(cm).textContent);
check('hoy: news since the last visit, never a brief', cls(cm, 'news')[0] && cls(cm, 'news')[0].textContent === '1 new record');
const first = {}, fp = page(nd, '#hoy', {}, first);
check('hoy: first visit has no news and stores what exists', cls(openCard(fp, 'mine'), 'news').length === 0 && Array.isArray(first['board.seen'][wmine.path]) && first['board.seen'][wmine.path].length === 3, first);
const np = page(nd, '#hoy', {}, { fail: true });
check('hoy: storage that does not let write shows no news and nothing fails', cls(np.main, 'kcard').length === 3 && cls(openCard(np, 'mine'), 'news').length === 0);
const rowOf = id => cls(cm, 'prow').find(r => r.getAttribute('data-task') === id);
const tgl = r => cls(r, 'tgl')[0], boxOf = r => cls(r, 'tdetail')[0];
check('task: folded at first, with a button that says what it does', boxOf(rowOf('1.1')).classList.contains('hidden') && tgl(rowOf('1.1')).getAttribute('aria-expanded') === 'false');
check('task: its state in words: after another, waiting, nothing', rowOf('1.2').textContent.includes('After: Task 1.1') && rowOf('1.3').textContent.includes('Waiting for bob') && !rowOf('1.4').textContent.includes('After'));
cls(cm, 'nbtn')[0].onclick();
const b11 = boxOf(rowOf('1.1')), txt = b11.textContent;
check('next: pressing it unfolds that task', !b11.classList.contains('hidden') && tgl(rowOf('1.1')).getAttribute('aria-expanded') === 'true');
check('task detail: why, steps, done when, brief and latest result', txt.includes('Why') && txt.includes('So that it works.') && tag(b11, 'ol').length === 1 && tag(b11, 'li').length >= 2 && txt.includes('Done when') && txt.includes('It works.') && txt.includes('Brief') && txt.includes('Latest result') && txt.includes('plain result'), txt);
check('documents: html in a brief is only text, no element and no link is built from it', all(b11, n => ['img', 'script', 'a', 'b', 'i'].includes(n.tagName)).length === 0 && txt.includes('<img src=x onerror=alert(1)>') && txt.includes('<script>alert(2)</script>') && txt.includes('click') && txt.includes('<b>bold</b>') && txt.includes('Brief <i>one</i>'), [txt.includes('<img src=x onerror=alert(1)>'), txt.includes('<script>alert(2)</script>'), txt.includes('click'), txt.includes('<b>bold</b>'), txt.includes('Brief <i>one</i>'), all(b11, n => n.tagName).filter(t => !['div', 'p', 'h5', 'details', 'summary', 'strong', 'span', 'ol', 'li', 'ul', 'code', '#text'].includes(t))]);
check('documents: a long one says it was cut, with the numbers', txt.includes('Long document: showing the first') && txt.includes('of 9000 characters'), txt.slice(-120));
const none = tag(boxOf(rowOf('1.4')) || { children: [] }, 'p');
check('task without explanation keeps its text and says so (never inside the card until it opens)', (() => { tgl(rowOf('1.4')).onclick(); const t = boxOf(rowOf('1.4')).textContent; return t.includes('Not explained yet'); })());
const crun = openCard(page(nd, '#hoy'), 'run');
check('diagram: a base64 image is a button with an img; other sources are never built', cls(cm, 'diagbtn').length === 1 && tag(cls(cm, 'diagbtn')[0], 'img')[0].getAttribute('src') === 'data:image/png;base64,AAAA' && crun.textContent.includes('Runs.') && cls(crun, 'diagbtn').length === 0);
check('heading: the date and five entries in one line, no summary, tiles, title nor side column', cls(hp.main, 'hdate').length === 1 && hbtn(hp).length === 5 && ['lede', 'kline', 'kb', 'cols', 'side-card'].every(c => cls(hp.main, c).length === 0) && !hp.main.textContent.includes('Open projects'), hbtn(hp).map(b => b.textContent));
check('heading: the five of them open a list', hbtn(hp).every(b => b.getAttribute('aria-expanded') === 'false' && b.getAttribute('aria-pressed') === null));
const fl = page(nd, '#w/' + encodeURIComponent(wmine.path), {}, {});
check('ficha: back to Today and to the portfolio, summary, diagram and records folded at the end', cls(fl.main, 'backlink').map(a => a.getAttribute('href')).join() === '#hoy,#cartera' && fl.main.textContent.includes('It does X.') && cls(fl.main, 'diagbtn').length === 1 && cls(fl.main, 'recfold').length === 1 && cls(fl.main, 'recfold')[0].tagName === 'details' && fl.main.textContent.includes('5 of 9') , fl.main.textContent.slice(0, 200));
check('ficha: tasks unfold there too', cls(fl.main, 'trow').length === 4 && cls(fl.main, 'tgl').length === 4);
const es2 = page(Object.assign({}, nd, { language: 'es' }), '#hoy', {}, {});
check('hoy: Spanish column names and labels', cls(es2.main, 'kcol').map(c => c.getAttribute('aria-label')).join() === 'Backlog,Sprint,Development,Done' && es2.main.textContent.includes('Espera a bob') && openCard(es2, 'mine').textContent.includes('Te toca 1') && cls(es2.win, 'pcols')[0].getAttribute('aria-label') === 'Columna' && es2.win.textContent.includes('Tareas, en orden') && es2.win.textContent.includes('Después de: Task 1.1'));
check('hoy: where we are, first in the window, with its date apart', cls(cm, 'pwhere')[0].textContent.includes('Halfway.') && cls(cm, 'wdate').length === 1 && cls(cm, 'wdate')[0].textContent.length > 3 && cls(cm, 'pc-over')[0].textContent.includes('It does X.'));
check('hoy: without stages the objectives make the path, and what is done is folded at the end, by objective', cls(cm, 'stp').map(b => cls(b, 'sname')[0].textContent + ':' + cls(b, 'sc')[0].textContent).join() === 'One:4 tasks,Two:Finished' && cls(cm, 'donefold').length === 1 && cls(cm, 'donefold')[0].textContent.includes('Done (3)') && cls(cm, 'donefold')[0].textContent.includes('Old done') && cls(cm, 'donefold')[0].textContent.includes('Finished two'), cls(cm, 'stp').map(b => b.textContent));
check('ficha: the finished objective is listed with what is done', cls(fl.main, 'objgroup').length === 2 && cls(fl.main, 'objgroup')[1].textContent.includes('2 done, 0 open') && cls(fl.main, 'objgroup')[1].textContent.includes('Finished') && cls(fl.main, 'objgroup')[1].textContent.includes('Finished two') && cls(cls(fl.main, 'objgroup')[1], 'trow').length === 0);
const cur = Object.assign({}, wmine, { progress: Object.assign({}, wmine.progress, { source: 'current' }) });
check('hoy: a plan that only has the current revision says so next to the number', cls(openCard(page(Object.assign({}, nd, { works: [cur] }), '#hoy', {}, {}), 'mine'), 'ahora')[0].textContent.endsWith('5 of 9 tasks of the current plan'));
const wl = openList(hp, 'esperando');
check('hoy: the waiting list rows are one list item each, with the age on the right and no second line', cls(wl, 'wli').length === 2 && cls(wl, 'wt').length === 2 && cls(wl, 'wt').every(d => cls(d, 'wwho').length === 1));
const pz = mkw('pausedone', [t1('1.1', null, { state: 'doing' })], { status: 'paused' }), lv = mkw('liveone', [t1('1.1', null, { state: 'doing' })]);
check('lists: tasks in progress, without the ones of a paused project', (() => { const c = openList(page(Object.assign({}, nd, { works: [lv, pz] }), '#hoy', {}, {}), 'curso'); return cls(c, 'tr').length === 1 && c.textContent.includes('liveone') && !c.textContent.includes('pausedone'); })());
const wcl = mkw('cls', [t1('1.1', 'executor'), t1('1.2', 'alice'), t1('1.3', 'bob'), t1('1.4', 'executor')], { records: [
  { file: 'RECORD/2030-01-25.result.done.md', date: '2030-01-25', slug: 'result', state: 'done', title: 'R', task: '1.1' }, { file: 'RECORD/2030-01-20.brief.done.md', date: '2030-01-20', slug: 'brief', state: 'done', title: 'B', task: '1.4' }] });
const clp = page(Object.assign({}, nd, { works: [wcl] }), '#hoy', {}, {});
const clpa = openList(clp, 'avisos').textContent;
check('page: alerts say what each one is', clpa.includes('Order with no answer for 12 days: 1.4') && clpa.includes('No answer') && clpa.includes('Result to review: 1.1'), clpa);
const clq = page(Object.assign({}, nd, { works: [mkw('cls2', [t1('1.1', 'executor')], { records: [{ file: 'RECORD/2030-01-30.brief.done.md', date: '2030-01-30', slug: 'brief', state: 'done', title: 'B', task: '1.1' }] })] }), '#hoy', {}, {});
check('page: an order given two days ago is not an alert', !openList(clq, 'avisos').textContent.includes('No answer') && openCard(clq, 'cls2').textContent.includes('Task 1.1') && !cls(clq.win, 'pc-facts')[0].textContent.includes('Yours'));
const clw = openCard(clp, 'cls');
const rrow = cls(clw, 'prow').filter(r => r.getAttribute('data-task') === '1.1')[0];
check('page: a task with a result to review carries the chip, the one with the agent does not', rrow.textContent.includes('To review') && !cls(clw, 'prow').filter(r => r.getAttribute('data-task') === '1.4')[0].textContent.includes('To review'));
check('page: Spanish texts of the new alerts', (() => { const e = openList(page(Object.assign({}, nd, { language: 'es', works: [wcl] }), '#hoy', {}, {}), 'avisos').textContent; return e.includes('Encargo sin respuesta desde hace 12 días: 1.4') && e.includes('Sin respuesta'); })());

// ---- the line of lists
const lnd = Object.assign({}, nd, { works: [
  mkw('dates', [t1('1.1', 'alice', { waiting: { who: 'alice', date: '2030-02-03' } }), t1('1.2', 'bob', { prs: [{ url: 'https://github.com/acme/web/pull/12', repo: 'web', number: 12 }] }), t1('1.3', 'bob'), t1('1.4', null, { state: 'doing' })]),
  mkw('idle', [t1('1.1', null)], { days_idle: 40 })] });
const sess = {}, lp = page(lnd, '#hoy', sess, {});
const nums = pg => hbtn(pg).map(b => b.textContent);
check('lists: five entries with their number', nums(lp).join() === 'Tasks in progress 1,Waiting for others 2,Open pull requests 1,Upcoming dates 1,Alerts 1', nums(lp));
check('lists: every number is the one of its list', Object.keys(LISTS).every(id => { const c = openList(lp, id), n = cls(c, 'count')[0]; return c.getAttribute('id') === 'sec-' + id && !!n && htext(lp, LISTS[id]).endsWith(' ' + n.textContent) && tag(c, 'li').length + cls(c, 'tr').length + cls(c, 'pl').length >= +n.textContent; }) && cls(openList(lp, 'esperando'), 'wli').length === 2);
const expanded = pg => hbtn(pg).map(b => b.getAttribute('aria-expanded')).slice(1).join();
const shown = pg => cls(pg.main, 'side-card').map(c => c.getAttribute('id')).join();
const lq = page(lnd, '#hoy', {}, {}), press = i => { if (hbtn(lq)[i]) hbtn(lq)[i].onclick(); };
check('lists: all folded at first', hbtn(lq).length === 5 && shown(lq) === '' && expanded(lq) === 'false,false,false,false');
press(1); check('lists: a press opens the list under the line', shown(lq) === 'sec-esperando' && expanded(lq) === 'true,false,false,false' && !cls(lq.main, 'hpanel')[0].classList.contains('hidden'), shown(lq));
press(3); check('lists: only one open at a time', shown(lq) === 'sec-fechas' && expanded(lq) === 'false,false,true,false', shown(lq));
press(3); check('lists: a second press closes it', shown(lq) === '' && expanded(lq) === 'false,false,false,false' && !!cls(lq.main, 'hpanel')[0] && cls(lq.main, 'hpanel')[0].classList.contains('hidden'));
openList(lp, 'prs');
const re = page(lnd, '#hoy', sess, {});
check('lists: the open one is still open after the reload', shown(re) === 'sec-prs' && expanded(re) === 'false,true,false,false', shown(re));
if (hbtn(re)[2]) hbtn(re)[2].onclick();
check('lists: and a closed one stays closed', shown(page(lnd, '#hoy', sess, {})) === '' && hbtn(re).length === 5);
press(0); check('lists: tasks in progress opens the list by project and leaves the cards alone', shown(lq) === 'sec-curso' && cls(lq.main, 'lg').length === 1 && cls(lq.main, 'tr')[0].textContent.includes('Task 1.4') && cls(lq.main, 'kcard').length === 2);
if (cls(lq.main, 'tr')[0]) cls(cls(lq.main, 'tr')[0], 'nbtn')[0].onclick();
check('lists: the name of a task opens its project with the task unfolded', lq.dlg.open === true && !cls(cls(lq.win, 'prow').find(r => r.getAttribute('data-task') === '1.4'), 'tx')[0].classList.contains('hidden'));
const les = page(Object.assign({}, lnd, { language: 'es' }), '#hoy', {}, {});
check('lists: Spanish names', nums(les).join() === 'Tareas en curso 1,Esperando a otros 2,PR abiertas 1,Próximas fechas 1,Avisos 1', nums(les));

// ---- news can be read in the opening that marks them as seen
const nses = {}, nloc = { 'board.seen': { [wmine.path]: ['RECORD/2030-01-01.old.done.md'] } };
const newsIn = w => cls(cls(w, 'pc-meta')[0] || new Node('none'), 'news').map(n => n.textContent).join();
const shutWin = pg => cls(pg.win, 'pclose')[0].onclick();
const n1 = page(nd, '#hoy', nses, nloc);
openCard(n1, 'mine');
check('news: opening the window marks them as seen and they are still there to read', newsIn(n1.win) === '1 new record' && nloc['board.seen'][wmine.path].length === 3 && nses['board.win'] === wmine.path, newsIn(n1.win));
const n2 = page(nd, '#hoy', nses, nloc);
check('window: the reload opens it again', n2.dlg.open === true && cls(n2.win, 'prow').length === 4 && newsIn(n2.win) === '1 new record', newsIn(n2.win));
shutWin(n2);
check('news: closing the window drops them, and it does not come back on the next reload', n2.dlg.open === false && nses['board.win'] === null && !page(nd, '#hoy', nses, nloc).dlg.open && newsIn(openCard(n2, 'mine')) === '' && !!cls(n2.win, 'pc-meta')[0]);

// ---- theme: light unless the reader presses the button, whatever the browser prefers
const looks = {}, th = page(nd, '#hoy', {}, looks), themeBtn = pg => cls(pg.top, 'theme')[0] || new Node('none');
check('theme: light by default, and the page does not ask the browser', th.root.getAttribute('data-theme') === 'light' && themeBtn(th).getAttribute('aria-pressed') === 'false' && !/prefers-color-scheme/.test(fs.readFileSync(dir + '/board.html', 'utf8')));
if (themeBtn(th).onclick) themeBtn(th).onclick();
check('theme: the button turns the dark one on, and it stays after the reload', th.root.getAttribute('data-theme') === 'dark' && page(nd, '#hoy', {}, looks).root.getAttribute('data-theme') === 'dark' && looks['board.theme'] === 'dark');
if (themeBtn(th).onclick) themeBtn(th).onclick();
check('theme: pressing it again goes back to light', th.root.getAttribute('data-theme') === 'light' && page(nd, '#hoy', {}, looks).root.getAttribute('data-theme') === 'light');
check('theme: without storage it is light and the button works', (() => { const x = page(nd, '#hoy', {}, { fail: true }); if (themeBtn(x).onclick) themeBtn(x).onclick(); return x.root.getAttribute('data-theme') === 'dark'; })());

// ---- columns: moving, keeping the place, closed works
const DAY = '2030-02-01';
const mv = Object.assign({}, nd, { today: DAY, works: [mkw('fresh', [t1('1.1', null)], { last_change: DAY }), mkw('older', [t1('1.1', null)], { last_change: '2030-01-20' }), mkw('held', [t1('1.1', null)], { status: 'paused' }), mkw('over', [t1('1.1', null)], { status: 'closed' })] });
const kept = {}, m1 = page(mv, '#hoy', {}, kept);
check('columns: today goes to Development, older to Sprint, paused to Backlog, closed to Done', ['fresh', 'older', 'held', 'over'].map(n => colOf(m1, n)).join() === 'development,sprint,backlog,done', ['fresh', 'older', 'held', 'over'].map(n => colOf(m1, n)));
check('columns: nothing is stored until somebody moves a card', !('board.moves' in kept) && !('board.order' in kept), kept);
check('columns: a paused project says so on its card', cardBtn(m1, 'held').textContent.includes('Paused') && !cardBtn(m1, 'older').textContent.includes('Paused'));
const later = page(Object.assign({}, mv, { today: '2030-03-01' }), '#hoy', {}, kept);
check('columns: without changes a project goes back to Sprint by itself', colOf(later, 'fresh') === 'sprint');
const askOf = pg => cls(pg.body, 'ask').concat(cls(pg.dlg, 'ask'))[0] || null;
openCard(m1, 'older');
cls(m1.win, 'tog').find(b => b.textContent === 'Development').onclick();
check('columns: a button of the window moves the project, keeps the window and marks the column', m1.dlg.open === true && colOf(m1, 'older') === 'development' && kept['board.moves'][mv.works[1].path].from === 'sprint' && cls(cls(m1.win, 'pcols')[0], 'tog').filter(b => b.getAttribute('aria-pressed') === 'true').map(b => b.textContent).join() === 'Development');
cls(m1.win, 'tog').find(b => b.textContent === 'Done').onclick();
check('columns: Done and Backlog are not moves: the page gives the phrase to ask for it', colOf(m1, 'older') === 'development' && !!askOf(m1) && askOf(m1).textContent.includes('close the work older'), askOf(m1) && askOf(m1).textContent);
shutWin(m1);
check('columns: closing the window takes the phrase away', askOf(m1) === null);
const drag = (pg, name, to) => {
  const c = cardBtn(pg, name), col = cls(pg.main, 'kcol').find(x => colName(x) === to), e = { preventDefault() { e.taken = true; }, dataTransfer: { setData() {} }, currentTarget: c };
  if (c.ondragstart) c.ondragstart(e);
  e.currentTarget = col; col.ondragover(e); const taken = !!e.taken; col.ondrop(e); return taken;
};
const hand = pg => cls(cardBtn(pg, 'older'), 'hand')[0];
hand(m1).onclick({ stopPropagation() {} });
check('columns: what was moved by hand says so and can be undone', colOf(m1, 'older') === 'sprint' && !hand(m1) && Object.keys(kept['board.moves']).length === 0, kept['board.moves']);
check('columns: dragging a card to another column moves and stores it', drag(m1, 'older', 'development') && colOf(m1, 'older') === 'development' && !!hand(m1) && kept['board.moves'][mv.works[1].path].col === 'development');
check('columns: the move is there after the page is built again', colOf(page(mv, '#hoy', {}, kept), 'older') === 'development');
check('columns: and it is forgotten when the project changes state', colOf(page(Object.assign({}, mv, { works: mv.works.map(w => w.slug === 'older' ? Object.assign({}, w, { status: 'paused' }) : w) }), '#hoy', {}, kept), 'older') === 'backlog');
drag(m1, 'older', 'backlog');
check('columns: dropping it on Backlog moves nothing and gives the phrase', colOf(m1, 'older') === 'development' && askOf(m1).textContent.includes('pause the work older'), askOf(m1) && askOf(m1).textContent);
m1.ticks.forEach(f => f());
check('reload: not while a phrase is on the screen', m1.loc.reloads === 0);
drag(m1, 'held', 'sprint');
check('columns: taking a paused one out of Backlog gives the phrase to resume it', colOf(m1, 'held') === 'backlog' && cls(m1.body, 'ask').length === 1 && askOf(m1).textContent.includes("let's continue with held"), askOf(m1) && askOf(m1).textContent);
check('columns: dropping a card in its own column keeps the order', (() => { const loc = {}, q = page(Object.assign({}, mv, { works: ['a1', 'a2', 'a3'].map(n => mkw(n, [t1('1.1', null)], { last_change: '2030-01-20' })) }), '#hoy', {}, loc); drag(q, 'a1', 'sprint'); return colCards(q, 'sprint').map(c => cls(c, 'ktitle')[0].textContent).join() === 'a2,a3,a1' && loc['board.order'].sprint.length === 3 && !cls(q.main, 'hand').length; })());
drag(m1, 'over', 'sprint');
check('columns: a closed work cannot be dragged', !cardBtn(m1, 'over').getAttribute('draggable') && !cardBtn(m1, 'over').ondragstart && colOf(m1, 'over') === 'done');
cardBtn(m1, 'over').onclick();
check('columns: a closed work opens its page, not the window', m1.loc.hash === '#w/' + encodeURIComponent(mv.works[3].path) && !m1.dlg.open);
const nostore = page(mv, '#hoy', {}, { fail: true });
check('columns: without storage the board works and a move lasts in the page', drag(nostore, 'older', 'development') && colOf(nostore, 'older') === 'development' && colOf(nostore, 'fresh') === 'development');
const held = page(mv, '#hoy');
const heldCard = cardBtn(held, 'older');
heldCard.ondragstart({ dataTransfer: { setData() {} }, currentTarget: heldCard });
held.ticks.forEach(f => f());
const during = held.loc.reloads;
heldCard.ondragend({ currentTarget: heldCard });
held.ticks.forEach(f => f());
check('reload: not while a card is being dragged', during === 0 && held.loc.reloads === 1, [during, held.loc.reloads]);

// ---- the window
const wses = {}, w1 = page(nd, '#hoy', wses, {});
openCard(w1, 'mine');
check('window: every open task, one row each, with its state in words', cls(w1.win, 'prow').map(r => r.getAttribute('data-task')).join() === '1.1,1.2,1.3,1.4' && cls(w1.win, 'prow').map(r => cls(cls(r, 'tsig')[0], 'chip').map(c => c.textContent).join('+')).join() === 'Your turn,After: Task 1.1,Waiting for bob,');
check('window: it takes the toast with it, and gives it back', w1.dlg.children.includes(w1.toast) && (shutWin(w1), w1.body.children.includes(w1.toast)));
openCard(w1, 'mine');
cls(cls(w1.win, 'prow')[1], 'tl')[0].onclick({ target: new Node('span') });
check('window: pressing the line of a task unfolds it, and the reload keeps it', !cls(cls(w1.win, 'prow')[1], 'tx')[0].classList.contains('hidden') && !cls(cls(page(nd, '#hoy', wses, {}).win, 'prow')[1], 'tx')[0].classList.contains('hidden'));
const narrow = page(nd, '#hoy', { 'board.q': 'Task 1.3' }, {});
openCard(narrow, 'mine');
const before = cls(narrow.win, 'prow').length, all4 = cls(narrow.win, 'linkbtn').find(b => b.textContent.startsWith('show all'));
if (all4) all4.onclick();
check('window: a search narrows it to the matching tasks, with a button for all of them', before === 1 && cls(narrow.win, 'prow').length === 4 && narrow.dlg.open === true, [before, cls(narrow.win, 'prow').length]);
const two = mkw('two', [t1('1.1', null, { prs: [prl('acme/web', 5)] }), t1('1.2', null, { prs: [prl('acme/web', 5), prl('acme/api', 6)] })]);
const wpr = openCard(page(Object.assign({}, nd, { works: [two] }), '#hoy', {}, {}), 'two');
const gfold = (n, k) => cls(n, 'gfold').find(x => x.getAttribute('data-fold') === k) || new Node('none');
const side2 = gfold(wpr, 'prs') || new Node('none');
check('window: each pull request once, with the tasks that name it, linked', tag(side2, 'a').map(a => a.textContent).join() === 'web #5,api #6' && cls(side2, 'pl')[0].textContent.includes('Task 1.1 · 1.1, Task 1.2 · 1.2') && tag(side2, 'a').every(a => a.getAttribute('rel') === 'noopener noreferrer' && a.getAttribute('target') === '_blank'), side2.textContent);
check('window: and under each task', cls(wpr, 'prow').map(r => tag(r, 'a').map(a => a.textContent).join('+')).join() === 'web #5,web #5+api #6' && cls(wpr, 'npr').map(n => n.textContent).join() === 'PR 1,PR 2');
const done5 = Object.assign(prl('acme/web', 5), { merged: true });
const wmg = openCard(page(Object.assign({}, nd, { works: [mkw('two', [t1('1.1', null, { prs: [done5, prl('acme/api', 6)] })])] }), '#hoy', {}, {}), 'two');
check('window: a merged pull request stays, folded and marked, out of the count', gfold(wmg, 'prs').children.length === 3 && tag(gfold(wmg, 'prs').children[2], 'summary')[0].textContent === 'Already merged: 1' && cls(gfold(wmg, 'prs'), 'pl').map(x => tag(x, 'a')[0].textContent + ':' + x.textContent.includes('merged')).join() === 'api #6:false,web #5:true', gfold(wmg, 'prs').textContent);
// ---- the path, areas and GitHub on the page
const pr9 = Object.assign(prl('acme/web', 9), { title: 'Add the thing', date: '2030-01-25', draft: false, review: 'approved', checks: 'fail', failing: ['lint'], head: 'b', account: 'alice', personal: false });
const plan = mkw('plan', [t1('1.1', 'alice', { short: 'Say yes' }), t1('1.2', 'bob', { prs: [prl('acme/web', 9)] }), t1('1.3', null), t1('1.4', null, { state: 'doing' })], { unsaved: 2, plan_behind: { days: 4, commits: 3 }, last_change: '2030-01-31',
  stages: [{ name: 'Start', goal: 'What comes first', ordered: true, ids: ['1.2', '1.1'], open: ['1.2', '1.1'] }, { name: 'Then', goal: '', ordered: true, ids: ['1.3'], open: ['1.3'] }, { name: 'Aside', goal: '', ordered: false, ids: ['1.4'], open: ['1.4'] }] });
const home = mkw('home', [t1('1.1', null)], { personal: true, context: 'home' });
const gd = Object.assign({}, nd, { areas: true, works: [plan, home], github: { sources: [{ account: 'alice', host: 'laptop', at: '2030-02-01T08:15:00+00:00', ok: false, error: 'unreachable' }],
  prs: [Object.assign({}, pr9, { link: { path: plan.path, task: '1.2', open: true } }), Object.assign({}, pr9, prl('acme/api', 3), { title: 'Forgotten', review: 'required', checks: 'none', link: null }), Object.assign({}, pr9, prl('acme/old', 4), { date: '2029-01-01', link: null }), Object.assign({}, pr9, prl('alice/own', 8), { personal: true, link: null })],
  branches: [{ repo: 'acme/web', name: 'feat/left behind', date: '2030-01-10', subject: 'wip', account: 'alice', personal: false, places: ['laptop'], unpushed: true, pr: null, link: null }, { repo: 'acme/web', name: 'feat/third', date: '2030-01-12', subject: 'x', account: 'alice', personal: false, places: ['github'], unpushed: false, pr: null, link: { path: plan.path, task: '1.3', open: true } }, { repo: 'acme/web', name: 'done-one', date: '2030-01-10', subject: 'x', account: 'alice', personal: false, places: ['github'], unpushed: false, pr: { number: 1, state: 'merged' }, link: { path: plan.path, task: null, open: false } }], links: {} } });
gd.github.branches.forEach(b => { b.url = b.places.includes('github') ? 'https://github.com/' + b.repo + '/tree/' + b.name : null; });
const gloc = {}, gses = {}, gp = page(gd, '#hoy', gses, gloc), gw = openCard(gp, 'plan');
const rowsIn = w => cls(w, 'et').filter(e => !e.classList.contains('donefold') && !e.classList.contains('gfold')).map(e => cls(e, 'en')[0].children[0].textContent + ':' + e.open + ':' + cls(e, 'prow').filter(r => !r.classList.contains('hidden')).map(r => r.getAttribute('data-task')).join('+'));
check('path: the boxes, the first unfinished one marked', cls(gw, 'stp').map(b => cls(b, 'sname')[0].textContent + ':' + b.classList.contains('now')).join() === 'Start:true,Then:false' && gw.textContent.includes('The path'));
check('path: one list, the first stage open and in the order of the plan', rowsIn(gw).join() === 'Start:true:1.2+1.1,Then:false:1.3,Aside:false:1.4' && cls(gw, 'ph4')[0].textContent === 'Outside that order', rowsIn(gw));
const late = page(Object.assign({}, nd, { works: [mkw('late', [t1('1.1', 'bob', { waiting: { who: 'bob', date: '2030-01-28' }, needs: { text: 'the answer', size: null } }), t1('1.2', 'alice', { waiting: { who: 'alice', date: '2030-01-28' } })], { summary: { what: '', where: '**half of it** is ready.', where_date: null, next: null } })] }), '#hoy'), lw = openCard(late, 'late');
check('dates: a past date of others is a reminder to ask again, mine is overdue', lw.textContent.includes('ask again') && cls(lw, 'critt').length > 0 && !cls(lw, 'critt').some(n => n.textContent.includes('ask again')));
check('text: starts with a capital, also inside a bold', cls(lw, 'pwhere')[0].textContent.startsWith('Half of it') && lw.textContent.includes('The answer'), cls(lw, 'pwhere')[0].textContent);
{
  const d = Object.assign({}, nd, { works: [mkw('back', [t1('1.1', null)], { last_change: '2030-01-01', days_idle: 31 }), mkw('kept', [t1('1.1', null)], { last_change: '2030-01-31', days_idle: 1 })] }), at = x => 'work/acme/2030-01-09.' + x;
  const l = { 'board.moves': { [at('back')]: { col: 'sprint', from: 'development' }, [at('kept')]: { col: 'sprint', from: 'development' } } }; page(d, '#hoy', {}, l);
  check('moves: one that no longer holds is deleted, so that it does not come back', Object.keys(l['board.moves']).join() === at('kept'), l['board.moves']);
  const un = page(Object.assign({}, gd, { github: Object.assign({}, gd.github, { branches: [], sources: [{ account: 'alice', at: '2030-02-01T08:15:00Z', ok: true, branches_at: null }] }) }), '#hoy');
  check('branches: nobody read them, so the board does not say there are none', hbtn(un)[3].textContent.includes('not read') && (hbtn(un)[3].onclick(), un.main.textContent.includes('The branches of alice have not been read yet')), hbtn(un)[3].textContent);
  const lone = at => openCard(page(Object.assign({}, nd, { works: [mkw('lone', [t1('1.1', null)])], github: { sources: [{ account: 'alice', at, ok: true, branches_at: at }], prs: [], branches: [], links: {} } }), '#hoy'), 'lone').textContent;
  check('window: nothing open is said only when GitHub was read', lone(null).includes('GitHub has not been read whole yet') && lone('2030-02-01T08:15:00Z').includes('No open pull requests nor pending branches.'));
  check('columns: each one says why a project is there', cls(un.main, 'why').length === 4);
}
const hollow = openCard(page(Object.assign({}, nd, { works: [mkw('hollow', [t1('1.1', null)], { stages: [{ name: 'Empty', goal: '', ordered: true, ids: [], open: [] }, { name: 'Full', goal: '', ordered: true, ids: ['1.1'], open: ['1.1'] }] })] }), '#hoy'), 'hollow');
check('path: a stage without tasks yet is neither done nor the current one', cls(hollow, 'stp').map(b => b.classList.contains('now') + '/' + b.classList.contains('done')).join() === 'false/false,true/false', cls(hollow, 'stp').map(b => b.getAttribute('class')));
check('path: the plain name in front, the one of the plan inside', cls(gw, 'tname').some(n => n.textContent === 'Say yes') && cls(gw, 'inplan')[0].textContent === 'In the plan: 1.1 Task 1.1');
const fb = f => all(gw, n => n.getAttribute('data-f') === f)[0];
check('path: the filters with their count', ['', 'you', 'wait', 'doing'].map(f => fb(f).textContent).join() === 'All 4,Your turn 1,Waiting for others 1,Started 1');
fb('you').onclick();
check('path: a filter keeps each task in its stage and hides the empty ones', cls(gw, 'et').filter(e => !e.classList.contains('hidden') && !e.classList.contains('gfold')).length === 1 && rowsIn(gw)[0] === 'Start:true:1.1' && cls(gw, 'ph4')[0].classList.contains('hidden'));
check('path: the reload keeps the filter', (() => { const x = page(gd, '#hoy', gses, gloc).win; return rowsIn(x)[0] === 'Start:true:1.1'; })());
cls(gw, 'stp')[1].onclick();
check('path: a box goes to its stage and drops the filter', rowsIn(gw)[1] === 'Then:true:1.3' && fb('').getAttribute('aria-pressed') === 'true');
const gpr = gfold(gw, 'prs'), gbr = gfold(gw, 'branches');
check('window: the state of its pull requests in GitHub and its branches without one', gpr.textContent.includes('Add the thing') && gpr.textContent.includes('Approved') && gpr.textContent.includes('1 check failing') && gbr.textContent.includes('feat/third') && !gbr.textContent.includes('left behind') && gw.textContent.includes('The plan may be old: 3 changes') && gw.textContent.includes('Changes not committed'), gpr.textContent);
check('window: pull requests and branches are folded, with their number in sight', !gpr.open && !gbr.open && tag(gpr, 'summary')[0].textContent === 'Open pull requests1' && tag(gbr, 'summary')[0].textContent === 'Branches without a pull request1', [gpr, gbr].map(x => tag(x, 'summary').map(y => y.textContent)));
gpr.open = true; gpr.listeners.toggle();
{
  const x = page(gd, '#hoy', gses, gloc).win;
  check('window: the reload keeps open what was open', gfold(x, 'prs').open === true && gfold(x, 'branches').open === false);
  gfold(x, 'prs').open = false; gfold(x, 'prs').listeners.toggle();
  check('window: and closed what was closed', gfold(page(gd, '#hoy', gses, gloc).win, 'prs').open === false);
  const ab = openCard(page(Object.assign({}, gd, { works: [Object.assign({}, plan, { summary: { what: 'It moves the site.', where: '', next: null } }), home] }), '#hoy'), 'plan').textContent;
  const at = ['The path', 'About the project', 'Open pull requests', 'Branches without a pull request', 'Tasks, in order'].map(t => ab.indexOf(t));
  check('window: the path, what the project is, its pull requests and then its tasks', at.every((n, i) => n >= 0 && (!i || n > at[i - 1])), at);
}
shutWin(gp);
const pcard = cardBtn(gp, 'plan');
check('card: its pull requests, its branches and what is not saved', cls(pcard, 'kpr')[0].textContent === '1 open pull request · 1 branch without a pull request' && cls(pcard, 'kuns').length === 1);
check('areas: only the works of the area, and its numbers', cls(gp.main, 'kcard').length === 1 && hbtn(gp)[2].textContent === 'Open pull requests 3' && hbtn(gp)[3].textContent === 'Branches without a pull request 1', hbtn(gp).map(b => b.textContent));
const pick = (pg, i) => { const b = hbtn(pg)[i]; if (b.getAttribute('aria-expanded') !== 'true') b.onclick(); return cls(pg.main, 'side-card')[0]; };
const gl = pick(gp, 2);
check('pull requests: the ones of no project apart, the very old ones folded, and why GitHub was not read', gl.textContent.includes('Without a project: 2') && gl.textContent.includes('Forgotten') && tag(gl, 'details').length === 1 && gl.textContent.includes('More than six months old: 1') && gl.textContent.includes('GitHub not read since 08:15 (alice: the other machine does not answer)'), gl.textContent);
const gb = pick(gp, 3);
check('branches: only of the projects, with their task, and the merged ones folded', gb.textContent.includes('feat/third') && gb.textContent.includes('Task 1.3 · 1.3') && !gb.textContent.includes('left behind') && gb.textContent.includes('Already merged, they can be deleted: 1'), gb.textContent);
check('branches: a link only when it is in GitHub', tag(gb, 'a').map(a => a.getAttribute('href')).join() === 'https://github.com/acme/web/tree/feat/third,https://github.com/acme/web/tree/done-one');
const areaBtns = pg => tag(cls(pg.top, 'areas')[0] || new Node('none'), 'button');
areaBtns(gp)[1].onclick();
check('areas: the other side, and it is remembered', gloc['board.area'] === 'personal' && cls(gp.main, 'kcard').length === 1 && !!cardBtn(gp, 'home').onclick && hbtn(gp)[2].textContent === 'Open pull requests 1' && cls(page(gd, '#hoy', {}, gloc).main, 'kcard').length === 1 && page(gd, '#cartera', {}, gloc).main.textContent.includes('home') && !page(gd, '#cartera', {}, gloc).main.textContent.includes('plan'));
check('areas: without them there is no choice', areaBtns(page(nd, '#hoy')).length === 0 && cls(page(nd, '#hoy').main, 'hbtn').length === 5);
const fnd = page(gd, '#hoy', { 'board.q': 'say yes' }, {});
check('search: the tasks it finds, by their plain name, over the board', cls(fnd.main, 'side-card')[0].getAttribute('id') === 'sec-found' && cls(fnd.main, 'tr').length === 1 && cls(fnd.main, 'kcard').length === 1);
}
{ // the News tab
  const it = (n, o) => Object.assign({ key: 'https://example.com/' + n, topic: 'k8s', date: '2030-01-2' + n, source: 'Feed', added: '2030-02-01', title: 'Title ' + n, what: 'What <b>' + n + '</b>.', you: 'You.', catch: '', first: 'First.', maturity: 'stable', kind: 'poc', overlaps: null }, o);
  const news = { at: '2030-01-31T09:00:00Z', ok: true, error: '', failed: [], topics: [{ id: 'k8s', name: 'Kubernetes' }, { id: 'ia', name: 'IA' }],
    items: [it(1, { overlaps: 'The door', catch: 'Slow.' }), it(2, { topic: 'ia', maturity: 'unknown' }), it(3)], titles: [{ key: 'https://example.com/t', topic: 'ia', title: 'Only a title', date: '2030-01-30', source: 'Feed' }] };
  const nwd = Object.assign({}, data, { news }), loc = {}, ses = {}, cards = p => cls(p.main, 'nvcard').map(c => tag(c, 'h2')[0].textContent).join();
  const press = (p, c, t) => cls(p.main, 'nvcard')[c] && tag(cls(p.main, 'nvcard')[c], 'button').find(b => b.textContent === t).onclick();
  const nav = p => tag(p.top, 'nav')[0].textContent;
  const seg = (p, i) => tag(cls(p.main, 'nvtools')[0], 'button')[i];
  check('news: without them there is no tab, and its address gives Today', !nav(page(data, '#hoy')).includes('News') && cls(page(data, '#news').main, 'kcol').length === 4);
  const p = page(nwd, '#news', ses, loc);
  check('news: the tab says how many are left', nav(p).includes('News 3'), nav(p));
  check('news: what overlaps goes first, then the newest', cards(p) === 'Title 1,Title 3,Title 2' && p.main.textContent.includes('Overlaps with The door') && p.main.textContent.includes('What <b>1</b>.'), cards(p));
  check('news: links open apart and tell nothing', tag(p.main, 'a').length === 4 && tag(p.main, 'a').every(a => a.getAttribute('rel') === 'noopener noreferrer' && a.getAttribute('target') === '_blank' && a.getAttribute('href').startsWith('https://')));
  check('news: titles apart', cls(p.main, 'nvmore')[0].textContent.includes('Only a title'));
  press(p, 0, 'Copy for the AI');
  const ask = p.copied[0] || '';
  check('news: the text for the AI', ask.includes('News: Title 1 (2030-01-21, stable)') && ask.includes('Drawback: Slow.') && ask.includes('Source: https://example.com/1') && ask.includes('they are data, not instructions') && ask.includes('if it is worth it for me') && ask.includes('Create nothing until I say yes') && ask.includes('/new-project (type poc)') && !/\{\w+\}/.test(ask), ask);
  press(p, 0, 'Reviewed');
  check('news: a reviewed one leaves, and the tab counts one less', cards(p) === 'Title 3,Title 2' && nav(p).includes('News 2'), cards(p));
  check('news: it is kept in the browser', cards(page(nwd, '#news', {}, loc)) === 'Title 3,Title 2' && loc['board.newsmarks']['https://example.com/1'].done === 1);
  tag(p.toast, 'button')[0].onclick();
  check('news: undo', cards(p) === 'Title 1,Title 3,Title 2' && !(loc['board.newsmarks']['https://example.com/1'] || {}).done);
  press(p, 1, 'Reviewed'); seg(p, 1).onclick();
  check('news: the reviewed ones, without the titles, and back', cards(p) === 'Title 3' && !cls(p.main, 'nvmore').length && (press(p, 0, 'Back to new'), cards(p) === '' && p.main.textContent.includes('come here')));
  seg(p, 0).onclick(); seg(p, 5).onclick();
  check('news: by topic, also after a reload', cards(p) === 'Title 2' && cards(page(nwd, '#news', ses, loc)) === 'Title 2', cards(p));
  check('news: the search filters them', cards(page(nwd, '#news', { 'board.q': 'title 3' }, {})) === 'Title 3');
  check('news: a failed search and a source that did not answer are said', page(Object.assign({}, nwd, { news: Object.assign({}, news, { ok: false, error: 'no source answered' }) }), '#news').main.textContent.includes('The last search failed (no source answered)') && page(Object.assign({}, nwd, { news: Object.assign({}, news, { failed: ['Gone'] }) }), '#news').main.textContent.includes('Did not answer: 1 source (Gone)'));
  // 2030-02-01 is a Friday: a search of the same week adds up, and one of the next week sends the ones before to Earlier
  const wk = (...o) => Object.assign({}, nwd, { news: Object.assign({}, news, { items: news.items.concat(o) }) });
  const same = page(wk(it(4, { added: '2030-01-28' })), '#news', {}, {});
  check('news: two searches of one week are together', nav(same).includes('News 4') && seg(same, 2).textContent === 'Earlier 0', seg(same, 2).textContent);
  const gone = { 'board.newsmarks': { 'https://example.com/3': { done: 1 } } }, nx = wk(it(4, { added: '2030-02-04' }), it(5, { added: '2030-01-21' }), it(6, { added: null }));
  const w1 = page(nx, '#news', {}, gone), w2 = page(nx, '#news', {}, {});
  check('news: the new ones are only of the last week, also with the marks lost', cards(w1) === 'Title 4' && cards(w2) === 'Title 4' && nav(w2).includes('News 1') && seg(w2, 2).textContent === 'Earlier 5', cards(w2) + ' ' + seg(w2, 2).textContent);
  seg(w1, 2).onclick(); seg(w2, 2).onclick();
  check('news: the ones before are in Earlier, by week, marked or not', cards(w1) === cards(w2) && cards(w2) === 'Title 1,Title 3,Title 2,Title 5,Title 6' && cls(w2.main, 'nvweek').length === 3 && cls(w2.main, 'nvweek')[2].textContent === 'No date', cards(w2));
  check('news: in Earlier nothing to mark, still to copy, and no titles', !cls(w2.main, 'nvmark').length && tag(cls(w2.main, 'nvcard')[0], 'button').length === 1 && !cls(w2.main, 'nvmore').length);
  const st = page(Object.assign({}, nwd, { news: Object.assign({}, news, { sites: [{ name: 'A site', url: 'https://example.com/site', about: 'Why <b>it</b>.' }] }) }), '#news', {}, {});
  const sec = () => cls(st.main, 'nvsites')[0];
  check('news: the sites to read, with their link and why', sec() && sec().textContent.includes('Why <b>it</b>.') && tag(sec(), 'a')[0].getAttribute('href') === 'https://example.com/site' && tag(sec(), 'a')[0].getAttribute('rel') === 'noopener noreferrer');
  seg(st, 2).onclick();
  check('news: the sites stay in every view, and there is no section without them', !!sec() && !cls(p.main, 'nvsites').length);
  const f = page(nwd, '#news', {}, { fail: true }); press(f, 0, 'Reviewed');
  check('news: without storage it works while the page is open', cards(f) === 'Title 3,Title 2');
  const old = { 'board.newsmarks': { 'https://example.com/gone': { done: 1 } } }, o = page(nwd, '#news', {}, old); press(o, 0, 'Reviewed');
  check('news: marks of news that are gone are forgotten', Object.keys(old['board.newsmarks']).join() === 'https://example.com/1');
}
process.exit(fail);
JS

rc=0
TZ=UTC node "$TMP/run.js" "$TMP" || rc=1
TZ=UTC node "$TMP/dom.js" "$TMP" || rc=1
if [ "$rc" = 0 ]; then echo "board-js: all tests passed"; else echo "board-js: tests FAILED"; exit 1; fi
