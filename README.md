<p align="center">
  <img src="docs/img/hero.svg" width="100%" alt="infra-agent-harness: let an AI agent work on your real infrastructure, with a safety net">
</p>

<p align="center">
  <a href="https://github.com/Jvictordevops/infra-agent-harness/actions/workflows/ci.yml"><img src="https://github.com/Jvictordevops/infra-agent-harness/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
  <a href="https://github.com/Jvictordevops/infra-agent-harness/releases/latest"><img src="https://img.shields.io/github/v/release/Jvictordevops/infra-agent-harness?color=0d9488" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-0d9488" alt="License: Apache-2.0"></a>
</p>

<p align="center">
  <a href="#start-in-two-minutes"><b>Start</b></a> ·
  <a href="#how-it-works"><b>How it works</b></a> ·
  <a href="#three-ways-to-work"><b>Ways to work</b></a> ·
  <a href="#what-it-protects-and-what-it-doesnt"><b>Limits</b></a> ·
  <a href="#documentation"><b>Docs</b></a>
</p>

You ask Claude Code or Copilot CLI to look at a problem in AWS or Kubernetes. The agent often runs with your own role, and one wrong command is enough. This plugin puts guards in front of it: it can look around, the usual commands that destroy are blocked, and what it finds stays written down.

> Early version (before 1.0). It stops **mistakes**, not an attacker: read [the limits](#what-it-protects-and-what-it-doesnt) before you rely on it.

## How it works

![You ask the agent. Guards check every command before it runs: the ones that only look go through; the ones that destroy, or read a secret, are blocked. Findings and decisions stay in your git repository, and every block in a log](docs/img/how-it-works.svg)

This is what it looks like, with the messages of the guards, shortened, in a made-up session:

![A session: kubectl delete is blocked, reading the AWS credentials file is blocked, a read through ro works, and the agent proposes the fix for the user to run](docs/img/in-action.svg)

## Start in two minutes

You need `git` and `jq`, on Linux, macOS or WSL2.

**Claude Code**

```bash
claude plugin marketplace add Jvictordevops/infra-agent-harness
claude plugin install infra-agent-harness@infra-agent-harness
```

**Copilot CLI**

```bash
copilot plugin marketplace add Jvictordevops/infra-agent-harness
copilot plugin install infra-agent-harness@infra-agent-harness
```

Open a new session: the guards are already on. To see a block, ask the agent to run `terraform destroy -help`, which only prints a help text: it is blocked all the same.

Then follow [the guide](docs/guide.md), about 30 minutes, step by step: it adds the permission rules a plugin cannot bring, your work repository and read-only mode.

## Three ways to work

![You are there: guards on, from the start. Your role can do anything: read-only mode, with ro mode on. Nobody is watching: the fence, which the agent opens for you](docs/img/three-ways.svg)

- **Guards:** nothing to do. The rules of <!-- generated:pack-names -->`aws`, `helm`, `kubernetes`, `terraform`<!-- /generated --> are included, and you can [add your own tools](docs/add-a-pack.md).
- **Read-only mode:** run `ro mode on` once, in a terminal. In AWS you can also give the agent [a session that only reads](docs/guide.md#a-read-only-aws-session-for-the-agent), cut out of yours.
- **The fence:** for code work you leave alone, in Claude Code. The agent opens it, and reviews the result before giving it to you. You [install one program](docs/tools.md) once.

## The work remembers itself

![On Monday the agent writes each finding and decision in the folder of the work. On Thursday another session, or another person, reads it and carries on](docs/img/memory.svg)

- **Say it in your words:** "start a project on…", "let's continue with…", "save progress". A skill does the rest.
- **Plan in one session, do the work in another**, if you want: they talk only through git ([architect and executor](modules/architect-executor/README.md)).
- **See everything on one page:** `bin/board` draws your works by stages, what needs you and what was blocked. A local file: no server, and it sends nothing. If you ask for it, `bin/board-github` also reads your open pull requests and forgotten branches, and `bin/board-news` brings news on your topics, picked from public feeds.

<p align="center">
  <img src="docs/img/board-today.png" width="720" alt="The Today screen of the board, with made-up works of the company acme: the works in four columns (Backlog, Sprint, Development, Done) with the next step of each and whose turn it is, and a line with what is in progress, what waits for others, the open pull requests and the branches without one">
</p>

## What it protects and what it doesn't

| | Stops | Does not stop |
|---|---|---|
| **Guards** | `terraform destroy`, `kubectl delete`, `cat ~/.aws/credentials` | A command that is not on the lists, or the same call hidden in a script |
| **Read-only mode** | Cloud and cluster commands outside `ro` | A tool that is not on its list |
| **The fence** | Writes outside the project, sites not on the list, your cloud credentials | Uploads to an allowed site, such as GitHub |
| **A read-only credential** | Every write in the cloud, whatever runs | Reads of what the role can read |

The last row is the strongest, and you set it up: if you can, give the agent a role that only reads. In Copilot CLI there are fewer layers. Every layer, one by one: [threat model](docs/threat-model.md).

## Documentation

| I want to… | Read |
|---|---|
| Install it and see it work, step by step | [Guide](docs/guide.md) |
| Know exactly what it stops | [Threat model](docs/threat-model.md) |
| See how the pieces fit | [Architecture](docs/architecture.md) |
| Look up a skill, a guard or a command | [Reference](docs/reference.md) |
| Set up read-only access, the profiles or the fence | [Tools](docs/tools.md) |
| Use it with my company's accounts and clusters | [Adapt to your company](docs/adapt-to-your-company.md) |
| Add the rules of another cloud or tool | [Add a pack](docs/add-a-pack.md) |
| Organize work this way | [Method](docs/method.md), or the [full one](docs/method-full.md) |
| See a finished example | [Examples](examples/README.md) |

## Status

Used every day on WSL2 with Claude Code and on macOS with Copilot CLI. Every change passes the tests and a scan for secrets; releases are also tested on macOS. What changed: [CHANGELOG](CHANGELOG.md).

- **Less tested:** the optional modules, and the `strict` profile on macOS. Not ready on macOS: the fence (its rehearsal passes, but in the only try Claude Code did not find its sign-in inside).
- **Planned, not there yet:** read-only mode per repository, packs for GCP and Azure.

[Contributing](CONTRIBUTING.md) · [Report a vulnerability](SECURITY.md) · [Apache-2.0](LICENSE)
