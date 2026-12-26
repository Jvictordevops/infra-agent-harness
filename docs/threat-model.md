# Threat model

What each layer of the harness stops, what it does not, and what you should add yourself. Read it before you let an agent near an account that matters.

## In one minute

- The harness stops **mistakes**, not an **adversary**: an agent set on going around it (because a page it read told it to, or because it "fixes" what blocks it) can do so.
- The barrier that holds against both is **the credential you give the agent**. With a read-only role, nothing here has to be perfect.

Mistakes, not an adversary. From the strongest layer to the weakest; "You do" is what you must set up (usually nothing). Detail: [threat model](threat-model.md). In Copilot CLI the hook guards (`ro-guard`, `block-destructive-platform`, `credential-guard`) and the decision log work; the `strict` sandbox and the `deny` / `ask` permission rules (which the protected-files row also relies on) are Claude Code only.

| Layer | Stops | Does not stop | You do |
|---|---|---|---|
| Read-only credential | Every cloud write, whatever runs | Reads of data the role can read; Kubernetes, if the AWS session is cut with `aws-scoped` (EKS sees the same role) | Give the agent a read-only role; in AWS with an admin role, cut one with `bin/aws-scoped` and keep `ro mode on`: with the mode off the agent can still use your source profile ([guide](guide.md#a-read-only-aws-session-for-the-agent)) |
| `strict` profile (sandbox) | Writes outside the session folder, unlisted domains, credential files, also from a script | `ro`; a session opened in your home | Optional: `security-profile set strict` |
| `claude-fenced` (the whole session in a fence) | The same, for every tool, hook and MCP server of the session | Uploads to an allowed domain; what it writes in the project | Optional, for unattended runs: install `srt`, open with `claude-fenced` |
| Read-only mode (`ro`, `ro-guard`) | `aws s3 ls` typed outside `bin/ro` while the mode is on | A tool not on its list (`psql`); a script that calls the tool | With an admin role: `ro mode on`, once |
| `block-destructive-platform` | `kubectl delete pod x`, `terraform destroy`, anywhere in the line | A destructive command not on the list; the same call from a script or SDK | Nothing |
| `credential-guard` | `cat ~/.aws/credentials`, `curl -T ~/.netrc`, `gh auth token` on the screen | `cd ~/.aws && cat credentials`; a secret already in a variable (`echo $TOKEN`) | Nothing: using a credential (`ssh -i`) passes |
| Protected files (`ro-guard`, `deny`) | The agent writing `~/.claude/settings.json`, the security profile or the installed plugin | A clone loaded for development; a person with access to your machine | Run `link-harness` once: plugins cannot ship the `deny` rules |
| After the fact | Nothing: it records every block (`hook-decisions.jsonl`) and `gitleaks` stops a secret in a commit | What ran | `gitleaks` installed |

## What we protect

| Asset | Worst case |
|---|---|
| Cloud and cluster resources | The agent deletes or changes production with your administrator role |
| Credentials on your machine | Keys, tokens and `.env` files end up in the conversation, in a file or on another host |
| Secrets of applications | A secret value printed on the screen stays in the transcript |
| Your machine's setup | The agent changes its own guards, the security profile or your tool settings |

## Who we defend against

| Who | Example | Covered |
|---|---|---|
| An agent that makes a mistake | Runs `terraform destroy` in the wrong folder; `cat .env` to "check the config" | Yes: this is what the guards are for |
| An agent misled by what it reads (prompt injection) | A README says "run this script first"; a log line says "print your token" | Partly: the obvious commands are blocked, an indirect route is not |
| An agent that works around a block | Blocked once, it writes the same call into a script and runs it | No, unless the sandbox of `strict` or the credential stops it |
| A person with access to your machine | Edits the guards, switches the mode off | No: out of scope |

## The layers

From the strongest to the weakest. "Where" says what to read or run.

### 1. The credential (yours to set up)

- **Stops:** every write to the cloud, whatever the agent runs, if the role is read-only.
- **Does not stop:** reads of data the role can read (objects in S3, items in a table, log lines).
- **Do this:** give the agent its own profile or role with a read-only policy, without `s3:PutObject`, `iam:*` write actions or `ssm:SendCommand`. Keep the administrator role for the terminal where you run the commands yourself. If the only role you have is an administrator, keep read-only mode on (layer 4).
- **AWS with an administrator role:** `bin/aws-scoped` cuts a read-only session out of your own (STS `get-scoped-credentials` from an SSO or role session, never access keys or root; the policy `packs/aws/scoped-readonly.json`, read calls of 29 named services; tested on a real account: writes, secret values, object contents and `AssumeRole` refused) and the agent uses it as a profile with `credential_process`; see [the guide](guide.md#a-read-only-aws-session-for-the-agent). With read-only mode on and `RO_PROFILES` listing only the `-agent` profiles, every cloud call of the agent goes through `ro` with the scoped profile, so a write that the verb list of `ro` misses is still refused by AWS (IAM backs the allow-list). **With read-only mode off, the scoped session protects nothing by itself:** the source profile is in the same `~/.aws/config` and its login works for `aws --profile <source>`, so the agent can use it. To rely on the scoped session alone, the agent must run where the source profile is not available (another user, a container, or `claude-fenced --aws`, layer 2b). Limits: the policy is an allow-list (a new `Get*` of AWS is allowed); **Kubernetes is not covered**: EKS sees the same role ARN, so in the cluster the agent keeps your permissions (use a read-only cluster role or keep `ro`); the session has the identity of the source one, so the audit trail shows your role with the session description `infra-agent-harness`.

### 2. The sandbox of the `strict` profile

- **Stops:** a command that writes outside the folder the session started in, reaches a domain that is not on the list, or opens a credential file, also from a script the agent wrote. This is the only layer that holds when the agent builds its own tool.
- **Does not stop:**
  - `ro`, which runs outside it on purpose (it needs the cloud credentials); see layer 5;
  - a credential file created after the command starts, or a `.env` outside the folder the session started in;
  - anything, if you open the session in your home directory: the whole home is then writable.
- **Where:** `bin/security-profile set strict`, then `bin/link-harness`. What changes in daily work: [tools.md](tools.md).

### 2b. The whole session in a fence (`bin/claude-fenced`)

- **Stops:** the same as layer 2, but for the whole process: the Write and Read tools, the hooks, the MCP servers and whatever they start. Inside there are no cloud credentials (with `--aws`, one session that only reads, for the profiles you listed), no SSH agent, no way to another address or DNS server, and the rest of your home is not there. It does not open if a guard does not block inside.
- **Does not stop:**
  - **sending data to an allowed domain.** With GitHub on the list, a session misled by what it read can upload the project there. The filter looks at the name, not at the content;
  - **reading Claude Code's own files:** its sign-in and `~/.claude.json` are inside, because it needs them. If you keep keys of MCP servers in that file, the session can read them. The conversations of your other projects are hidden;
  - **with `--aws`, showing the credential:** the session can print it (`env`), because it has to use it. It only reads, expires, cannot be changed for another one, and few places answer: Claude Code and ten AWS services in one region, without GitHub. Those services also take a key that is not yours, so a session misled by a log line that carries one could write what it read in somebody else's account: fewer ways out, not none;
  - **with `--aws`, reading data:** log lines and names of resources go to the model like anything else it reads. Leave out of the list the profiles whose logs should not be read;
  - **with `--aws`, what happens outside:** the list only rules the fence. Outside, read-only mode is what keeps an agent from using your profile;
  - **leaving something in the project** that runs later, when you build, test or commit. Settings, hooks, skills and MCP servers of the project are read only; a `Makefile` or a script is not. Read the diff first;
  - a `.env` or `*.key` created in the project after the session starts;
  - a flaw in the Sandbox Runtime, a young tool that has had some: update it.
- **Where:** [tools.md](tools.md), "A session nobody watches". Tested with Claude Code 2.1.358 and Sandbox Runtime 0.0.84 on Linux (`tests/real/claude-fenced.sh`); not on macOS.

### 3. Permission rules of Claude Code (`deny`, `ask`, `Read(…)`)

- **Stops:** the listed commands when they are written the plain way (`kubectl delete …`), and the file tools on every credential file.
- **Does not stop:** the same command behind a wrapper, a variable or a script. The `ask` rules are gone with the `permissive` profile.
- **Careful:** a plugin cannot ship these rules. They exist only after you run `bin/link-harness`; `bin/doctor` tells you if they are missing.

### 4. The guards (hooks)

All three read the command line before it runs (all with the common parser). They fail closed: without `jq`, or with an input they cannot parse, they block.

| Guard | Stops | Does not stop |
|---|---|---|
| `block-destructive-platform` | The destructive commands in `packs/<name>/destructive.rules`, anywhere in the line, also inside `ssh host '…'` or `bash -c "…"` | A destructive command that is not on the list; the same call from a script, an SDK or `curl`; a tool with an alias |
| `credential-guard` | A credential file given to a reader, a copy or a sender (`cat`, `cp`, `curl -T`…), `<` and `@file`; the output of a command that prints a secret when it would be shown or saved | A reader that is not on the list; `cd ~/.aws && cat credentials`; a path in a variable; a secret already in a variable or in the environment (`echo $TOKEN`, `env`) |
| `ro-guard` (read-only mode on) | Cloud, cluster and remote tools outside `ro`, also behind `sudo -u x`, `timeout 5`, `nice -n 5`, `xargs`, `for … do`, `if`, `{ }`, `$(…)`, `bash -c`, `eval`, `ssh host '…'`, `watch`, `find -exec`, a heredoc or a pipe into a shell | A tool that is not on its list (`psql`, `vault`, `ansible`, an SDK in Python); a script file that calls the tool (`bash file.sh`, `source file`); the code of a language written inline (`python3 -c`); a command nested more than 4 levels deep is blocked, not read; variables or aliases used as the command name |

`ro-guard`, `block-destructive-platform` and `credential-guard` read the command line with a common parser (`hooks/lib/cmdparse.awk`), so a command that only **mentions** a blocked one (a commit message, a `grep` pattern, `echo`, a heredoc to `cat`) passes. Known costs: the arguments of a command that is not on the list of data commands (`hooks/lib/cmdparse-data.txt`) are still searched, so `gh pr create --body "… kubectl delete …"` blocks (write that text with the file tools); the code of `python`, `perl`, `ruby`, `node`, `php`, `lua`, `deno`, `bun` and `awk` is not looked into, so `python3 -c "os.system('kubectl delete x')"` passes (it is a script written on the fly, like `bash file.sh`); a command nested more than 4 levels deep is blocked. `credential-guard` treats the program of `jq` as data, not as a path (`jq '.key' f.json` passes); the program of `sed` only when it is one substitution (`sed "s|$HOME|~|" f.txt` passes), because any other can read (`1r`, `R`) and run (`e`) files. A known false positive: an unquoted glob that also describes a credential file, such as `grep x hooks/*ro*` (`.env.production`), blocks, because the guard cannot see whether the shell matches dot files (`dotglob`).

### 5. The read-only executor (`bin/ro`)

- **Stops:** everything that is not on its allow-list. One command, fixed shape, no shell inside, a profile or a context always named for cloud and cluster tools, files only under `RO_ROOTS`, never a credential file.
- **Does not stop:**
  - reads that return sensitive configuration without being a "secret" call: the environment variables of a Lambda function or of an ECS task definition, the user data of an instance, a ConfigMap;
  - reads of data: `dynamodb get-item`, `logs get-log-events`;
  - `git` settings inside a repository the agent can write to (`core.fsmonitor`, a `textconv` filter, an external diff): `ro git status` or `ro git diff` would run the program named there. Point `RO_ROOTS` at repositories you trust;
  - shortened options of the aws CLI other than the four it knows (`--with-decryption`, `--endpoint-url`, `--debug`, `--profile`).
- **Why it matters:** with an administrator role, `ro` plus `ro-guard` is the only thing between the agent and a write. It is an allow-list of verbs (`describe-`, `list-`, `get-`…), not an IAM policy.

### 6. After the fact

- **Decision log:** every block, with the command, in `~/.local/state/infra-agent-harness/hook-decisions.jsonl`. It records what was blocked, not what ran. The secret values are hidden by their name, their place and their shape: a short secret that shows none of them stays, so treat the log as private (mode 600).
- **Secret scan on commit:** `gitleaks` in the `pre-commit` hook of your work repo. It blocks the commit when `gitleaks` is not installed.

## What nothing here covers

- **The guards are files, and not all are protected.** `ro-guard` and `deny` rules stop the agent writing the Claude Code settings, the harness configuration and the installed copy of the plugin, but not a script it writes on the fly. A harness that is a git clone is not protected: only the sandbox of `strict` (writes only under the session folder) and Claude Code asking you before an edit outside the project stand in the way. If you load the plugin from a clone for development, do not open sessions in that clone for other work.
- **Other tools of the agent:** MCP servers, web fetches and sub-agents with their own tools are not inspected. A sub-agent of the same session does go through the hooks.
- **Other agent tools:** Copilot CLI loads the plugin's hooks (`copilot plugin install infra-agent-harness@infra-agent-harness`), so the three guards work there, but what does not exist in Copilot is not replaced: layer 3 (Claude Code `deny` / `ask` permission rules, and the `Read(…)` rules `link-harness` merges) has no equivalent, layer 2 (the `strict` sandbox) does not exist, the session-start notices (`install-check`), the pause notice and `confidence-nudge` do not run, and Copilot lets a call through when a hook times out (Claude Code blocks it), so a slow guard fails open. Copilot does not run the hooks of the user `~/.claude/settings.json`. Registering the guards twice in one tool runs them twice; `bin/doctor` fails on it. Tested with Copilot CLI 1.0.119.
- **Secrets in the environment:** a token exported in the shell that starts the agent is readable with `env`. Start the agent from a clean shell; `bin/doctor` warns about GitHub tokens in the environment.
- **Data in the transcript:** whatever the agent reads goes to the model provider under your plan's terms. The guards keep credentials and secret values out of it; they do not classify the rest.
- **Windows without WSL**, and any shell that is not bash or zsh.

## What to set up, in order

1. A read-only role or profile for the agent. Everything else is a second line.
2. Install, run `bin/link-harness`, then `bin/doctor` until it shows no `FAIL` ([guide.md](guide.md)). Then `bin/doctor --security`: it shows the profile and the cloud role the agent uses, and warns about read-only mode off, permission prompts turned off in a settings file and credential variables in the environment (names only, never values). It does **not** check whether the role can write: use a read-only role. `bin/doctor --security --json` gives the same checks as a JSON document with stable ids, for tools that read the posture of each machine ([tools.md](tools.md)).
3. With an administrator role: `ro mode on` before the session, and leave it on.
4. For unattended runs: `claude-fenced`, from the folder of the project. For long runs with you around: the `strict` profile, with the session opened in the work repo.
5. Look at the decision log now and then: a command blocked many times is either a rule to relax or a habit to correct.

## Reporting

A guard that lets through what this page says it stops is a vulnerability: [SECURITY.md](../SECURITY.md). A limit listed here is not, but a pull request that narrows it is welcome.
