# infra-agent-harness

A safe-by-default harness for AI coding agents that work on real infrastructure, with traceable work.

> Status: early public version (before 1.0). It guards against mistakes, not against an adversary: read the [threat model](docs/threat-model.md) before you rely on it.

## Why

- Platform engineers often run agents (Claude Code, Copilot CLI) with cloud roles that are administrators. One wrong command is enough.
- The harness puts guards in front of the agent: hooks that block destructive commands, deny and ask rules for writes, and a read-only mode where cloud and cluster access goes through an allow-listed wrapper.
- Every finding and decision is written down as an append-only record, so another session (or another person) can resume the work cold.
- The harness is a separate repo from your work: you clone it once and point your work repo at it.

## How it fits together

![Every command of the agent passes the guards, read-only mode and a read-only credential before it reaches AWS, Kubernetes or another machine; blocks are logged and git hooks check every commit](docs/img/how-it-fits.svg)

- **One plugin for Claude Code and Copilot CLI** brings the guards (`hooks/hooks.json`) and the skills. `bin/doctor` fails if one tool would run the guards twice.
- **Guards** run before every command and fail closed: `ro-guard`, `block-destructive-platform`, `credential-guard`. Claude Code also gets the `deny` / `ask` rules and the `strict` sandbox.
- **Read-only mode** sends cloud, cluster and SSH access through `bin/ro`, one allow-listed read at a time. Only you switch it on or off.
- **A read-only credential** is the layer that holds whatever runs: a read-only role, or in AWS a session cut out of your own with `bin/aws-scoped` ([how it works](docs/architecture.md#5-read-only-aws-session-aws-scoped)).
- **After the fact:** every block goes to the decision log, and git hooks check what you commit to your work repo (your data, separate from the harness).

### How a work is organized

![A work is a folder with README, ROADMAP, RECORD, LESSONS and evidence; skills start, resume and close it, check-work and git hooks check it; the optional architect-executor module splits it between two sessions that talk through git](docs/img/how-work-flows.svg)

- **One folder per work**, driven by the skills `new-project`, `load-project` and `close-task`; `bin/check-work` and the git hooks check it. Every finding or decision is a new record, so another session (or another person) can resume the work cold.
- **Optional module `architect-executor`:** one session plans and reviews, another does the work, and they talk only through git. Same machine or another, same tool or another; on one machine, one clone of the work repo per session. Turn it on with `modules=architect-executor` in `.harness.conf` ([module](modules/architect-executor/README.md)).

Full detail and more diagrams: [docs/architecture.md](docs/architecture.md).

## What you get

- **Agent guards** (`hooks/`). With the plugin they are active as soon as it is installed (`hooks/hooks.json`); in a manual install `bin/link-harness` registers them in `~/.claude/settings.json`. Only the user changes the security profile (`bin/security-profile`); see `docs/tools.md`.
  - `ro-guard`: in read-only mode, blocks `aws`, `kubectl`, `helm`, `terraform`, `ssh`... outside `bin/ro`.
  - `block-destructive-platform`: blocks `terraform destroy`, `kubectl delete`, `aws ... delete-*`, `helm uninstall`...
  - `credential-guard`: in every mode, blocks reading, copying or sending credential files (`cat ~/.aws/credentials`, `curl -T ~/.netrc`, the Read tool on `.env`); using them (`ssh -i`, `--kubeconfig`, `source .env`) passes. The same for commands that print a secret: `gh auth token` or `aws secretsmanager get-secret-value` on the screen is blocked, piped into `docker login --password-stdin` or kept in `TOKEN=$(…)` passes.
  - `permissions.deny` / `permissions.ask` rules from `hooks/settings.base.json` and the packs (plugins cannot ship them, so `bin/link-harness` merges them into `~/.claude/settings.json` in both modes).
- **Rule packs** (`packs/`): the platform rules of the guards and `bin/ro`, one folder per technology (<!-- generated:pack-names -->`aws`, `helm`, `kubernetes`, `terraform`<!-- /generated -->), as data plus a small `bin/ro` check. Format and how to add one: [packs/README.md](packs/README.md).
  - Every block is appended to `~/.local/state/infra-agent-harness/hook-decisions.jsonl`.
- **Read-only executor** (`bin/ro`): one allow-listed command at a time, here or over SSH (`--host`).
- **Git hooks** (`bin/hooks/`): `commit-msg` (optional: blocks AI attribution when the repo sets `ai_attribution=block`), `prepare-commit-msg` (adds the task trailer), `pre-commit` (gitleaks, then `bin/check-work --staged`), `post-merge` and `post-rewrite` (re-run `link-harness`), and `post-commit`; with `board=auto` in `.harness.conf`, `post-commit`, `post-merge` and `post-rewrite` also rebuild the dashboard in the background (`bin/board-auto`).
- **Method** (`docs/method.md`, `docs/method-full.md`): `bin/new-work`, `bin/check-work`, `templates/`, English and Spanish vocabulary in `locale/`.
- **Skills** (`skills/`): <!-- generated:skill-names -->`close-task`, `digest`, `fenced-task`, `init-context`, `load-project`, `new-project`, `parallel-audit`, `parallel-review`, `release-docs`, `role`, `troubleshoot`<!-- /generated -->. What each one is for: [docs/reference.md](docs/reference.md).
- **Modules** (`modules/`): `evidence` (shared evidence store, encrypted archives), `architect-executor` (two roles in two sessions: architect plans and reviews, executor does the work; same or different machine).
- **Board** (`bin/board`): a static HTML dashboard of the works repo (Today: what needs you; Portfolio; one page per work; Week; Harness: one card per machine with its read-only mode, `doctor` warnings and block counts (the other machines' summaries come through the evidence module), then what the guards blocked in the last 30 days, split into real work and harness development, with the commands hidden until a row is opened) in one self-contained file, with no server, network or npm. It copies the order you want to give (resume, pause, close, mark a task done, delegate it) for you to paste in the agent, shows how long each task has been waiting and where the method is slipping. `bin/board --json` prints its data: every work (goal, status, tasks with their state, waiting marker and needs field (what is still missing and how big it is, ` · needs: <what> (minutes|one session|several days)`; `falta` in Spanish), records, last change, recent commits, `check-work` findings, and `blocks`: the guard blocks of the last 30 days from the hooks' decision log, with no commands except in a separate list for unfolding a row, and `posture`: the summaries of the machines read from `~/.local/state/infra-agent-harness/posture/`, counts only). It is a read-only mirror: it only reads the works repo and sends nothing anywhere (bash, `jq`, `awk` and `git` only). `--out FILE` and `--open` choose where it goes and open it; `check-work` runs apart (it takes ~20 s): `bin/board --check` runs it and stores the review, and every other build only reads the last stored one (the page says how old it is); `--no-check` ignores it. With `board=auto` in `.harness.conf`, the git hooks rebuild it with a fresh review in the background after every commit and pull (`bin/board-auto`; they never wait for it).

  ![The Today screen of the board, built from a made-up works repository for the company acme](docs/img/board-today.png)

  The Today screen, built from a made-up works repository (`acme`, `alice`, `bob`), with one project open: the projects grouped by what they need, each with its next step; what waits for others, open pull requests, upcoming dates and alerts (results to review, sleeping works, where the method slips) are one press away in the line under the header. `docs/img/make-board-sample.sh` builds that repository, so you can open the same page yourself and the picture can be redone.
- **Tools**: `bin/doctor` (checks a machine, read-only), `bin/denylist-scan` (used by this repo's own contributor hook and CI; `--history` checks every commit, `--quiet` never prints the matching text).

## What it protects and what it doesn't

Mistakes, not an adversary. From the strongest layer to the weakest; "You do" is what you must set up (usually nothing). Detail: [threat model](docs/threat-model.md). In Copilot CLI the hook guards (`ro-guard`, `block-destructive-platform`, `credential-guard`) and the decision log work; the `strict` sandbox and the `deny` / `ask` permission rules (which the protected-files row also relies on) are Claude Code only.

| Layer | Stops | Does not stop | You do |
|---|---|---|---|
| Read-only credential | Every cloud write, whatever runs | Reads of data the role can read; Kubernetes, if the AWS session is cut with `aws-scoped` (EKS sees the same role) | Give the agent a read-only role; in AWS with an admin role, cut one with `bin/aws-scoped` and keep `ro mode on`: with the mode off the agent can still use your source profile ([guide](docs/guide.md#a-read-only-aws-session-for-the-agent)) |
| `strict` profile (sandbox) | Writes outside the session folder, unlisted domains, credential files, also from a script | `ro`; a session opened in your home | Optional: `security-profile set strict` |
| `claude-fenced` (the whole session in a fence) | The same, for every tool, hook and MCP server of the session | Uploads to an allowed domain; what it writes in the project | Optional, for unattended runs: install `srt`, open with `claude-fenced` |
| Read-only mode (`ro`, `ro-guard`) | `aws s3 ls` typed outside `bin/ro` while the mode is on | A tool not on its list (`psql`); a script that calls the tool | With an admin role: `ro mode on`, once |
| `block-destructive-platform` | `kubectl delete pod x`, `terraform destroy`, anywhere in the line | A destructive command not on the list; the same call from a script or SDK | Nothing |
| `credential-guard` | `cat ~/.aws/credentials`, `curl -T ~/.netrc`, `gh auth token` on the screen | `cd ~/.aws && cat credentials`; a secret already in a variable (`echo $TOKEN`) | Nothing: using a credential (`ssh -i`) passes |
| Protected files (`ro-guard`, `deny`) | The agent writing `~/.claude/settings.json`, the security profile or the installed plugin | A clone loaded for development; a person with access to your machine | Run `link-harness` once: plugins cannot ship the `deny` rules |
| After the fact | Nothing: it records every block (`hook-decisions.jsonl`) and `gitleaks` stops a secret in a commit | What ran | `gitleaks` installed |

## Quick start

The guards work with `gawk`, with `mawk` (the default `awk` of Debian and Ubuntu) and with the `awk` of macOS. With one they cannot use they block every command, and `bin/doctor` says so.

### As a Claude Code plugin (main path)

This repo is also its own plugin marketplace. The manual install below is the fallback. Step by step, with what you should see at each step: [docs/guide.md](docs/guide.md).

```bash
claude plugin marketplace add Jvictordevops/infra-agent-harness
claude plugin install infra-agent-harness@infra-agent-harness
```

- The plugin provides the skills and puts `bin/` (`check-work`, `new-work`, `ro`, `link-harness`...) on the PATH of the agent's Bash tool. A `SessionStart` hook keeps `~/.local/share/infra-agent-harness/current` pointing at the installed version.
- Needs `jq` (and `git`; `gitleaks` for the commit hook). The guards read every command with `jq`: without it they block every call and say why, they never let it through.
- The guards (`ro-guard`, `block-destructive-platform`, `credential-guard`) are active as soon as the plugin is installed: its `hooks/hooks.json` registers them as PreToolUse hooks (Bash; `credential-guard` also on Read and Grep). The security profile defaults to `standard` (`bin/security-profile`).
- Start one Claude Code session after installing: its `SessionStart` hook creates the stable link. Then, once, from your work repo (see the manual steps 2 and 3 below to create it), run `link-harness` from a terminal: it merges the `permissions.deny` / `permissions.ask` rules (plugins cannot ship them; it adds no hooks and removes the guard entries a previous plugin-mode run put in `~/.claude/settings.json`, backing the file up first), links `GLOBAL.md`, sets the repo's git hooks and handles Copilot. Plugin commands are only on the agent's PATH, so from a terminal use the plugin directory, for example `~/.local/share/infra-agent-harness/current/bin/link-harness` (the link exists after the first Claude Code session with the plugin). Copilot skill links always go through that stable link, never into the versioned plugin directory. If you skip `link-harness`, a second `SessionStart` hook (`hooks/install-check/install-check.sh`) says so in one line at the start of each session while any `deny` rule is missing from `~/.claude/settings.json`; with the rules in place it says nothing.
- In plugin mode `link-harness` removes only the skill links in `~/.claude/skills` that point into this harness. Links that belong to another harness (for example a private work repo with its own skills) are kept, so a skill name may appear twice: prefixed (`infra-agent-harness:close-task`) and unprefixed. `link-harness --dry-run` prints what it would change and writes nothing; `bin/doctor` uses it and never writes.
- On WSL the plugin mode does not copy skills into the Windows profile (it would overwrite skills of other harnesses): install the plugin from the Windows side with the same two `claude plugin` commands.
- For development, add your clone instead: `claude plugin marketplace add <path to your clone>` (the plugin loads in place).

### As a Copilot CLI plugin

For a machine with GitHub Copilot CLI and no Claude Code. Tested with Copilot CLI 1.0.129.

```bash
copilot plugin marketplace add Jvictordevops/infra-agent-harness
copilot plugin install infra-agent-harness@infra-agent-harness
```

- Installed before with `copilot plugin install Jvictordevops/infra-agent-harness`? Copilot will stop supporting that way. Run `copilot plugin uninstall infra-agent-harness` first, then the two commands: with both, the guards run twice.

- Copilot loads `hooks/hooks.json` of the plugin: the three guards (`ro-guard`, `block-destructive-platform`, `credential-guard`) run before every shell call, and `credential-guard` also before every view and grep call (the other two only look at commands). `ro` is there to use. Skills are loaded if your Copilot version supports them.
- Copilot has no permission rules, no `strict` sandbox, no session-start notices (`install-check`), no pause notice and no `confidence-nudge`: those layers do not exist there. Details: [docs/guide.md](docs/guide.md#copilot-cli).
- One hook source per tool: with the plugin installed, do not also register the guards in a repo's `.claude/settings.json` or `.github/hooks/`. `bin/doctor` fails when it finds the guards registered twice for the same tool.

### Manual install

Needs `git`, `jq` and `gitleaks`. The commit hook blocks commits when `gitleaks` is missing.

```bash
# 1. Clone the harness (anywhere; the examples use ~/infra-agent-harness)
git clone <this-repo-url> ~/infra-agent-harness

# 2. Prepare your work repo (a separate git repo)
mkdir -p ~/my-work && cd ~/my-work && git init
cp ~/infra-agent-harness/templates/GLOBAL.md GLOBAL.md        # edit the TODO profile
cp ~/infra-agent-harness/templates/root-pointer.md AGENTS.md
cp ~/infra-agent-harness/templates/root-pointer.md CLAUDE.md
mkdir -p contexts work/global

# 3. Configure the harness for this repo
printf 'language=en\nmethod=light\n# modules=evidence,architect-executor\n' > .harness.conf
printf 'evidence/\n.tmp/\n' > .gitignore

# 4. Point git hooks at the harness
git config core.hooksPath ~/infra-agent-harness/bin/hooks

# 5. From the work repo: install skills, this GLOBAL.md and the hooks into ~/.claude and ~/.copilot
~/infra-agent-harness/bin/link-harness

# 6. Check the machine (from the work repo, so it sees its settings)
~/infra-agent-harness/bin/doctor
```

- Then start your first work from the agent: ask for a new project and the `new-project` skill runs `bin/new-work`.
- `link-harness` is idempotent and never removes your own settings. It reads the work repo of the current directory (or `$IAH_REPO`). The `post-merge` and `post-rewrite` hooks re-run it after each pull of the work repo; after pulling the harness, run it yourself.
- Prefer the plugin install above when you use Claude Code; the manual install is the fallback.

## Configuration

| Setting | Where | Values | Default |
|---|---|---|---|
| `language` | `.harness.conf` | `en`, `es` (a `locale/<lang>.sh` file) | `en` |
| `method` | `.harness.conf` | `light`, `full` | `light` |
| `modules` | `.harness.conf` | comma list: `evidence`, `architect-executor` | none |
| `ai_attribution` | `.harness.conf` | `allow`, `block`: with `block` the `commit-msg` hook refuses commits with AI attribution (tool `Co-authored-by` trailers, "Generated with", model names, an agent as author) | `allow` |
| `denylist` | `.harness.conf` | path, relative to the work repo, of your private denylist; `link-harness` links `~/.config/infra-agent-harness/denylist.txt` to it (read by `denylist-scan`) | none |
| `owner` | `.harness.conf` | the name you use in ROADMAP waiting markers (`⇢ <who>`), one token (letters, digits, `-`, `_`); lets tools tell "waiting on me" from "waiting on others" | none |
| `board` | `.harness.conf` | `auto`: the git hooks rebuild the dashboard in the background (`bin/board-auto`) | none |
| `IAH_LANG`, `IAH_METHOD`, `IAH_MODULES`, `IAH_AI_ATTRIBUTION`, `IAH_DENYLIST`, `IAH_OWNER` | environment | same as above; they win over `.harness.conf` (`IAH_DENYLIST` is the path itself) | unset |
| `IAH_REPO` | environment | path of the work repo | the git repo of the current directory |
| `evidence.conf` | `~/.config/infra-agent-harness/` | per-machine keys of the evidence module | see its README |

## Documentation

- [docs/guide.md](docs/guide.md): install, first work, read-only mode, profiles and packs, step by step.
- [docs/threat-model.md](docs/threat-model.md): what each layer stops and what it does not.
- [docs/architecture.md](docs/architecture.md): how the pieces fit, with diagrams and limits.
- [docs/method.md](docs/method.md): the light work method (default).
- [docs/method-full.md](docs/method-full.md): the full method (strict numbering).
- [docs/reference.md](docs/reference.md): every skill, hook, rule pack and command, written from the code.
- [docs/adapt-to-your-company.md](docs/adapt-to-your-company.md): your accounts, clusters and rules, step by step, with a made-up company.
- [docs/tools.md](docs/tools.md): reference: tool notes, read-only executors, hook registration, decision log.
- [docs/add-a-pack.md](docs/add-a-pack.md): add the rules of another cloud or tool, from an example pack.
- [examples/](examples/README.md): a complete made-up work and an example pack, to read or to copy.
- [packs/README.md](packs/README.md): rule packs, credential files, commands that show secrets.
- [modules/evidence/README.md](modules/evidence/README.md): evidence store, archives, secrets backends.
- [modules/architect-executor/README.md](modules/architect-executor/README.md): architect and executor protocol, SSH.

## Status and roadmap

What is described above exists in this repo, with tests under `tests/`, `packs/*/` and `modules/*/tests/`: `tests/run` runs them all and `tests/lint` runs shellcheck. CI (`.github/workflows/ci.yml`) runs both, plus gitleaks and the denylist scan of the tree and the whole history, on every push to `main`, every pull request and every release tag (macOS on release tags). Changes are listed in [CHANGELOG.md](CHANGELOG.md).

Used daily on WSL2 and macOS with Claude Code. Less tested: the two optional modules (their READMEs say which parts) and the `strict` profile on macOS. Not tested on macOS: `claude-fenced`.

Planned, not implemented (do not rely on any of these):

- Read-only mode per work repo instead of per machine.
- An IT managed policy.
- Packs for other clouds (GCP, Azure, on-prem).
- Cloud credentials inside `claude-fenced`.

## Contributing and security

- [CONTRIBUTING.md](CONTRIBUTING.md): set up, tests, rules for a change.
- [SECURITY.md](SECURITY.md): how to report a vulnerability, and what the guards do not stop.

## License

[Apache-2.0](LICENSE).
