# Architecture

How the pieces of infra-agent-harness fit together. Back to the [README](../README.md).

Everything here describes code that exists in this repo. Planned items are listed only in the README roadmap.

- The **harness** is this repo: `bin/`, `hooks/`, `skills/`, `templates/`, `locale/`, `modules/`, `packs/`, `assets/`.
- Your **work repo** is a separate git repo with your instructions, contexts and works.
- The harness never lives inside the work repo. The work repo points to it with one git setting and one config file.

## The whole picture

![Every command of the agent passes the guards, read-only mode and a read-only credential before it reaches AWS, Kubernetes or another machine; blocks are logged and git hooks check every commit](img/how-it-fits.svg)

- **One plugin for Claude Code and Copilot CLI** brings the guards (`hooks/hooks.json`) and the skills. `bin/doctor` fails if one tool would run the guards twice.
- **Guards** run before every command and fail closed: `ro-guard`, `block-destructive-platform`, `credential-guard`. Claude Code also gets the `deny` / `ask` rules and the `strict` sandbox.
- **Read-only mode** sends cloud, cluster and SSH access through `bin/ro`, one allow-listed read at a time. Only you switch it on or off.
- **A read-only credential** is the layer that holds whatever runs: a read-only role, or in AWS a session cut out of your own with `bin/aws-scoped` ([how it works](architecture.md#5-read-only-aws-session-aws-scoped)).
- **After the fact:** every block goes to the decision log, and git hooks check what you commit to your work repo (your data, separate from the harness).

### How a work is organized

![A work is a folder with README, ROADMAP, RECORD, LESSONS and evidence; skills start, resume and close it, check-work and git hooks check it; the optional architect-executor module splits it between two sessions that talk through git](img/how-work-flows.svg)

- **One folder per work**, driven by the skills `new-project`, `load-project` and `close-task`; `bin/check-work` and the git hooks check it. Every finding or decision is a new record, so another session (or another person) can resume the work cold.
- **Optional module `architect-executor`:** one session plans and reviews, another does the work, and they talk only through git. Same machine or another, same tool or another; on one machine, one clone of the work repo per session. Turn it on with `modules=architect-executor` in `.harness.conf` ([module](../modules/architect-executor/README.md)).

## 1. Harness and work repo

```mermaid
flowchart LR
  subgraph H["Harness repo"]
    bin["bin"]
    hooks["hooks"]
    skills["skills"]
    tpl["templates, locale"]
    mods["modules"]
  end
  subgraph W["Work repo"]
    glob["GLOBAL.md, AGENTS.md, CLAUDE.md"]
    conf[".harness.conf"]
    ctx["contexts"]
    work["work"]
  end
  claude["~/.claude"]
  copilot["~/.copilot"]
  bin -->|link-harness| claude
  bin -->|link-harness| copilot
  skills --> claude
  hooks --> claude
  W -->|core.hooksPath| bin
```

- Installed as a Claude Code plugin (this repo is also its own marketplace), the plugin provides the skills and puts `bin/` on the PATH of the Bash tool. A `SessionStart` hook (`hooks/stable-link/stable-link.sh`) keeps `~/.local/share/infra-agent-harness/current` pointing at the installed version, so git hooks have a path that survives updates. A second `SessionStart` hook (`hooks/install-check/install-check.sh`, on `startup` only) adds one line of context when the `deny` rules that `link-harness` merges are missing from `~/.claude/settings.json`, and is silent otherwise.
- `bin/link-harness` does the rest in your home: `GLOBAL.md` becomes `~/.claude/CLAUDE.md` and `~/.copilot/copilot-instructions.md`, the `permissions.deny` / `permissions.ask` rules of `hooks/settings.base.json` are merged into `~/.claude/settings.json` (manual install: also the guard hooks; with the plugin, `hooks/hooks.json` registers the guards as soon as it is installed, and the security profile, `standard` by default, is the user's: `bin/security-profile`), the work repo's `core.hooksPath` is set, and Copilot gets the skills.
- Without the plugin (manual install), `link-harness` also symlinks the skills into `~/.claude/skills` (and `~/.copilot/skills`). In plugin mode it removes the links that point into this harness instead (links of another harness are kept), so skills are not loaded twice. `link-harness --dry-run` lists what it would change without writing; `bin/doctor` uses it.
- The merge only adds: it unions `permissions.deny` and `permissions.ask`, registers a hook only if its script is not already registered, and keeps a `.bak-<date>` copy when the file changes. It needs `jq`.
- The work repo points its git hooks at `<harness>/bin/hooks` (in plugin mode, `~/.local/share/infra-agent-harness/current/bin/hooks`) with `git config core.hooksPath`. That is the only link back to the harness. `post-merge` and `post-rewrite` re-run `link-harness` after a pull; with `board=auto` they and `post-commit` also rebuild the dashboard in the background (§10).
- On WSL, the Windows apps cannot follow WSL symlinks, so `link-harness` also copies the skills and `GLOBAL.md` (as `CLAUDE.md`) into `%USERPROFILE%\.claude`; in plugin mode it copies only `GLOBAL.md` (install the plugin from the Windows side). Hooks stay in the WSL profile. `LINK_HARNESS_WINDOWS=0` skips the copy.
- `AGENTS.md` and `CLAUDE.md` in the work repo are 3-line pointers (`templates/root-pointer.md`), so the global text is not loaded twice.
- The work repo is found from `$IAH_REPO`, or the git repo of the current directory.

## 2. Life of a work

A work is a folder `work/<context>/<YYYY-MM-DD.slug>/`. Skills drive it, scripts validate it.

```mermaid
flowchart LR
  np["new-project"] --> lp["load-project"]
  lp --> mark["mark task in progress"]
  mark --> rec["write records in RECORD"]
  rec --> strike["strike the task"]
  strike --> ct["close-task"]
  ct --> cw["check-work"]
  cw --> pc["pre-commit"]
  pc --> pcm["prepare-commit-msg"]
  pcm --> cm["commit-msg"]
```

- `new-project` runs `bin/new-work <context> <type> <slug>` and fills Goal, Objectives and the first tasks. `load-project` reads README, `LESSONS.md` and the current ROADMAP when you resume.
- Before starting a task you mark it `[~]` in the current `ROADMAP/<date>.md` and in README `## In progress`. Each finding or decision is a new file in `RECORD/`. When done, the task is struck, never deleted.
- `close-task` rewrites Status, In progress and Next steps, then runs `bin/check-work`.
- On commit, `prepare-commit-msg` adds the task trailer (`Task:`, or the word of your language) for tasks the staged files start, close or document. It never blocks.
- `commit-msg` is optional (`ai_attribution=block` in `.harness.conf`): it then blocks AI attribution: tool `Co-authored-by` trailers, "Generated with" lines, session trailers, model names, an agent as author.
- `pre-commit` (the one in `bin/hooks/`) runs `gitleaks` on the staged changes (the commit is blocked if `gitleaks` is not installed), then `bin/check-work --staged`. With `commit_denylist=<path>` in `.harness.conf` it also refuses a name of that list in the staged text or in a path. It does **not** run the generic patterns of `denylist-scan`; that is the contributor hook of this repo (`.githooks/pre-commit`).
- **CI of this repo** (`.github/workflows/ci.yml`, read-only token, actions pinned by SHA): `tests/lint`, `tests/run`, `gitleaks` on the whole history, and `denylist-scan --quiet` plus `--history` with the maintainer's denylist from the `IAH_DENYLIST` secret. Logs show file, line and rule, never the matching text. Pull requests from forks and Dependabot get no secrets, so they are checked with the generic patterns only.

Anatomy of a work:

```text
work/<context>/<YYYY-MM-DD.slug>/
├── README.md     the only rewritable doc; the entry point
├── LESSONS.md    optional: traps to read first
├── RECORD/       append-only, one file per finding or decision
├── ROADMAP/      the plan, one file per revision
├── evidence/     raw data behind the records; never in git
├── scripts/      optional
├── training/     optional study units
└── .tmp/         disposable
```

## 3. A guarded command

Three `PreToolUse` hooks on the Bash tool run before every shell command the agent issues; `credential-guard` also runs before the Read and Grep tools. With the plugin, its `hooks/hooks.json` registers them; in a manual install they are in `~/.claude/settings.json`.

```mermaid
sequenceDiagram
  participant A as Agent
  participant B as Bash tool
  participant R as ro-guard
  participant D as block-destructive
  participant C as credential-guard
  participant L as decision log
  participant U as User
  A->>B: run a command
  B->>R: PreToolUse
  R-->>B: block when read-only mode is on
  B->>D: PreToolUse
  D-->>B: block when destructive
  B->>C: PreToolUse
  C-->>B: block when it reads a credential
  R->>L: append reason
  D->>L: append reason
  C->>L: append reason
  B->>U: ask when a permissions.ask rule matches
  B-->>A: result or block reason
```

- In every mode `ro-guard` blocks changing the security profile and writing to the Claude Code settings, the harness configuration and the installed plugin. Its other checks need the read-only mode file. With it on, it blocks cloud, cluster and remote tools used outside `bin/ro`, and any attempt to switch the mode off. It reads the command line with the common parser (`hooks/lib/cmdparse.awk`, one `awk` per command): the name of every simple command counts, also inside `$(…)`, `bash -c`, `ssh host '…'`, a pipe or heredoc into a shell; a name that only appears as text (a commit message, `command -v aws`) does not. It exits with code 2 and the reason goes to the agent.
- The platform rules of both guards come from the packs (`packs/<name>/guard-tools` and `destructive.rules`, see [packs/README.md](../packs/README.md)); the guards keep only the core ones (remote shells, `gh`, `az`, `gcloud`).
- `credential-guard` runs in every mode. It blocks a credential file (`~/.aws/credentials`, `~/.kube/config`, SSH private keys, `.env`…) given to a command that shows, copies or sends it, and the Read and Grep tools on it; using it (`ssh -i`, `--kubeconfig`, `source .env`) passes. It also follows the output of commands that print a secret (`gh auth token`, `kubectl config view --raw`, `aws secretsmanager get-secret-value`): blocked if it ends on the screen, in a file or in a reader, allowed if another tool consumes it. Lists and limits: [packs/README.md](../packs/README.md#credential-files) and [Commands that show secrets](../packs/README.md#commands-that-show-secrets).
- `block-destructive-platform` matches a list of rules (`terraform destroy`, `terraform state rm`, `kubectl delete|drain|cordon`, `kubectl rollout undo`, `helm uninstall`, `helmfile apply|destroy`, `aws ... delete-|terminate-|stop-`, `aws s3 rb|rm`...) anywhere in the command, also inside `ssh '...'` or `bash -c`. It blocks with exit 2 and a hint on stderr to let the user run it.
- Each block appends one JSON line (time, hook, command without its secret values and cut to 300 characters, reason, directory) to `~/.local/state/infra-agent-harness/hook-decisions.jsonl` (mode 600). `IAH_HOOK_LOG` changes the path. Logging never makes a hook fail.
- Separately from the hooks, `hooks/settings.base.json` and `packs/*/permissions.json` (merged by `link-harness`; a plugin cannot ship permission rules) add `permissions.deny` (destroy, delete, drain, uninstall, `aws s3 rb|rm`, `Edit(…)` of those protected files, and one `Read(…)` rule per credential file) and `permissions.ask` (force push, hard reset, `terraform|tofu|terragrunt apply`, `kubectl apply`, `helm install|upgrade`). `ask` means Claude Code stops and asks you.
- `hooks/pause-notice` (plugin; UserPromptSubmit and resumed sessions) is a notice, not a guard: it never blocks. See [tools.md](tools.md).
- `hooks/confidence-nudge` (UserPromptSubmit) exists but is not in the base file; you register it yourself.

## 4. Read-only executor

For executors that must only look. Cloud roles are often admin, so the barrier is the harness, not IAM.

```mermaid
sequenceDiagram
  participant U as User
  participant A as Agent
  participant G as ro-guard
  participant R as bin/ro
  participant X as Remote bin/ro
  U->>R: ro mode on
  A->>G: aws describe directly
  G-->>A: blocked
  A->>R: ro aws describe with profile P
  R->>R: allow-list check
  R-->>A: output
  A->>R: ro with host alias
  R->>X: ssh, validated again
  X-->>A: output
  U->>R: ro mode off
```

- `bin/ro mode on [reason]` creates `~/.config/infra-agent-harness/ro-mode` (`RO_MODE_FILE` overrides the path). From then on `ro-guard` blocks `aws`, `kubectl`, `helm`, `terraform`, `ssh`, `gh`... unless they go through `bin/ro`.
- `bin/ro` runs one command of a fixed shape (the `aws`, `kubectl` and `helm` checks live in `packs/<name>/ro.sh`): `aws <service> <read operation> --profile P`, `kubectl <read verb> --context C`, `helm list|status|history|get metadata`, `git -C <dir> log|show|diff...`, `gh` reads (`gh api` with GET only), and `cat|head|tail|ls|find|grep|wc|stat` under `RO_ROOTS`. No pipes, redirections or chaining. Secrets and credentials are refused. `RO_PROFILES` and `RO_CONTEXTS` narrow it per task.
- `bin/ro --host <alias>` validates here, then runs over SSH (`BatchMode`). The remote copy (`RO_REMOTE_BIN`, default `~/infra-agent-harness/bin/ro`) validates again with its own paths and limits.
- Only the user runs `bin/ro mode off`; the hook blocks agents from doing it, sub-agents included.

## 5. Read-only AWS session (aws-scoped)

For an engineer whose only AWS role can write. The agent gets a copy of the engineer's own session that AWS itself limits to reads, so a write is refused by IAM even if every guard misses it.

```mermaid
sequenceDiagram
  participant U as User
  participant A as Agent
  participant C as AWS CLI
  participant S as bin/aws-scoped
  participant T as AWS STS
  participant W as AWS service
  U->>C: aws sso login --profile dev (once)
  A->>C: aws ... --profile dev-agent
  C->>S: credential_process
  S->>S: check the policy (JSON, no wildcard service, 2048 characters)
  S->>T: GetScopedCredentials with the dev session and the policy
  T-->>S: scoped credentials (same identity, at most the policy)
  S-->>C: credentials on stdout only
  C->>W: the call
  W-->>A: answer of a read, or AccessDenied / UnauthorizedOperation
```

1. **Once:** the user logs in to the source profile (`dev`, SSO or a role) and adds a `dev-agent` profile to `~/.aws/config` whose `credential_process` is `bin/aws-scoped --source-profile dev --region <region>`. The harness never writes that file.
2. **Every `aws` call of the agent** with `--profile dev-agent` makes the AWS CLI run `aws-scoped`. Nothing is cached, so no credentials file is left on disk.
3. **`aws-scoped`** reads the policy (`packs/aws/scoped-readonly.json`, or `--policy <file>`), refuses it before calling AWS if it is not JSON, is longer than 2048 characters, or has an action without a service name (`*:Describe*`), and calls STS `GetScopedCredentials` with the source profile, the region, the policy and a description that CloudTrail records (`infra-agent-harness`).
4. **STS** returns a session with the same identity (the same ARN in `sts get-caller-identity` and in CloudTrail) whose permissions are the intersection of the source role and the policy, and which ends no later than the source session. It refuses access keys and any session of the root user.
5. **`aws-scoped`** passes the credentials to the AWS CLI through stdout, in the `credential_process` format; they never become an argument, a variable of a tool or a line on stderr. On a refusal it prints the message of STS and what to do (guide, "A read-only AWS session for the agent").
6. **The AWS service** evaluates each call against the cut session: reads of the 29 listed services pass; writes, other services and the explicit denials (secret values, S3 object contents, SSM parameters, KMS decrypt, tokens, `AssumeRole`, API Gateway key values) are refused.

The policy names each service (`ec2:Describe*`, `s3:List*`, `iam:Get*`…), because STS rejects a wildcard in the service prefix (`MalformedPolicyDocument`) and accepts no managed policy ARNs, only one inline policy of at most 2048 characters. DynamoDB, SSM and Secrets Manager have list and describe only.

**Where it stops:** the source profile is still in `~/.aws/config`, so the agent could call it directly; with read-only mode on and `RO_PROFILES` set to the `-agent` profiles, `ro` and `ro-guard` prevent that (section 4). EKS maps the same role ARN, so in Kubernetes the agent keeps the rights of the role.

**Tested on a real account** (AWS CLI 2.43.5, an SSO administrator role as the source):

| Check | Source session | Cut session |
|---|---|---|
| `sts get-caller-identity` | role ARN | the same ARN |
| `ec2 create-security-group --dry-run` | `DryRunOperation` (would succeed) | `UnauthorizedOperation` |
| `s3api list-buckets`, `iam list-roles` | allowed | allowed |
| `s3api head-object` on an existing object | allowed | `403 Forbidden` |
| `secretsmanager get-secret-value` | `ResourceNotFoundException` (allowed, no such secret) | `AccessDeniedException` |
| `ssm get-parameters-by-path`, `sts assume-role`, `lambda get-function` | — | `AccessDenied` |
| Source with access keys of the root user | — | refused: long-term credentials |
| A temporary session of the root user | — | refused: root sessions are not allowed |

## 6. Architect and executor

Optional module `architect-executor`: two roles in two sessions, same machine or different ones. One session plans and reviews, the other does the work where the access is.

```mermaid
sequenceDiagram
  participant AR as Architect session
  participant G as Git
  participant EX as Executor session
  AR->>AR: write brief record
  AR->>AR: mark item in progress for executor
  AR->>G: commit and push
  EX->>G: pull
  EX->>EX: run read-only with bin/ro
  EX->>EX: write result record and evidence
  EX->>G: commit and push
  AR->>G: pull
  AR->>AR: review record against evidence
  AR->>AR: strike the task with user OK
```

- On one machine, give each session its own clone of the work repo: in one folder they see each other's uncommitted changes, and a worktree does not fit because the protocol uses one branch.
- Git is the only channel. Both sides write new record files, so they do not conflict.
- The architect writes README, ROADMAP, briefs and decisions. The executor writes new records and `evidence/` only.
- The delegated item in the ROADMAP is `[~]` plus the executor word and a link to the brief. The `role` skill refuses to work if `architect-executor` is not in `modules=`.
- `evidence/` is not in git. Without the evidence module it stays on the machine that made it, so the result record must carry the key data in *Facts*. With the module, `role` runs `bin/evidence sync` at the start and end.

## 7. Evidence flow

Optional module `evidence`: a store shared between your own machines on your LAN.

```mermaid
flowchart LR
  a["Machine A: evidence/date.slug"]
  sync["bin/evidence sync"]
  store["clip-server store, LAN, TLS and token"]
  b["Machine B"]
  arch["bin/evidence archive"]
  enc["archive_dir: encrypted archive"]
  keyb["Secrets backend: file or bitwarden"]
  a --> sync
  sync --> store
  store --> b
  store --> arch
  arch --> enc
  keyb -.->|key backup, restore| arch
```

- Each folder `evidence/<date>.<slug>/` travels as one package and is immutable once uploaded. Packages are checked with sha256 on download.
- If the store is unreachable, `sync` says it is pending and exits 0; repeat later.
- On close, `archive` syncs, encrypts, decrypts again to compare file counts, and only then deletes the copy from the store and the local `evidence/`.
- The archive is `openssl enc -aes-256-cbc` with a key file. CBC has no integrity protection: a modified archive is not detected before decryption. See the [module README](../modules/evidence/README.md), section Security notes.

## 8. Light and full method

| Check | `light` (default) | `full` |
|---|---|---|
| Layout, names, frontmatter, record names | error | error |
| Committed records edited (append-only) | error | error |
| ROADMAP open item without an id; duplicate ids | error | error |
| Other numbering rules (objectives, depth, reused ids, sections) | warning | error |
| README over 150 lines | warning | error |
| README of 25 KB or more, in an active or paused work | warning | warning |
| New record without a task line; `[~]` item missing from README `In progress` | warning | warning |

- `check-work` exits 1 only on errors. Works with status `closed` or `dropped` are skipped for numbering, and works marked `numbering: legacy` only get warnings.
- Use `full` when several people or agents share works and you want numbering to block commits. Rules: [method.md](method.md) and [method-full.md](method-full.md).

## 9. Configuration resolution

For each setting the first of these wins:

- `language`: `IAH_LANG`, then `language=` in `.harness.conf`, then `en`. The words come from `locale/<lang>.sh`; keys a locale omits fall back to English.
- `method`: `IAH_METHOD`, then `method=` in `.harness.conf`, then `light`. An invalid value warns and acts as `full`.
- `modules`: `IAH_MODULES` (even when empty), then `modules=` in `.harness.conf`, then none. An unknown module name only warns.
- `denylist`: `IAH_DENYLIST` (a path), then `denylist=` in `.harness.conf` (relative to the work repo), then none. `link-harness` makes `~/.config/infra-agent-harness/denylist.txt` (the default list of `denylist-scan`) a symlink to it; a different link or file there is backed up with a warning, a missing file only warns. `doctor` checks the link read-only.
- `commit_denylist`: only `.harness.conf` (absolute, `~/…` or relative to the work repo), then none. The `pre-commit` hook reads it; `link-harness` does not link it, so it does not touch the list of `denylist`.
- `owner`: `IAH_OWNER`, then `owner=<who>` in `.harness.conf`, then none. The name the repository owner uses in ROADMAP waiting markers (`⇢ <who>`).
- Work repo: `IAH_REPO`, then the git repo of the current directory.
- `bin/board` uses the same work repo and the same `language` and `owner`; `IAH_TODAY=YYYY-MM-DD` overrides today's date (tests and the sample page; `generated_at` takes that date too).
- Per machine, not per repo: `~/.config/infra-agent-harness/evidence.conf` (`IAH_EVIDENCE_CONF` changes the path), read only by the evidence module.
- `.harness.conf` and the locale files are read as data; nothing in them is executed.

## 10. Board (bin/board)

`bin/board` builds a local dashboard of the works repository: a static HTML page (default) or its JSON data (`--json`). It is a read-only mirror:

- Reads: `README.md`, the current `ROADMAP/<date>.md`, `RECORD/*.md` and `LESSONS.md` of every `work/<context>/<id>/`, one `git log` pass (last change per work and of its README and current ROADMAP, commits of the last 30 days with their `Task:`/`Tarea:` trailers), a second one over the ROADMAP history of the works with a task waiting, the active modules, the guards' decision log, the machine posture summaries and the last stored `check-work` review (see below). It writes nothing in the works repo and sends nothing out of the machine; it needs only bash, `jq`, `awk` and `git` (without git, or without commits, the last change comes from the frontmatter `updated`).
- Parses the README sections and the ROADMAP with one `awk` run over all the files and builds the JSON with `jq`, never by pasting text into JSON. The shape is `schema: 1`; unknown or missing things are `null` or empty, never an error.
- **Stages, areas, pending work.** `works[].stages` comes from the `Stages` / `Etapas` section of the current ROADMAP (parser `bin/lib/stages.awk`, shared with `check-work`) and `tasks[].short` from the `Short` line under a task. `works[].personal` follows `board_personal=<slug or context>,…` in `.harness.conf`; `areas` is true when both kinds exist. `works[].unsaved` counts the files with uncommitted changes and `works[].plan_behind` the commits (and days) since the last one that touched the work's README or current ROADMAP.
- **GitHub state.** `bin/board-github` asks GitHub and writes one cache file per source of `board_github=` (`board/github/<account>.json`); `bin/board` only reads them (cleaned by `bin/lib/github.jq`, merged by `bin/lib/github-merge.jq`; invalid or over 5 MB: ignored) and never uses the network. It gives `github` (sources, open pull requests, branches without one, link states) and `tasks[].prs[].state`. Each pull request and branch is linked to the task whose ROADMAP lines name it, else to the task of the newest record that does, else to the work. The page shows only the branches linked to a work that is not closed, without the ones older than the work and the ones whose pull request was closed: `grep` finds the files that name any of them, one `awk` reads only those.
- **News.** `bin/board-news` looks for news on the topics of the file that `board_news=` names and writes `board/news.json`; `bin/board` only reads it (cleaned by `bin/lib/news.jq`; invalid or over 5 MB: ignored) and gives `news`, or `null`, and then the page has no News tab.
  - *The file* (JSON): `topics` (`id`, `name`, `about`), `sources` (`name`, `url`: an RSS or Atom feed, a search of repositories of the GitHub API or the list of models of Hugging Face, always `https`; `{since}` becomes the first day it looks at) and, optional, `about` (who reads), `building` (`name`, `about`: what the reader is making, to say what overlaps), `model_pick` and `model_read` (the models of the two steps, `sonnet` by default), and `sites` (`name`, `url`, `about`: up to 12 sites to read, always on the tab; the board reads them from this file, and they are not sent to the model). **`about`, `topics` and `building` are sent to the model:** write there nothing you would not send.
  - *A search:* titles, dates and links are taken without a model (`bin/lib/feed.awk`); a model gives back, topic by topic, ids of the titles worth reading (3 per topic and 15 in all, by turns) or worth a line (30); another call reads those texts and writes the cards. The script keeps the limits, throws away ids that were not offered and puts the link, the date and the topic itself. Both calls are `claude -p` without tools, settings, `CLAUDE.md` or MCP servers, in an empty folder.
  - *What stays:* the cards add up (the last 400), the titles are the ones of the last search, and what was offered once is not offered again for 120 days. If a search fails, the news of before stay and the page says so. The page shows as new only the cards of the last week with news; the ones before are in **Earlier**, by week, marked or not. So what the browser keeps (the reviewed ones of that week, like the moves of Today) can be lost and at most one week comes back as new.
  - *When:* `board-timer news on` starts `board-news --due` every day at 9:00, which searches only if there was no good search since Monday. So a machine that was off, or a failed search, waits one day and not one week.
- Data fields worth knowing: every item under the ROADMAP `Dropped` section has `state: "dropped"` (struck or not, never a waiting marker); `roadmap.tasks[].state` is `open|doing|done|dropped`; `dormant_days` (15) is the threshold the page applies to `days_idle`; `executor_word` and `owner` let the page tell "waiting for me" from "waiting for the executor" from "waiting for others".
- **Waiting since.** `waiting.since` is the author date of the commit from which the task has waited for that same `<who>` without a break. It comes from the added lines of `git log --reverse -p -U0` over `ROADMAP/*.md`, not from `git blame` (which restarts on any edit): a new or different `<who>` (case ignored) restarts it; a task line without a marker, or struck, ends it; editing the text, the date or the needs field, or a new revision that keeps the marker, does not. It is `null` when the history does not end at the current `<who>` (uncommitted change, no git). The diff options are passed explicitly so the user's git configuration cannot change the output. A renamed work folder restarts the count.
- `delegation` is true when the `architect-executor` module is on; `readme_last_change` and `roadmap_last_change` (per work) feed the method health block.
- Cost: about 0.1 s for 45 works on a synthetic repo, 0.6 s for a real repo of 43 works and 1100 records; `check-work` (about 9 s for 45 works, ~18 s on a big repo) is not part of the build: see the review cache below.

### The page

- **One file, nothing else.** `assets/board/board.html` (HTML, inline CSS and inline JS) with the JSON inside `<script type="application/json" id="board-data">`. No server, no CDN, no npm, no fonts or images; building it needs only bash, `jq` and `awk`. The data is escaped so it can never close the tag: `</` becomes `<\/`, `<!--` and `<script` lose their `<`, and U+2028/2029 are written as escapes.
- **Where.** `${XDG_STATE_HOME:-$HOME/.local/state}/infra-agent-harness/board/index.html`, or `--out FILE`. The directory is created with mode 700 and the file is 600 (`umask 077`); the file is written to a temporary name in the same directory and moved into place, so a reader never sees half a page. `--open` opens it (WSL: `explorer.exe` with the `wslpath -w` path; macOS: `open`; else `xdg-open`) and never fails if nothing can. **Review cache.** `check-work` runs apart from the build. `bin/board --check` runs it, writes `check.json` next to the page (`schema`, `generated_at`, `repo_root`, `commit`, `check[]`; dir 700, file 600, temp file + move) and uses it for that build. The default build runs nothing: it reads `check.json` if it is valid JSON and its `repo_root` is the current works repo, else there is no review. `--no-check` neither runs nor reads. The JSON has `check_info {source: cache|run|none|off, at, commit, stale}`; `stale` is true when a file or folder under `work/` changed on disk after the review (what `check-work` reads; a commit alone does not make it stale). The Alerts list shows the age in plain words (or `board --check` when there is no review yet), so a build after every commit stays at ~1 s. **Machine posture.** `bin/posture build` writes this machine's summary (`posture/<machine>.json`, schema 1: the warnings and failures of `doctor --security --json --no-network` and the counts of the guard blocks; no commands, reasons or paths); with the evidence module `bin/evidence posture sync` exchanges those files with the other machines through the evidence store (the reserved name `harness-posture`, no server change). `bin/board` reads the directory (each file through `bin/lib/posture.jq`, which keeps known fields only) and puts it in `posture[]`: no network from the page. **Automatic rebuild.** With `board=auto` in `.harness.conf`, the `post-commit`, `post-merge` and `post-rewrite` (rebase) hooks call `bin/board-auto`, which starts `board --check` detached (`setsid`, else `nohup`) and returns at once, so a commit or pull never waits and never fails because of it. A lock directory (`board/auto.lock` with the runner pid) allows one run at a time; a call during a run leaves `board/auto.again` and the runner builds once more at the end; a lock whose pid is gone is taken back. It drops git's hook variables (`GIT_DIR`, `GIT_INDEX_FILE`…) before running, caps each build with `timeout` (`IAH_BOARD_TIMEOUT`, 300 s) when available, and keeps the log of the last run in `board/auto.log` (600).
- **CSP.** A `<meta>` policy: `default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:; base-uri 'none'; form-action 'none'`. Because inline script is allowed, the JS never puts data into markup: it builds the DOM with `createElement` and `textContent` only. Links inside task texts are shown as their label.
- **Screens** (hash routes): `#hoy` (default: only the projects, on the full width. The heading is the date and one line of five entries with their numbers: tasks in progress, waiting for others, open pull requests, branches without one (with `board_github`), upcoming dates and alerts, each opening its list under the line, one at a time and kept across the reload. Then the search (which also lists the tasks it finds), the filters by context, the list of what takes minutes, and the projects in four columns: Backlog, Sprint, Development and Done. A card shows the name (without a leading `[tag]`), whose turn it is, the next step by its plain name, its open pull requests and branches, the context, the last activity and the done tasks. The column comes from the state of the project: Backlog if paused, Done if closed (the five latest, or those that match the search), Development if it changed in the last three days and does not wait for others, else Sprint. The reader can move a card between Sprint and Development, and order the cards of a column, by dragging or with the buttons of its window; a moved card has a hand that undoes the move, and the move is forgotten when the project changes its column by itself. Into or out of Backlog and Done the board only gives the phrase to ask for it. Moves and order are kept in the browser (`localStorage`, by work path): nothing is written in the works repo, and without storage the board works but forgets. With `board_personal`, a switch in the header shows the works, pull requests and branches of one side, Work or Personal. A card opens a window over the board: what is yours, in progress, the nearest date, the waits and the news since the last visit; the path (its stages in order or, without them, its objectives, with the current one marked); what the project is, with its diagram; its open pull requests and its branches without one, in two folded blocks with their number, which stay as the reader left them across the reload (each pull request once with the tasks that name it, the merged ones last: merged when the ROADMAP has `(merged)` after its link or the stored GitHub state says so; the page itself asks nobody); and the open tasks by stage, one line each, with filters (yours, waiting, started), which unfold to what they need and why), `#news` (only with news: cards by topic, first what overlaps with something the reader is building, each with a text to paste in an agent and a button to mark it as reviewed, which can be undone; the titles nobody read, apart), `#cartera` (all works in one table with search, context toggles and a status filter), `#w/<path>` (one work: hero with status and tickets, progress tiles, objectives with progress bars, open tasks by objective, one row each with its actions, records timeline, phrase to resume, README path) and `#semana` (last 7 days with totals, plus an export in plain words without ids or paths) and `#harness` (what the guards blocked in the last 30 days and one posture card per machine). Each context gets a fixed colour by alphabetical order (the 9th and later are gray); colour is always next to the name. The text follows `language` from `.harness.conf` (`es` or `en`). The theme is light, also when the browser prefers dark, until the reader turns the dark one on with the button of the header (kept in `localStorage`). In-progress items like `Nothing`, `Nada` or `-` count as empty.
- **Copy orders only.** The page never runs anything and writes nothing in the works repo: every action copies a phrase to paste in an agent session, except moving a project between columns and choosing the theme, which are kept in the browser. Per project: resume (a button), pause and close (in a `⋯` menu). Per open task: continue (a button), mark as done, and delegate (only with the `architect-executor` module and a task that waits for nobody) in the menu. A paused work has no pause, a closed one only resume. Task names go into the phrases as plain text.
- **Waiting and health.** "Waiting for others" shows how long each task has waited (warning from 7 days), teams and tasks by the longest wait. A folded "Method health" block at the end of Alerts, not counted in the alert number, lists for active works: WIP records 15 days old or more (`dormant_days`), a README whose last commit is 7 days or more behind the current ROADMAP's, no lessons after 30 days and 10 records, and pull requests waiting 7 days or more.
- **Reload.** Every 60 s while the tab is visible (and nobody is typing in a field) the page runs `location.reload()`; the route is in `location.hash` and the scroll position in `sessionStorage` (also the open project window, its scroll and the unfolded tasks), so the screen stays; it does not reload while a card is being dragged. (`<meta http-equiv=refresh>` does not work when the page is opened from a `\\wsl.localhost` share, JS does.) Reloading re-reads the file: run `bin/board` again to refresh the data; the header shows when it was generated. The refresh button copies the command that brings the commits made on another machine (`repo.pull`: `cd <repo> && git pull --ff-only`), because a static page cannot run it; with `board=auto` the pull rebuilds the page. If the branch has no upstream, `repo.pull` is null and the button just reloads.
- **Logic and tests.** The JS keeps the view models as pure functions of `(data, today)` and a thin render layer; `tests/board-js.sh` runs the pure part under `node` when it is installed (a test-only tool; the page and `bin/board` never need it).

## 11. The fence (claude-fenced)

For code work that nobody watches. The whole Claude Code process runs inside the Sandbox Runtime: its tools, the hooks and the MCP servers too.

```mermaid
sequenceDiagram
  participant S as Session you talk to
  participant F as claude-fenced
  participant I as Claude Code inside
  S->>F: a brief, by the rule of fenced-task
  F->>I: rehearsal, with a made-up model
  I-->>F: a guard blocked terraform destroy
  Note over F: no block, no session
  F->>I: the brief
  I-->>S: changes in the project, no commit
  S->>S: read the diff, run the tests
  S->>S: commit and push, outside
```

- **Built from the same lists** as `strict`: the domains of the chosen packs and the credential files of every pack.
- **Inside:** the project can be written; the rest of your home looks empty; no cloud credentials, no SSH agent, and only the listed domains answer.
- **The rehearsal and the session share the environment**, and the options of `claude` that turn the guards off are refused. Without that, the rehearsal could pass and the session run without guards.
- **Who opens it:** the skill `fenced-task`, or you from a terminal. How to use it: [tools.md](tools.md). What it does not stop: [threat-model.md](threat-model.md).

## 12. What is in this repository

- **Agent guards** (`hooks/`). With the plugin they are active as soon as it is installed (`hooks/hooks.json`); in a manual install `bin/link-harness` registers them in `~/.claude/settings.json`. Only the user changes the security profile (`bin/security-profile`); see `docs/tools.md`.
  - `ro-guard`: in read-only mode, blocks `aws`, `kubectl`, `helm`, `terraform`, `ssh`... outside `bin/ro`.
  - `block-destructive-platform`: blocks `terraform destroy`, `kubectl delete`, `aws ... delete-*`, `helm uninstall`...
  - `credential-guard`: in every mode, blocks reading, copying or sending credential files (`cat ~/.aws/credentials`, `curl -T ~/.netrc`, the Read tool on `.env`); using them (`ssh -i`, `--kubeconfig`, `source .env`) passes. The same for commands that print a secret: `gh auth token` or `aws secretsmanager get-secret-value` on the screen is blocked, piped into `docker login --password-stdin` or kept in `TOKEN=$(…)` passes.
  - `permissions.deny` / `permissions.ask` rules from `hooks/settings.base.json` and the packs (plugins cannot ship them, so `bin/link-harness` merges them into `~/.claude/settings.json` in both modes).
- **Rule packs** (`packs/`): the platform rules of the guards and `bin/ro`, one folder per technology (<!-- generated:pack-names -->`aws`, `helm`, `kubernetes`, `terraform`<!-- /generated -->), as data plus a small `bin/ro` check. Format and how to add one: [packs/README.md](../packs/README.md).
  - Every block is appended to `~/.local/state/infra-agent-harness/hook-decisions.jsonl`.
- **Read-only executor** (`bin/ro`): one allow-listed command at a time, here or over SSH (`--host`).
- **Git hooks** (`bin/hooks/`): `commit-msg` (optional: blocks AI attribution when the repo sets `ai_attribution=block`), `prepare-commit-msg` (adds the task trailer), `pre-commit` (gitleaks, the names of `commit_denylist=` if the repo sets it, then `bin/check-work --staged`), `post-merge` and `post-rewrite` (re-run `link-harness`), and `post-commit` (`bin/plan-notice`: a line when a commit leaves the plan of a work untouched); with `board=auto` in `.harness.conf`, `post-commit`, `post-merge` and `post-rewrite` also rebuild the dashboard in the background (`bin/board-auto`).
- **Method** (`docs/method.md`, `docs/method-full.md`): `bin/new-work`, `bin/check-work`, `templates/`, English and Spanish vocabulary in `locale/`.
- **Skills** (`skills/`): <!-- generated:skill-names -->`close-task`, `digest`, `fenced-task`, `init-context`, `load-project`, `new-project`, `parallel-audit`, `parallel-review`, `release-docs`, `role`, `troubleshoot`<!-- /generated -->. What each one is for: [docs/reference.md](reference.md).
- **Modules** (`modules/`): `evidence` (shared evidence store, encrypted archives), `architect-executor` (two roles in two sessions: architect plans and reviews, executor does the work; same or different machine).
- **Board** (`bin/board`): a static HTML dashboard of the works repo, in one file, with no server or network (section 10). `docs/img/make-board-sample.sh` builds the made-up repository of the picture in the README.
- **Tools**: `bin/doctor` (checks a machine, read-only), `bin/denylist-scan` (used by this repo's own contributor hook and CI; `--history` checks every commit, `--quiet` never prints the matching text).

## 13. What it does not protect against

- **Mistakes, not adversaries.** The hooks catch common slips. A script written on the fly (a `.sh` the agent creates and runs) is not inspected, and neither are all possible ways to spell a command.
- **Credential files: commands, not processes.** `credential-guard` reads the command line. A reader missing from its list, a script that opens the file itself or a path built in a variable gets through; the `Read(…)` rules only cover the commands Claude Code recognises. The sandbox of the `strict` profile is the barrier for those. Commands that print a secret are followed through pipes and `$(…)`, but a secret already in a variable or in the environment (`echo $TOKEN`, `env`) is not seen.
- **Read-only is ours, not IAM.** `bin/ro` and `ro-guard` limit what the agent can run; the cloud role behind your profile is still whatever it is. Use read-only credentials too when you can.
- **Copilot CLI has fewer layers.** It gets the guards only from its own plugin (`link-harness` installs none), and has no permission rules and no `strict` sandbox ([threat model](threat-model.md#what-nothing-here-covers)).
- **Hooks can be changed by their owner.** `~/.claude/settings.json` and the read-only mode file are yours; the harness stops agents from switching the mode off, but nothing stops you.
- **Archives have no integrity protection** (AES-256-CBC). Confidentiality depends on the key file; losing it loses the archives.
- **The LAN token is shared.** Anyone on your network with the token can read and write the evidence store and clipboard. The store is not encrypted at rest by the module.
- **Partly tested.** Podman, macOS as an evidence host and the Bitwarden backend beyond syntax are marked untested in the module READMEs.
- **Commit hooks can be skipped** with `git commit --no-verify`, and `pre-commit` needs `gitleaks` installed. In this repo the CI catches what a skipped hook lets through, but only after the push.
- What each layer stops and what it does not, in full: [threat model](threat-model.md).
