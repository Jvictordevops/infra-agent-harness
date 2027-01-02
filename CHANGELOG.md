# Changelog

All notable changes to this project are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the versions follow [Semantic Versioning](https://semver.org/). Until 1.0.0, a minor version may change behaviour; the entry says so under **Changed**.

A release is a tag `vX.Y.Z` on `main`. The tag, `version` in `.claude-plugin/plugin.json` and the entry below must agree (the CI checks it).

## [Unreleased]

### Added

- Board: a project opens by **stages**, in the order they are done. Write a `## Stages` section in its ROADMAP (`1. **Name** — goal: 2.1, 2.3`) and, if the name of a task is technical, a line `  - Short: <name in plain words>` under it. Without stages, the objectives make the path. `check-work` warns when a stage names an unknown task or leaves an open one out.
- Board: **open pull requests and branches without one, as GitHub has them**. `board-github` reads them (read-only, with the `gh` session you already have, here or on another machine by ssh) for the accounts in `board_github=` of `.harness.conf`, and stores them for the page, which still uses no network. Each one is tied to the task whose plan or record names it. Pull requests of no project are shown apart; of the branches, only the ones of a project that is not closed are shown. If GitHub does not answer, the board keeps the last answer and says from when it is.
- Board: a **News** tab with what is new on your topics, to turn into a work or to mark as reviewed. `board-news` reads the public feeds you list in the file of `board_news=` ([example](examples/board-news.json)), and a model without tools chooses and sums up a few. Each card says what it is, what it gives you, its drawback and the first test, and copies a text to paste in your agent, which first says if it is worth it and creates nothing without your yes. Only the cards of the last week are new; the ones before go to **Earlier**, by week. A fixed section lists the sites you write in `sites` of that file. `board-news --list` tries the feeds without a model. `board-timer news on` searches once a week. Off until you set it up; it uses tokens of your plan, and what that file says of you is sent to the model.
- `board-timer on|off|status`: refreshes the board and what GitHub says every few minutes (systemd on Linux, launchd on macOS). Off until you turn it on. It does not run `check-work` nor share the posture: the commits do that.
- Board: **Work and Personal** apart, with a switch. `board_personal=` lists the works or contexts that are personal.
- `plan-notice`: after a commit that touches a work and not its README or ROADMAP, one line says so. It never blocks. On with `board=auto`; `plan_notice=off` turns it off. The board also says when a plan is three days behind its project.
- `commit_denylist=<path>` in `.harness.conf`: the `pre-commit` hook refuses a commit that has a name of that list in the text or in a path. For a repository that must not name a company, such as your personal one. A missing or empty list blocks the commit. Off until you set it.

### Changed

- Board, Today: the column of a project comes from its state (paused, waiting, moving, closed) instead of only from where you left it. You can still drag it between Sprint and Development; the move is marked and is forgotten when the state changes. Dragging into or out of Backlog and Done gives the phrase to ask for it, because the board writes nothing.
- Board, window of a project: what the project is, with its diagram, comes right after the path, and the open pull requests and the branches without one are two folded blocks with their number. They stay as you left them when the page reloads.
- Board, Today: each card says whose turn it is. The counters and "What takes minutes" open their list instead of hiding cards.
- Board: a past date on a task that waits for others is a reminder to ask again, not a delay.
- Board: each column says why a project is there. The portfolio shows the same tasks in progress and next step as the window of the project.
- `(merged)` after a pull request link still counts, but the board no longer needs it for the accounts it reads.

### Fixed

- `denylist-scan`: a name of your denylist was let through when its line also had a documentation value, such as an address of `example.com`.
- Board, Week: a task named by a commit counted as done even if it was still open. Now it is done only when the plan strikes it; the others are under "Moved, not finished".

## [0.8.0] - 2026-12-26

### Added

- `claude-fenced`: opens Claude Code inside the Sandbox Runtime of Anthropic, for a session nobody watches. It writes only in the project, the rest of your home is hidden and only the listed domains answer. It does not open if a guard does not block inside. You install the Sandbox Runtime; see `docs/tools.md`. For Linux and WSL2: on macOS the session inside was not signed in.
- Skill `fenced-task`: Claude opens that fence for you. A piece that only writes or tests code in one project, needs no cloud and no answer half way goes inside; Claude reviews the result before giving it to you, and commits and pushes outside. If the fence does not open, it says so and stops.
- Board: a pull request that is merged while its task goes on no longer counts as open. Write `(merged)` right after its link in the ROADMAP (`(mezclada)` in a Spanish repository); `load-project`, `close-task` and `role` do it for you. The board still asks nobody: without the mark, the link counts as open.

### Changed

- The `isolated` profile is not planned any more: `claude-fenced` takes its place.
- `doctor --security` no longer shows `environment: not defined`: corporate and personal environments are not planned any more. The proxy and certificate settings of a company laptop are in `docs/adapt-to-your-company.md`.
- Board, Today in columns: the open projects are cards in Backlog, Sprint, Development and Done, which you move by dragging a card or with the buttons of its window; the place is kept in the browser and moves nothing in the works repo. A project opens in a window with one line per task and, apart, the pull requests of its tasks, once each (the merged ones, marked as such). The three groups, "Expand all"/"Collapse all" and the separate list of closed works are gone; a soft light palette, also when the browser prefers dark; a button in the header turns the dark one on.

### Fixed

- `credential-guard` no longer blocks `sed "s|$HOME|~|"`, the usual way to shorten a path on the screen: a `sed` program that is one substitution and nothing else is text, not a path. Its files are still checked, and any other `sed` program (`r`, `R`, `e`, `w`, several commands in one) is checked as before.

### Security

- The decision log no longer keeps the secret values of a blocked command (`--value`, `--password`, `TOKEN=`, headers, tokens): it writes `***`. Before, a blocked `aws ssm put-parameter --value …` left its value readable in `~/.local/state/infra-agent-harness/hook-decisions.jsonl`, a file only your user can read. The first block after updating cleans the old log by itself. If a secret of yours went through a blocked command, change it: an agent that read the log has seen it.

## [0.7.0] - 2026-12-24

This release is about starting well: guides to adapt the harness to your company and to add your own tools, a finished example to read, and two guard faults fixed (`mawk` and the `grep` tool of Copilot CLI).

### Added

- Skill `role`: a brief sheet before every brief. The architect answers five short questions (what must be true at the end, whether it is already solved elsewhere, what is taken for granted, what is still open, how it is tested), does not write the brief while a question is open, and compares the result with the sheet at the review. Briefs without a sheet are reviewed as before.
- Release notes on GitHub for every version, published by the CI when a release tag passes every job, taken from this file.
- `docs/reference.md`: every skill, hook, rule pack and command with what it does, written from the code. The CI fails when one of these lists is out of date or a link between documents is broken.
- Skill `release-docs`: before a release, compares README and `docs/` with what changed since the last tag, fixes what is no longer true and records the reviewed version. In this repository the CI fails when the version goes up without that review.
- `docs/adapt-to-your-company.md`: from an installed harness to one that knows your accounts, clusters and rules, step by step, with a made-up company.
- `docs/add-a-pack.md`: how to add the rules of another cloud or tool, step by step, from an example pack (`examples/packs/acmectl`, not active). The tests of the packs no longer depend on which ones are installed.
- `examples/`: a complete made-up work (README, roadmap, brief, result, decision and evidence) that shows the whole method. A test keeps it passing `check-work`.
- Pause notice: when a conversation of more than 150,000 tokens comes back after more than an hour idle, one line says that a new task is cheaper in a new session. Once per pause; it never blocks. Claude Code with the plugin only.
- `docs/tools.md` explains what the agent sees of a long command output and how to set the limit (`bashOutputMaxChars`): when a command fails, a low limit hides the end.
- Skill `close-task` ends with one line of advice: go on in this session or open a new one.

### Changed

- Copilot CLI: the plugin is installed from this repository's marketplace (`copilot plugin marketplace add` and `copilot plugin install infra-agent-harness@infra-agent-harness`), because Copilot calls direct installs deprecated. `doctor` fails when both are installed, since the guards would run twice.
- `check-work` warns, and never blocks, when the README of an active or paused work weighs 25 KB or more: it is read whole every time the work is resumed.
- `doctor` warns about each skill of the plugin that is also in your own folder (`~/.copilot/skills`, `~/.claude/skills`), with its path: Copilot CLI shows only one of the two, and it may be the old one.
- `link-harness` no longer links the skills into `~/.copilot/skills` when the Copilot plugin is installed, and removes the links it had made there.
- `doctor` gives each guard a harmless command to read and fails, with what to install, if one of them blocks it (before, it only looked for `jq`).

### Fixed

- The guide and the README create a `.gitignore` in the work repo, so raw evidence does not end up in git.
- `doctor --security` no longer prints an internal task number.
- In Copilot CLI, `credential-guard` did not see the files given to the `grep` tool, which names them `paths`: a search inside a credential file was not blocked.
- The README said that the three guards run before the view and grep tools of Copilot CLI; only `credential-guard` does, as in Claude Code.
- The guards work with `mawk`, the default `awk` of Debian and Ubuntu: they blocked every command with it.
- `denylist-scan` no longer prints a bash warning (`ignored null byte in input`) for each image or other binary file.
- `security-profile` and `doctor` said that the `isolated` profile comes in v0.2; they now say that it is planned and not available yet.

## [0.6.0] - 2026-12-23

This release cleans up the Today screen of the board: only the projects, on the full width, with everything else one press away.

### Changed

- Board, a cleaner Today: it shows only the projects, on the full width. The heading is the date with one line of entries and their numbers (tasks in progress, waiting for others, open pull requests, upcoming dates, alerts); "Tasks in progress" filters the cards and the other four open their list under the line, one at a time, kept across the reload. A folded card shows its name, the next step without labels, its context and its last activity; "Yours", tasks in progress, dates, waits, news and the stages move into the first strip of the open card. News can be read in the opening that marks them as seen.

### Removed

- Board: the summary sentence, the four counter tiles, the "Open projects" title and the side column of Today, and with the tiles the filter by dates (a stored one is ignored).

## [0.5.0] - 2026-12-19

This release makes the board easier to read: projects grouped by what they need, the next step of each one, tasks explained in plain words that unfold in place with their brief and result, and the project diagram.

### Added

- Board data (`bin/board --json` and the page): per task, its explanation (`explain`), the tasks it comes after (`after`, only from the ids named in its `needs` text) and, for open tasks of active and paused works, its newest brief and newest other record with their text (`brief`, `result`, at most 8000 characters each, cut at a whole line and flagged); per work, the real progress (`progress`: each id once, the newest revision decides, dropped ids out; a done task counts from any revision, an open one only when it is in the current revision; works with `numbering: legacy` or renumbered ids keep the current revision; `progress.objectives` gives the same count per objective with the names of the done tasks), a summary (`summary`: first sentence of Goal; `where` is the first block of Status, or the one with the latest date, with its date apart in `where_date`; `next` is always an open task: the one the first Next steps item names, else the first of the owner, else the first in progress) and the diagram (`diagram`: the newest `diagram-` record, else the README image; only base64 png, jpeg or svg). Fields that were there do not change.
- Explained tasks: under a ROADMAP task line, indented, `Why`, `Steps` and `Done when` (`Para qué`, `Pasos`, `Hecha cuando` in `es`; keys `VOC_TASK_WHY`, `VOC_TASK_STEPS`, `VOC_TASK_DONE`). The template, both methods, and the skills `new-project` (tasks are born explained), `load-project` (an old work is explained only when resumed, only the tasks in progress, with a waiting marker or in `Next steps`), `close-task` and `role` know about them. `check-work` warns, never fails, for an open task of that kind that lacks one of the three, and only in a work whose current revision already explains a task. The extra lines do not change what the board, `check-work` and the hooks read from the task line.
- Board waits that do not mislead: one classification per open task (a result to review, the owner's, an order the executor has, others) used by the groups of Today, "Yours", "wait for others", the summary, the waiting list and the alerts. The executor is an agent of the owner, not another team: its orders are not "waiting for others". A result to review makes the project need the owner and is offered as "Next" ("Review the result: ..."); the task carries a "To review" chip. Alerts: "To review" only with a result; "No answer" for an order with no result more than 3 days after its last brief, not after another open task nor Blocked; the counter only adds what the list shows.
- Board screens, review fixes: the folded card has three lines (title and chips, "Next" on one line cut with dots, wider stages with "Now: objective of the next step · N of M tasks"); "Where we are" moves to the open card with its date apart; the stages, the counts per objective and the done lists use the per-objective progress (a plan that only has the current revision says "of the current plan"); the work page lists finished objectives with their done tasks; the counter filters leave paused projects out, like the counters; more air between group titles, objective names and counts, and the waiting list has one line between rows with the age on the right.
- Board screens: Today groups the open projects in three sections (need something from you, waiting for others, running without you) and they start folded. Each card shows the next step (it opens that task), a stage bar with where the project is, how many are yours and what is new since the last visit (kept in the browser, nothing before the first visit). Unfolded, it shows what it is, where it stands, the diagram (enlargeable) and the objectives with the done tasks folded. Every task unfolds in place with why, steps, done when, its brief and its latest result, drawn as plain text. The four counters sit on one line and two of them filter. The waiting list is compact, with the detail on click. The work page links back to Today and keeps the records folded at the end. Nothing the old board had is removed.
- Method: an optional diagram goes embedded in a record whose slug starts with `diagram-` or `diagrama-`, linked from the README, never inside the README.

## [0.4.1] - 2026-12-17

0.4.0 was tagged but not published: its macOS tests failed. This release has the same content plus the two fixes below.

### Fixed

- `tests/posture.sh`: the `normalize` checks failed on macOS (system bash 3.2) with a jq syntax error, because bash 3.2 brace-expands the `{id:...,level:...}` objects inside the eval'd check strings. The jq programs now live in variables. Only the test was affected: `bin/posture` does not use `eval`.
- Board: a brief (a record whose slug is `brief` or starts with `brief-`, done or WIP) is no longer counted as the executor's result. A delegated task goes to "Result to review" only with a done record that is not a brief and is dated on or after the last brief; otherwise it stays in "Delegated, no answer", counting the days from the last brief.

## [0.4.0] - 2026-12-16

This release adds the local read-only board (`bin/board`): a static page with the state of your works, a posture summary per machine, and the guard blocks of the last 30 days. It also adds `bin/doctor --security --json` and a fix to `credential-guard` for a tilde inside quotes.

### Added

- Machine posture on the board. `bin/posture build` writes a small summary of this machine (`${XDG_STATE_HOME:-$HOME/.local/state}/infra-agent-harness/posture/<machine>.json`, dir 700, file 600): harness version, read-only mode, the warnings and failures of `doctor --security --json --no-network` and the counts of the guard blocks of the last 30 days (no commands, reasons or paths). `bin/evidence posture sync|push|pull|status` moves the summaries between machines through the evidence store without changing the server (reserved name `harness-posture`, one immutable package per machine and snapshot; a machine uploads only when its summary changed or after 12 h; what comes down is cleaned to the known fields). `bin/board-auto` runs it before each page (at most `IAH_POSTURE_TIMEOUT`, 90 s; pending when the store is unreachable, never an error). `bin/board --json` adds `posture[]` (read only from local files) and the «Harness» screen shows one card per machine, this one first, with a warning when its data is more than 2 days old. New tests `tests/posture.sh` and `modules/evidence/tests/posture-e2e.sh`.
- Board: copy orders for the usual actions (pause or close a work; mark a task done or delegate it, the latter only with the `architect-executor` module), the visible buttons plus an accessible `⋯` menu. The page still only copies text.
- Board: "Waiting for others" shows how long each task has been waiting, longest first. `bin/board --json` adds `waiting.since` (from the ROADMAP history), `delegation`, `readme_last_change` and `roadmap_last_change`.
- Board: the refresh button copies the command that brings new commits (`repo.pull` in `bin/board --json`: `cd <repo> && git pull --ff-only`), to paste in a terminal; without an upstream branch it reloads the page as before. The page still reloads by itself every 60 s.
- Board: a folded "Method health" block (old WIP records, README behind the ROADMAP, no lessons).
- `bin/doctor --security --json`: the same posture checks as one JSON document on stdout (`schema` 1: `machine`, `platform`, `generated_at`, `harness{version, commit}`, `ro_mode`, `checks[{id, level ok|warn|fail, message}]`, `summary{ok, warn, fail}`), with stable ids and the same promise as the text (names only, never values; same exit code, 1 on a `FAIL`; works with `--no-network`). Without `--json` nothing changes. New checks in `tests/doctor-security.sh`.
- Board sample: `docs/img/make-board-sample.sh` builds a made-up works repository for the company `acme` (four works on fixed dates, only `alice`, `bob`, `Dana Doe`, `example.com` and `github.com/acme/...`) with every signal of Today and renders the page from it; `docs/img/board-today.png` is a capture of that page, shown in the README. New test `tests/board-sample.sh` checks each signal on that repository.
- Board: a "Harness" screen with what the guards blocked in the last 30 days, per day and per guard, split into real work and harness development (the cwd is the harness clone, a worktree of it or `/tmp`). The table of reasons shows the tool each one names and two signals: "probable false positive" (a credential blocked where the command does not name it) and "friction" (the same reason more than 5 times in one day of real work). The commands stay hidden until a row is opened. `bin/board --json` adds `blocks` (`null` without a log), read-only from `$IAH_HOOK_LOG` or `~/.local/state/infra-agent-harness/hook-decisions.jsonl`; in `es` and `en`.
- Board: "Open pull requests" in Today. `bin/board --json` adds `prs[{url, repo, number}]` to each ROADMAP task, read from the full `https://github.com/<org>/<repo>/pull/<N>` links on the task line (a link in a `code span` and a bare `PR #12` are text; no network, no `gh`). Today lists the PR of the open tasks of active works, longest wait first, with work, task, who it waits on and days; "Method health" warns about a PR waiting 7 days or more. The method docs, the ROADMAP template and the `close-task` and `role` skills say where to put the link.

- `bin/board --json`: read-only collector of the works repository for a local dashboard. One JSON document (`schema: 1`) with, per work, README fields, goal, status, In progress, Next steps, objectives, the tasks of the current ROADMAP (state open|doing|done, section, waiting marker), records, lessons, last change and days idle, plus the commits of the last 30 days with their `Task:`/`Tarea:` trailers and the parsed `check-work` findings. It reads only (bash, `jq`, `awk`, `git`), writes nothing in the repo and sends nothing out; `--no-check` skips the `check-work` pass; `IAH_TODAY` overrides today for tests.
- `bin/board` without `--json` writes the dashboard: one static, self-contained HTML page (`assets/board/board.html` with the data inside; no server, CDN, npm, fonts or images) to `${XDG_STATE_HOME:-$HOME/.local/state}/infra-agent-harness/board/index.html` (directory 700, file 600, atomic write) or to `--out FILE`; `--open` opens it. Screens: Today (your turn, results to review, delegated with no answer, waiting for others, sleeping works, inconsistencies, each with a copy-phrase button), Portfolio (filters and sorting), one page per work, and Week (with an export in plain words). Spanish and English text from `language`; light and dark; a CSP that forbids everything but the page itself; reloads every 60 s while visible, keeping the screen and scroll. New test `tests/board-js.sh` runs the view-model logic under `node` when available.
- `bin/board-auto` and the new `post-commit` git hook: when the works repo has `board=auto` in `.harness.conf`, every commit, pull (merge or fast-forward, `post-merge`) and `pull --rebase` (`post-rewrite`) rebuilds the dashboard with a fresh review (`board --check`) in the background. The hook returns at once and never fails; one run at a time (a call during a run asks for one more run at its end); a stale lock whose runner is gone is taken back; each build is capped by `IAH_BOARD_TIMEOUT` (300 s); git's hook variables (`GIT_DIR`, `GIT_INDEX_FILE`…) are dropped first; the last run is logged in `board/auto.log` (600). Without `board=auto` nothing changes. New test `tests/board-auto.sh`.
- Waiting marker in ROADMAP task lines: ` ⇢ <who>`, optionally ` ⇢ <who> (YYYY-MM-DD)` (a person, a team or the executor word; the date is always absolute). `check-work` warns (never errors) about a `⇢` without a valid `<who>`, a date that is not `YYYY-MM-DD` or not a real calendar date, more than one marker on a line, and a marker on a struck task. New optional key `owner=<who>` in `.harness.conf` (`IAH_OWNER` overrides; reader `conf_owner` in `bin/lib/conf.sh`) names the repository owner in markers. The `close-task`, `role` and `new-project` skills write and drop the marker; method docs and the ROADMAP template describe it.

- Optional needs field at the end of an open task line, ` · <word>: <what is missing> (<size>)` (`en`: `needs`, sizes `minutes` | `one session` | `several days`; `es`: `falta`, `minutos` | `una sesión` | `varios días`; words in `locale/*.sh` as `VOC_NEEDS`, `VOC_SIZE_*`). `bin/board --json` gives each task `needs {text, size: minutes|session|days|null}|null` (additive, schema stays 1) and the field is no longer part of `text`. The page shows it first in every task row (Today, work page, side lists) as "Needs: ..." with a size chip, falls back to the README `In progress` line for a task in progress, and Today has a "Quick wins: minutes" filter. `check-work` warns (never errors) about an empty field, a size that is not one of the three, and the field on a struck or dropped task. The `close-task`, `role` and `new-project` skills, the method docs and the ROADMAP template describe it.

### Changed

- `bin/board`: the query that counts the guard blocks now lives in `bin/lib/blocks.jq` (the page and `bin/posture` share it); same result.
- `bin/board`: `generated_at` takes the date of `IAH_TODAY` when it is set, so a page built for a fixed day is not shown as old data.
- `bin/board` no longer runs `check-work` in the build (it took ~18 s): `--check` runs it and stores the review in `board/check.json` next to the page (dir 700, file 600, atomic); the default build reads the stored one if it belongs to the same repository; `--no-check` neither runs nor reads. New JSON key `check_info {source, at, commit, stale}`; the Alerts tile and card show how old the review is, or `board --check` when there is none.
- Board page redesigned: app bar with tabs, summary tiles, Your turn grouped in one card per work (project name as title, task descriptions from the ROADMAP, due chips), upcoming dates, context colour chips, a table-based portfolio and a richer work page; same single file, same CSP, light and dark. In-progress items such as `Nothing.`, `Nada` or `-` are now treated as empty (a closed work with `- Nothing.` was reported as inconsistent).
- `bin/board --json`: every item under the ROADMAP `Dropped` section now has `state: "dropped"` (before, an unstruck one was `"open"`).

### Fixed

- credential-guard: a tilde typed inside quotes or escaped is text, as the shell does not expand it there. `grep -n '~' f`, `awk '$1 ~ /x/' f` and `yq '.a == "~"' f` pass; a bare `~` or `~/...` still blocks, and so do `cat ~`, `grep x ~/.ssh/*` and `cat $HOME/.ssh/id_rsa`. The parser (`hooks/lib/cmdparse.awk`) marks a quoted `~` like a quoted `*`, `?` and `[`, and drops the marker character from the command line it reads. `gh auth token` and the other secret-printing commands stay blocked.
- Board: on narrow screens the table headers no longer sit 56 px below the top of their scrolling box (a media rule was overridden by the rule that follows it).
- Board: code and bold in task names are rendered instead of showing backticks, and are plain text in the copied phrases.
- Board: a long "Needs" line no longer covers its size label in the side lists.
- Board: `git` settings such as `log.showRoot=false` or `log.showSignature` no longer change what the dashboard reads from the history.
- A `⇢` inside a `` `code span` `` is plain text: `bin/board` no longer cuts the task name at it, and the page no longer cuts the description there (`check-work` already ignored it; new test with such a line).
- `bin/board` failed with "could not build the data" once every work in the repo had a commit and the history went past the 30-day window: the collector stops reading `git log` early, git died of SIGPIPE and `pipefail` failed the build. The early stop is now expected. New test with a long history.

## [0.3.0] - 2026-12-11

This release adds Copilot CLI: `copilot plugin install Jvictordevops/infra-agent-harness` gives Copilot the three guards and the skills, as Claude Code has them (tested on macOS with Copilot CLI 1.0.124). It also adds a read-only AWS session for the agent (`bin/aws-scoped`, tested on a real account) and moves `credential-guard` entirely onto the common command parser.

### Added

- `bin/aws-scoped`: a `credential_process` helper that gives the agent a read-only AWS session cut out of your own, with the STS operation `get-scoped-credentials` and the policy `packs/aws/scoped-readonly.json` (describe, list and get calls of 29 named services, because STS rejects a wildcard service such as `*:Describe*`; no secret values, API Gateway key values, object contents, tokens or `AssumeRole`). The source profile must be an SSO or role session: STS refuses access keys and the root user. The region is required, nothing is cached or written to disk, and the refusals of STS (access keys, root, a malformed policy, an expired login, a CLI without the operation) come with what to do. A policy with a wildcard service is refused before calling AWS. `link-harness` does not write `~/.aws/config`: the guide shows the three lines to copy. Keep read-only mode on: with it off the agent can still use the source profile. Kubernetes is not covered (EKS sees the same role ARN). Tested on a real account with AWS CLI 2.43.5 and an SSO administrator role: same identity, writes refused (`UnauthorizedOperation` on a `--dry-run`), reads allowed, secret values, object contents, SSM parameters and `AssumeRole` refused (table in `docs/architecture.md`).
- `bin/doctor --security` says, for each profile of `RO_PROFILES`, whether `~/.aws/config` runs `aws-scoped` for it (`scoped: read-only policy`, plus a warning if read-only mode is off) or warns (`not scoped`). It only reads that file.
- `packs/aws/secret-commands`: `aws sts get-scoped-credentials` and `aws-scoped` print credentials, so `credential-guard` blocks them on the screen.
- Copilot CLI support documented and checked: `copilot plugin install Jvictordevops/infra-agent-harness` gives Copilot the three guards from `hooks/hooks.json` (tested with Copilot CLI 1.0.119). README, `docs/guide.md` (new "Copilot CLI" section) and `docs/threat-model.md` say what Copilot has and lacks: no permission rules, no `strict` sandbox, no session-start notices, no `confidence-nudge`.
- `bin/doctor` looks, offline, for the guards in each route (Claude Code plugin, `~/.claude/settings.json`, Copilot plugin, the repo's `.claude/settings.json` and `.github/hooks/*.json`) and prints the routes it found. It **fails** when one tool would run the guards twice (Claude Code: two of plugin, user settings, repo settings; Copilot: the plugin plus repo hooks). A file in an unexpected format is reported as unknown, never as a failure. It warns when Copilot CLI is in use (`~/.copilot/config.json` or `~/.copilot/installed-plugins/`) and nothing registers the guards for it, and on a machine without Claude Code it skips the Claude Code hook checks.

### Changed

- `credential-guard` follows the output of the commands that print a secret on the common parser (`hooks/lib/cmdparse.awk`, routing on with `CMDP_ROUTE=1`), in the same `awk` run as the credential paths: its own lexer is gone. A command whose output it cannot follow is blocked. The parser now reads `case … esac` inside `$(…)`, for every guard.
- The optional module `two-machine` is renamed `architect-executor`: it is two roles (architect, executor) in two sessions, on the same machine or on different ones, with the same tool or different tools. `modules=two-machine` still works as the old name, and `bin/doctor` warns: "module two-machine was renamed architect-executor: change modules= in .harness.conf". The module README now says that on one machine each session needs its own clone of the work repo.
- README: the diagram of "How it fits together" is now an image (`docs/img/how-it-fits.svg`, light and dark) that follows a command through the layers; `docs/architecture.md` has a new section on the read-only AWS session, with its flow. A second image (`docs/img/how-work-flows.svg`) shows how a work is organized and the optional architect-executor module.
- `block-destructive-platform` blocks with exit 2 and the reason on stderr, like the other guards, instead of `{"decision": "block", …}` on stdout with exit 0. Claude Code shows the reason to the agent the same way; Copilot CLI documents exit 2 as deny and does not document the JSON. Anything that parsed that JSON from the guard has to read the exit code instead.

- Every block of the three guards (and every fail-closed case) goes through one function, `guard_deny` (`hooks/lib/fail-closed.sh`): the reason on stderr, as before, and the same reason as `{"permissionDecision":"deny","permissionDecisionReason":"<guard>: …"}` on stdout (built by `jq`; without `jq` only stderr), exit 2. Claude Code still reads stderr on exit 2, so what the agent sees there does not change; Copilot CLI shows the reason of the JSON, and with stderr alone only said "hook exited with code 2" (checked live on Copilot CLI 1.0.119). A call that passes still writes nothing. Anything that read stdout of a guard as empty on a block has to expect the JSON.
- The guards work in the `cwd` of the hook input when that folder exists (`hooks/lib/input.sh` changes into it; otherwise they stay where they are). Copilot CLI runs a plugin hook in the plugin folder, so `credential-guard` resolved relative paths (`realpath`, links) against the plugin and the decision log recorded the plugin folder as `cwd`.

### Fixed

- `credential-guard` let a secret reach the screen when the command that prints it came after a wrapper with options or through a shell: `sudo -u root gh auth token`, `nice -n 5 …`, `timeout -s KILL 5 …`, `env -u X …`, `stdbuf -o0 …`, `echo $(case x in x) gh auth token;; esac)`, `echo "gh auth token" | bash`, `bash <<< "gh auth token"`, `find . -exec gh auth token \;`, `su -c "gh auth token" root`, `gh auth token | (cat)` and a pipe continued on the next line. They are blocked now; piping it into the tool that uses it, or keeping it in a variable, still passes.
- Security: the three guards (`ro-guard`, `block-destructive-platform`, `credential-guard`) read only the input format of Claude Code (`tool_name`, `tool_input`). In the format of Copilot CLI (`toolName: "bash"`, `toolArgs` as a JSON string or an object, `toolInput`) the command came out empty and the guard let everything through without a word. They now read both formats with one call to `jq` (`hooks/lib/input.sh`; Copilot's `bash`, `view` and `grep` are `Bash`, `Read` and `Grep`), and a shell tool call in Copilot's format whose command cannot be found (`toolArgs` that is not JSON, or has no command) is blocked with "unrecognised hook input"; so is any Copilot tool call whose `toolArgs` string is not JSON, and a `view` call without a path (a `grep` without a path passes). A call in Claude Code's format with an empty command still passes, as before. Registering the guards in Copilot CLI is not part of this change.
- `tests/doctor-security.sh` compared the output of `wc -l` as text; the `wc` of macOS pads it with spaces, so the macOS job failed on the `v0.2.0` tag. Only the test changes; the plugin is the same as in 0.2.0.

### Known limits

- The guards need `gawk` or the `awk` of macOS. With `mawk` as `awk` (the default on Debian and Ubuntu) they cannot read commands and block every one (they fail closed): install `gawk`.
- Copilot CLI warns that installing a plugin straight from a repository is deprecated and that only `plugin@marketplace` installs will be supported later.
- If a skill of the plugin also exists, with the same name, in `~/.copilot/skills` (for example a link left by an earlier manual install), Copilot shows only one of them: remove the old one.

## [0.2.0] - 2026-11-16

This release is for Claude Code only: the guards, `ro` and the skills work with Claude Code; Copilot CLI gets the skills and the instructions, not the guards. Copilot hooks and the Copilot adapter come in v0.3.

### Added

- `bin/doctor --security [--no-network]`: the posture of the machine in one short run. Shows the profile, packs and environment; warns about read-only mode off, permission prompts turned off (`bypassPermissions`, `skipDangerousModePermissionPrompt`, `Bash(*)`) in the user, local and repo settings (FAIL under `strict`), and credential variables in the environment (names only, never values); shows the AWS role (`ro aws sts get-caller-identity`) and the Kubernetes permissions (`ro kubectl auth can-i --list`) of `RO_PROFILES` and `RO_CONTEXTS`. It does not check whether a role can write, and `ro` is unchanged.
- Agents do not write the user's Claude Code settings, the harness configuration or the installed copy of the plugin. `ro-guard` blocks, in every mode, a redirection or a command that writes there (`>`, `>>`, `tee`, `cp`/`mv`/`ln`/`install`/`rsync`/`scp` to it, `rm`, `sed -i`, `touch`, `chmod`, `truncate`, `dd of=`…); reading, listing and naming them is fine. `hooks/settings.base.json` adds the matching `Edit` deny rules, and `bin/link-harness` adds one for the install directory when it is a plain directory. A harness installed as a git clone is where it is developed and is **not** protected (`bin/doctor` says so). The command parser reports the target of each redirection to the guards that ask for it (`cmd_redir`).
- A `SessionStart` hook, `install-check`, tells the agent (once per session, in one line) when the `deny` and `Read(…)` rules that `link-harness` merges are missing from `~/.claude/settings.json`, with the command that fixes it. It is silent when the rules are there.

### Changed

- `credential-guard` reads the command line with the common parser too (`hooks/credential-guard/cred-sink.awk`); its own parser is gone. The program of `jq` (its first argument) is no longer taken for a path: `jq '.key' f.json` (a `*.key` file to the old parser) passes; the files it reads are still checked (`jq . ~/.aws/credentials`, `jq -f`, `--rawfile`, `--slurpfile`, `< file`). `sed` and `yq` are not exempt: a `sed` program can read (`1r`, `R`) and run (`e`) and a `yq` filter can load files, so `sed "s|$HOME|~|" f.txt` still blocks (a known false positive). A command nested more than 4 levels deep now blocks, as in the other guards. The parser gains `VL` (words with their quoted globs marked) and a fourth argument of `cmd_redir`; the other sinks do not use them.
- `ro-guard` reads the command line with a common parser (`hooks/lib/cmdparse.awk`, one `awk` per command; the list of commands whose arguments are text is `hooks/lib/cmdparse-data.txt`). A forbidden tool named only as text no longer blocks (`git commit -m "use aws"`, `command -v aws`, `source ./aws-env.sh`, a heredoc to `cat`). Forms that got through now block: `sudo -u x`, `nice -n 5`, `timeout -s KILL 5` before a tool, `find -exec`, `echo '…' | bash`, `xargs -n 1`, and a command nested more than 4 levels deep. `bash file.sh` and `source file` are not inspected.
- `block-destructive-platform` reads the command line with the same parser: a destructive command named only as text no longer blocks (`git commit -m "avoid terraform destroy"`, `grep "kubectl delete"`, `echo`, `sed`, a heredoc to `cat` or `tee`, single quotes, comments, inline `python3 -c`). Forms that got through now block (`sudo -u x`, `nice -n 5`, `timeout 5`, `xargs -I{}`, `echo '…' | bash`, a heredoc or here-string to a shell, `find -exec`, `<(…)`, a command nested more than 4 levels deep). The rule files of the packs do not change. The arguments of a tool that is not on `hooks/lib/cmdparse-data.txt` (`gh pr create --body "…"`) are still searched.

### Fixed

- `bin/evidence key-backup` with the Bitwarden backend showed no question and looked hung: the prompt of `bw unlock` was lost when its output is captured. The backend now asks the master password on the terminal and passes it to `bw` by environment variable (never in arguments, never printed or stored); with no terminal it says so.
- `bin/hooks/prepare-commit-msg`: a new ROADMAP revision, which copies the old one, no longer adds a trailer for every struck or in-progress item it repeats; only items that change.
- `tests/run` works from a plugin copy without `.git` (the stable link in plugin mode) and from any directory.
- `bin/doctor --security` no longer lists the variables of Claude Code itself (`CLAUDE_CODE_*`) among the credential variables.

### Documentation

- Plugin icon (`assets/icon.png`, `assets/icon.svg`) and `icon` in `.claude-plugin/plugin.json`; the Anthropic plugin directory shows it.
- Skills for Copilot CLI in plugin mode: only this harness's skills are linked; how to link your own.
- README: one table of what the harness protects and what it does not (one row per layer: what it stops, what it does not, what you do), checked with a case per row against the hooks. The threat model and the guide link to it.

## [0.1.0] - 2026-11-11

First public version. Everything below is new.

### Added

- **Guards** (Claude Code PreToolUse hooks), active in every security profile:
  - `block-destructive-platform`: blocks destructive platform commands (`terraform destroy`, `kubectl delete`, `aws … delete-*`, `helm uninstall`…), from the rules of each pack.
  - `credential-guard`: blocks reading, copying or sending credential files and showing the output of commands that print a secret; using them passes.
  - `ro-guard`: in read-only mode, cloud, cluster and remote tools only run through `bin/ro`; in every mode, agents cannot change the security profile.
  - They fail closed: without `jq`, or with an input they cannot parse, they block.
- **Read-only executor** `bin/ro`: one allow-listed read command at a time (`aws`, `kubectl`, `helm`, `git`, `gh`, file readers), here or on another machine over SSH.
- **Rule packs** `packs/{aws,kubernetes,helm,terraform}`: the platform rules as data, each with its tests. Format in `packs/README.md`.
- **Security profiles** `permissive`, `standard` (default) and `strict` (`bin/security-profile`). `strict` turns on the sandbox of Claude Code with an allow-list of domains and every credential file denied inside it.
- **Permission rules**: `deny` and `ask` rules of the core and the packs, and one `Read(…)` deny rule per credential file, merged into `~/.claude/settings.json` by `bin/link-harness`.
- **Decision log**: every block is appended to `~/.local/state/infra-agent-harness/hook-decisions.jsonl`.
- **Work method**: `bin/new-work`, `bin/check-work`, templates and skills (`new-project`, `load-project`, `close-task`, `init-context`, `troubleshoot`, `digest`, `parallel-audit`, `parallel-review`, `role`), in a light and a full variant, with English and Spanish vocabulary.
- **Git hooks** for the work repository: `pre-commit` (gitleaks, `check-work`), `prepare-commit-msg` (task trailers), `commit-msg` (optional AI attribution check, `ai_attribution=block`), `post-merge` and `post-rewrite`.
- **Tools**: `bin/link-harness` (install, idempotent, `--dry-run`), `bin/doctor` (read-only check of a machine; `--tests` runs the guard tests), `bin/denylist-scan` (nothing that identifies a company or a person gets published).
- **Optional modules**: `evidence` (shared evidence store, encrypted archives, clipboard between machines) and `two-machine` (architect and executor on two machines).
- **Packaging**: Claude Code plugin and marketplace in this repository; manual install as the fallback.
- **Documentation**: `README.md`, `docs/guide.md`, `docs/threat-model.md`, `docs/architecture.md`, `docs/tools.md`, `docs/method.md`, `docs/method-full.md`, `packs/README.md`.

### Known limits

- The guards stop mistakes, not an adversary: see `docs/threat-model.md`.
- A command whose text only mentions a blocked command (in a commit message, a `grep` pattern or a heredoc) can be blocked too.
- Hooks are registered for Claude Code only. Copilot CLI gets the skills and the instructions, not the guards.
- Tested on Linux, WSL2 and macOS (bash 3.2 and its awk). The sandbox of the `strict` profile has been used on WSL2 only. Windows without WSL is not supported.
