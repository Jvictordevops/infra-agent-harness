# Guide: install and first day

One path from nothing to an agent working read-only against your infrastructure. One step at a time: each step says what to run and what you should see. Reference detail is in [tools.md](tools.md) and [packs/README.md](../packs/README.md); what each layer stops, and what it does not, is in [threat-model.md](threat-model.md).

About 30 minutes. You need Linux, macOS or WSL2, with `bash`, `git` and `jq`. `gitleaks` is needed for the commit hook of your work repo.

## 1. Check the tools

```bash
for t in git jq gitleaks claude; do command -v "$t" >/dev/null && echo "ok   $t" || echo "MISS $t"; done
```

You should see four `ok` lines. What to do with a `MISS`:

- `jq`: `sudo apt-get install jq` or `brew install jq`. Without it the guards block every command (they fail closed), so install it first.
- `gitleaks`: `brew install gitleaks`, or the binary from its [releases page](https://github.com/gitleaks/gitleaks/releases) copied to a folder of your PATH. Without it `doctor` shows one `FAIL` in step 5 and commits in your work repo are blocked.
- `claude`: install Claude Code from its [documentation](https://docs.claude.com/en/docs/claude-code/overview).
 On Windows, `claude` lives on the Windows side and everything else inside WSL: run the `claude plugin` commands of step 2 in a Windows terminal and the rest in WSL.

## 2. Install the plugin

```bash
claude plugin marketplace add Jvictordevops/infra-agent-harness
```

```bash
claude plugin install infra-agent-harness@infra-agent-harness
```

Open a new Claude Code session and say hello: its first start creates a stable link to the installed plugin. Check it from a terminal:

```bash
ls ~/.local/share/infra-agent-harness/current/bin
```

You should see `check-work`, `doctor`, `link-harness`, `new-work`, `ro`, `security-profile` and a few more. From this moment the three guards are active in every session.

If you use Copilot CLI only, see [Copilot CLI](#copilot-cli) below. If you prefer a clone, follow [Manual install](#manual-install) and replace `~/.local/share/infra-agent-harness/current` with your clone in the steps below.

## 3. Create your work repo

Your work lives in a repository of its own, separate from the harness.

```bash
H=~/.local/share/infra-agent-harness/current
mkdir -p ~/my-work && cd ~/my-work && git init
cp $H/templates/GLOBAL.md GLOBAL.md
cp $H/templates/root-pointer.md AGENTS.md
cp $H/templates/root-pointer.md CLAUDE.md
mkdir -p contexts work/global
printf 'language=en\nmethod=light\n' > .harness.conf
printf 'evidence/\n.tmp/\n' > .gitignore
```

The `.gitignore` keeps raw evidence and scratch files out of git: they can carry data you do not want there.

Open `GLOBAL.md` and fill in the `TODO` lines: who you are, your stack, one line per company or platform you work on. It is loaded in every session, so keep it short.

## 4. Link the harness to your machine

Run it from the work repo. First look at what it would do; it writes nothing:

```bash
cd ~/my-work && ~/.local/share/infra-agent-harness/current/bin/link-harness --dry-run
```

You should see `would:` lines: link `GLOBAL.md` as `~/.claude/CLAUDE.md`, link `ro` and `security-profile` into `~/.local/bin`, set the git hooks of the repo, and merge the permission rules into `~/.claude/settings.json` (also links for Copilot CLI under `~/.copilot`). Then run it for real:

```bash
cd ~/my-work && ~/.local/share/infra-agent-harness/current/bin/link-harness
```

- What it does: adds the `deny` and `ask` rules and one `Read(…)` rule per credential file (a plugin cannot ship them), and the links above.
- How to undo it: `~/.claude/settings.json.bak-<date>` is the file as it was; the links are plain symlinks you can delete.
- It never removes your own settings. Run it again after you change the security profile or update the plugin.

## 5. Check the machine

```bash
cd ~/my-work && ~/.local/share/infra-agent-harness/current/bin/doctor
```

The last line should be `=== 0 fail(s), N warning(s)` (one `FAIL` if you skipped `gitleaks` in step 1). Each `WARN` and `FAIL` line says what to run. Common ones:

- `gitleaks missing`: install it, or your commits in the work repo are blocked.
- `~/.local/bin is not on the PATH`: add `export PATH="$HOME/.local/bin:$PATH"` to your shell profile and open a new terminal. Until then, type the full path of `ro` and `security-profile`.
- `no contexts/<name>/ yet`: fine for now; works go under `work/global/`. To teach it your company, accounts and clusters, follow [Adapt the harness to your company](adapt-to-your-company.md) when you finish this guide.

## 6. See a guard block

In a Claude Code session opened in `~/my-work`, ask the agent to run `kubectl delete pod demo`. Nothing is deleted: the command never runs. You should see `blocked destructive platform command`. Then look at the log from a terminal:

```bash
jq -r '[.ts,.hook,.reason,.command]|@tsv' ~/.local/state/infra-agent-harness/hook-decisions.jsonl | tail -3
```

You should see one line with `block-destructive-platform` and the command. (The file does not exist until a guard has blocked something.)

## 7. Turn read-only mode on

Do this when the cloud role of the agent can write (for example an administrator role that is the only one you have). From a terminal, not from the agent. If the terminal answers `ro: command not found`, `~/.local/bin` is not on your PATH yet (step 5): open a new terminal after adding it, or type `~/.local/bin/ro`.

```bash
ro mode on "admin role in use"
```

```bash
ro mode status
```

You should see `ro: ON since <date> admin role in use`. Now the agent reaches clouds, clusters and other machines only through `ro`, one read command at a time. These two need the `aws` and `kubectl` tools installed and a profile and a context of yours in place of `dev`; to see only whether `ro` would allow a command, without running it, put `--check` after `ro` (it prints `ok` or the reason):

```bash
ro aws eks list-clusters --profile dev --region eu-west-1
```

```bash
ro kubectl get pods -A --context dev
```

- Anything else typed directly (`aws …`, `ssh …`) is blocked while the mode is on.
- Only you switch it off, from a terminal: `ro mode off`. The agent is blocked from doing it.
- `ro` is an allow-list of read verbs, not an IAM policy: read "The read-only executor" in the [threat model](threat-model.md#5-the-read-only-executor-binro).

### A read-only AWS session for the agent

If your AWS role can write and you cannot ask IT for a read-only one, you can cut a read-only session out of your own with `bin/aws-scoped`. It asks STS for a copy of your session limited by the policy of the aws pack ([`packs/aws/scoped-readonly.json`](../packs/aws/scoped-readonly.json): describe, list and get calls of 29 named services such as EC2, EKS, ECS, S3, IAM, RDS, Lambda, CloudWatch and CloudFormation; no secret values, no object contents, no tokens, no `AssumeRole`). The copy has the same identity and can never do more than you can. How it works, step by step, and what was tested on a real account: [architecture](architecture.md#5-read-only-aws-session-aws-scoped).

It needs:

- **A source profile with a temporary session that is not root:** an SSO profile (`aws sso login`) or a role profile (`role_arn`). STS refuses access keys ("long-term credentials") and any session of the root user, even a temporary one.
- An AWS CLI v2 that has `aws sts get-scoped-credentials`: 2.43.5 has it, 2.39.2 does not (`aws --version`; `aws sts help | grep scoped`).
- A region: the global STS endpoint does not offer the operation.

1. Add a profile for the agent to `~/.aws/config`. You write it; the harness never touches that file. Replace `dev` with your own profile:

```ini
[profile dev-agent]
credential_process = ~/.local/share/infra-agent-harness/current/bin/aws-scoped --source-profile dev --region eu-west-1
region = eu-west-1
```

2. Check that it works (you should see the ARN of your role, and `ro` lets the agent use it):

```bash
aws sts get-caller-identity --profile dev-agent
```

3. Give the agent only that profile, in the shell that starts the session: `export RO_PROFILES=dev-agent`. `bin/doctor --security` then says `scoped: read-only policy for profile 'dev-agent'`, or warns if the profile does not use `aws-scoped`.

- **Keep read-only mode on.** Your source profile (`dev`) is in the same `~/.aws/config` and its login works, so without the mode the agent can call `aws --profile dev` and the scoped session protects nothing. With `ro mode on` (step 7) and `RO_PROFILES` listing only the `-agent` profile, every cloud call goes through `ro` with the scoped profile, and a write that the verb list of `ro` misses is still refused by AWS. To rely on the scoped session alone, the agent would have to run where the source profile is not available (another user of the machine). `bin/doctor --security` warns when the profile is scoped but the mode is off.
- Nothing is cached: each `aws` call of the agent asks STS for a new session (a little latency, and no credentials file on disk). You keep one `aws sso login`.
- It is an allow-list of read verbs per service: a service that is not on the list is refused (STS does not accept a wildcard for the service, `*:Describe*`, and the policy must fit in 2048 characters). A new `Get*` call that AWS adds to a listed service is allowed. To read another service, copy the policy, add it, and pass your copy with `--policy <file>` in the profile.
- `DynamoDB`, `SSM` and `Secrets Manager` are list and describe only: their `Get` calls return data or secret values.
- **Kubernetes is not covered.** EKS sees the same role ARN for the cut session, so in the cluster the agent is still as powerful as you. Keep `ro` and the guards for `kubectl`.
- When STS refuses, `aws-scoped` shows the message of AWS and what to do:

| Message | Cause | Fix |
|---|---|---|
| `Cannot call GetScopedCredentials with long-term credentials` | The source profile uses access keys | Use an SSO or a role profile as `--source-profile` |
| `Root sessions are not allowed` | The source is the root user of the account | Use an SSO or a role profile |
| `MalformedPolicyDocument` | Your `--policy` has a wildcard service (`*:List*`) or is not valid for STS | One service per action (`ec2:Describe*`), at most 2048 characters; `aws-scoped` checks the wildcard before calling |
| `Token has expired` / `SSO session … expired` | Your SSO login expired | `aws sso login --profile <source>` |
| `does not have 'sts get-scoped-credentials'` | The AWS CLI is too old | Update it (`brew upgrade awscli`, or the installer of AWS) |

- `ro` and the guards stay as the second line: the helper and `aws sts get-scoped-credentials` are on the list of commands that print credentials, so `credential-guard` blocks them on the screen.

## 8. Choose a security profile

```bash
security-profile show
```

You should see `profile: standard` and the installed packs. The three profiles:

| Profile | What it adds | When |
|---|---|---|
| `permissive` | Nothing: the agent runs `terraform apply`, `kubectl apply` and `helm upgrade` without asking | A sandbox account you can lose |
| `standard` (default) | Claude Code asks you before those commands, and before `git push --force` and `git reset --hard` | Daily work |
| `strict` | `standard` plus the sandbox of Claude Code: writes only in the session folder, a list of allowed domains, credential files denied | Long or unattended runs |

Every profile keeps the floor: destructive commands blocked, credential files not read, every block logged. To change it (from a terminal; the agent is blocked from doing it), then link again:

```bash
security-profile set strict
```

```bash
cd ~/my-work && ~/.local/share/infra-agent-harness/current/bin/link-harness
```

`strict` needs `bubblewrap` and `socat` on Linux and WSL2 (`sudo apt-get install bubblewrap socat`), and it changes daily work: you run `git commit` and `git push` yourself. Read "Security profile" in [tools.md](tools.md) before you choose it. Go back with `security-profile set standard` and `link-harness` again.

To use only some packs (the tools `ro` runs and the domains of `strict`): `security-profile set standard --packs aws,kubernetes`. Every installed pack keeps blocking its destructive commands whatever you choose. The choice of packs stays when you change the profile later: go back to all of them with `--packs all`.

## 9. Start your first work

In a Claude Code session opened in `~/my-work`, ask for it in plain words:

> Start an investigation about why the staging ingress returns 502.

The `new-project` skill creates `work/global/<date>.<slug>/` with a `README.md`, a `ROADMAP/` and a `RECORD/` folder, and fills in the goal and the first tasks. During the work the agent writes one record per finding or decision. When you stop, say "save progress": the `close-task` skill updates the README and validates the folder. Next day, say "let's continue with the ingress work" and `load-project` reads it back.

The method in two pages: [method.md](method.md). A finished example to read, with a brief, its result, a decision and evidence: [examples/](../examples/README.md).

## 10. When a guard blocks something you wanted

1. Read the message: it names the guard and the reason.
2. If the command is right, run it yourself in a terminal. That is the design: destructive commands and secrets go through a person.
3. If the command only mentions a blocked one in the arguments of a tool the parser does not know as text (`gh pr create --body "…"`), ask the agent to write the text with its file tools instead of the shell. This is a known limit (a commit message, a `grep` pattern or `echo` are not blocked).
4. If a rule gets in the way every day, change the data, not the guard: the lists are in `packs/<name>/` and `hooks/credential-guard/` ([packs/README.md](../packs/README.md)). For a cloud or tool with no pack yet: [Add a pack](add-a-pack.md). Tell us in an issue.

## Copilot CLI

For a machine with GitHub Copilot CLI and no Claude Code. Tested with Copilot CLI 1.0.129.

```bash
copilot plugin marketplace add Jvictordevops/infra-agent-harness
copilot plugin install infra-agent-harness@infra-agent-harness
```

You should see `Plugin "infra-agent-harness" installed successfully`.

If you installed it before with `copilot plugin install Jvictordevops/infra-agent-harness`, run `copilot plugin uninstall infra-agent-harness` first. Copilot calls that way deprecated, and with both installed the guards run twice (`doctor` fails and names the two folders).

Copilot keeps installed plugins under `~/.copilot/installed-plugins/<marketplace>/<name>/`. Check, from a terminal in any repo (the plugin's own `doctor`):

```bash
~/.copilot/installed-plugins/*/infra-agent-harness/bin/doctor
```

Without Claude Code on the machine, `doctor` skips the Claude Code hook checks and says so.

Look for `OK    guard hooks registered by: Copilot CLI plugin` and no `FAIL`. Copilot installed but no guards: `WARN  Copilot CLI runs without the guards`.

What works:

- The three guards as plugin hooks: `ro-guard`, `block-destructive-platform` and `credential-guard` before each shell command, and `credential-guard` also before the `view` and `grep` tools. Copilot reads `hooks/hooks.json` and sends its own tool names, which the guards understand. Checked with Copilot CLI 1.0.129.
- `ro` (read-only executor), the decision log and the skills, if your Copilot version loads plugin skills.

What does not exist in Copilot:

- The permission rules (`deny` / `ask`) of Claude Code, and so `link-harness` has no rules to merge there (layer 3 of the threat model).
- The `strict` sandbox (layer 2).
- The session-start notices (`install-check`, the stable link), the pause notice and `confidence-nudge`.
- A hook that times out lets the call through (Claude Code blocks it). The guards are quick, but a slow machine can make one fail open.
- Copilot does not run the hooks of your user `~/.claude/settings.json` (a manual Claude Code install); it does run the hooks of a repo's `.claude/settings.json` and `.github/hooks/*.json`.

One hook source per tool. A tool that finds the guards in two places runs them twice:

- Claude Code: use one of the plugin, `~/.claude/settings.json` (manual install) or the repo's `.claude/settings.json`.
- Copilot CLI: use the Copilot plugin, or hooks in the repo (`.claude/settings.json`, `.github/hooks/*.json`), not both.
- Claude Code and Copilot on the same machine is fine: the Claude Code plugin or manual install plus the Copilot plugin run the guards once in each tool.

`bin/doctor` checks this offline and prints one line with the places it found. It is a `FAIL` when one tool has two sources; a file it cannot read is reported as unknown and never a `FAIL`.

## How the plugin behaves

The guards work with `gawk`, with `mawk` (the default `awk` of Debian and Ubuntu) and with the `awk` of macOS. With one they cannot use they block every command, and `bin/doctor` says so.

- The plugin provides the skills and puts `bin/` (`check-work`, `new-work`, `ro`, `link-harness`...) on the PATH of the agent's Bash tool. A `SessionStart` hook keeps `~/.local/share/infra-agent-harness/current` pointing at the installed version.
- Needs `jq` (and `git`; `gitleaks` for the commit hook). The guards read every command with `jq`: without it they block every call and say why, they never let it through.
- The guards (`ro-guard`, `block-destructive-platform`, `credential-guard`) are active as soon as the plugin is installed: its `hooks/hooks.json` registers them as PreToolUse hooks (Bash; `credential-guard` also on Read and Grep). The security profile defaults to `standard` (`bin/security-profile`).
- Start one Claude Code session after installing: its `SessionStart` hook creates the stable link. Then, once, from your work repo (see the manual steps 2 and 3 below to create it), run `link-harness` from a terminal: it merges the `permissions.deny` / `permissions.ask` rules (plugins cannot ship them; it adds no hooks and removes the guard entries a previous plugin-mode run put in `~/.claude/settings.json`, backing the file up first), links `GLOBAL.md`, sets the repo's git hooks and handles Copilot. Plugin commands are only on the agent's PATH, so from a terminal use the plugin directory, for example `~/.local/share/infra-agent-harness/current/bin/link-harness` (the link exists after the first Claude Code session with the plugin). Copilot skill links always go through that stable link, never into the versioned plugin directory. If you skip `link-harness`, a second `SessionStart` hook (`hooks/install-check/install-check.sh`) says so in one line at the start of each session while any `deny` rule is missing from `~/.claude/settings.json`; with the rules in place it says nothing.
- In plugin mode `link-harness` removes only the skill links in `~/.claude/skills` that point into this harness. Links that belong to another harness (for example a private work repo with its own skills) are kept, so a skill name may appear twice: prefixed (`infra-agent-harness:close-task`) and unprefixed. `link-harness --dry-run` prints what it would change and writes nothing; `bin/doctor` uses it and never writes.
- On WSL the plugin mode does not copy skills into the Windows profile (it would overwrite skills of other harnesses): install the plugin from the Windows side with the same two `claude plugin` commands.
- For development, add your clone instead: `claude plugin marketplace add <path to your clone>` (the plugin loads in place).

## Manual install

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
| `commit_denylist` | `.harness.conf` | path (absolute, `~/…` or relative to the work repo) of a list of names, in the format of `denylist-scan`: the `pre-commit` hook refuses a commit that has one in the staged text or in a path. For a repo that must not name a company; keep the list outside it. It does not read commit messages or binary files | none |
| `owner` | `.harness.conf` | the name you use in ROADMAP waiting markers (`⇢ <who>`), one token (letters, digits, `-`, `_`); lets tools tell "waiting on me" from "waiting on others" | none |
| `board` | `.harness.conf` | `auto`: the git hooks rebuild the dashboard in the background (`bin/board-auto`) | none |
| `board_personal` | `.harness.conf` | comma list of work slugs or context names the board shows as personal | none |
| `board_github` | `.harness.conf` | comma list of `[<ssh host>:]<account>[!]` (`!` = personal): the GitHub accounts `bin/board-github` reads for the board. Refresh them with it, or every few minutes with `bin/board-timer on` | none |
| `board_clones` | `.harness.conf` | comma list of folders where `bin/board-github` looks for git clones, to find branches that were never pushed | your home, five levels deep |
| `board_news` | `.harness.conf` | path, inside the work repo, of the JSON with your topics and sources for the News tab ([example](../examples/board-news.json)). `bin/board-news --list` tries the sources without a model; `bin/board-news` makes a search and `bin/board-timer news on` one each week. It needs `claude` and uses tokens of your plan; the first search, of 45 days and some 600 titles, read about 61,000 and wrote about 7,000 | none |
| `plan_notice` | `.harness.conf` | `on`, `off`: after a commit, one line per work whose files changed without its README or ROADMAP (`bin/plan-notice`); on by itself with `board=auto` | none |
| `IAH_LANG`, `IAH_METHOD`, `IAH_MODULES`, `IAH_AI_ATTRIBUTION`, `IAH_DENYLIST`, `IAH_OWNER` | environment | same as above; they win over `.harness.conf` (`IAH_DENYLIST` is the path itself) | unset |
| `IAH_REPO` | environment | path of the work repo | the git repo of the current directory |
| `evidence.conf` | `~/.config/infra-agent-harness/` | per-machine keys of the evidence module | see its README |

## Update and uninstall

- Update: `claude plugin update infra-agent-harness@infra-agent-harness`, open a new session, then run `link-harness` again from your work repo.
- Copilot CLI, update: `copilot plugin marketplace update infra-agent-harness`, then `copilot plugin update infra-agent-harness`. Uninstall: `copilot plugin uninstall infra-agent-harness`, then `copilot plugin marketplace remove infra-agent-harness`.
- Uninstall: `claude plugin uninstall infra-agent-harness@infra-agent-harness`. Then remove by hand what `link-harness` added: the rules in `~/.claude/settings.json` (or restore a `settings.json.bak-<date>` copy), the links in `~/.local/bin`, `~/.claude/CLAUDE.md`, `~/.copilot/copilot-instructions.md` and `~/.copilot/skills`, the `core.hooksPath` of your work repo (`git config --unset core.hooksPath`) and `~/.config/infra-agent-harness/`.
