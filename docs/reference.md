# Reference

Every skill, hook, rule pack and command of the harness. Back to the [README](../README.md).

The tables come from the code (`.github/scripts/generate-docs`) and the CI fails when they fall behind it: to change a text, change it in the file that each row links to.

## Skills

<!-- generated:skills -->
| Skill | What it is for |
|---|---|
| [`close-task`](../skills/close-task/SKILL.md) | Use when the user wants to save or close a session: "save progress", "let's wrap up", "note this down", "document what we did", end of session. Persists progress, findings and decisions to the work README and RECORD/ (or the context knowledge base) and validates with check-work. Micro mode (default) or --full (Claude Code only). |
| [`digest`](../skills/digest/SKILL.md) | Summarise long outputs (logs, plans, diffs) in under 500 tokens with a small-model sub-agent. Use when an output is over ~1000 lines or you want an executive summary before digging in. |
| [`fenced-task`](../skills/fenced-task/SKILL.md) | Run a piece of code work inside a fence (claude-fenced), without anybody watching, and review what it leaves. Use before you start or delegate (to a sub-agent or another session) a piece that meets all three: it writes or tests code in one project; it needs no cloud, cluster or other machine while it is done; and it needs no answer from the user half way. A commit, push or PR at the end does not count against it: you do that outside, after the review. Above all when it runs code of others or reads the web. Also when the user says "leave it working", "do it on your own while I am out", "run it in the fence" (also in Spanish: "dejalo trabajando", "hazlo solo mientras no estoy", "lanzalo en la valla"). Not for a quick edit, a question, or infrastructure work. |
| [`init-context`](../skills/init-context/SKILL.md) | Use FIRST when working on the infrastructure of one context (a company, client, team or platform with its own contexts/&lt;name>/ folder). Loads its card, standards and conventions before any Terraform review, Kubernetes work or architecture design. |
| [`load-project`](../skills/load-project/SKILL.md) | Use when the user resumes or names a work: "load project X", "let's continue with X", "back to X", "how was X going?". Loads the work README, LESSONS.md and the current ROADMAP revision. |
| [`new-project`](../skills/new-project/SKILL.md) | Use when the user starts a new work: "start a project / troubleshooting / investigation / poc on X", "open a new work", "new incident". Creates work/&lt;context>/&lt;date>.&lt;slug>/ with new-work and fills Goal, Objectives, Constraints and the first tasks. |
| [`parallel-audit`](../skills/parallel-audit/SKILL.md) | Audit IaC across several repositories or contexts in parallel with small-model sub-agents. Cuts tokens roughly 40-55% against a sequential pass. Use to audit Terraform, Kubernetes or security policies in several repositories at once. |
| [`parallel-review`](../skills/parallel-review/SKILL.md) | Review PRs or large changes in parallel, by directory or module, with small-model sub-agents. Use when a PR touches several independent areas (Terraform + Helm + CI) or the diff is over 500 lines. |
| [`release-docs`](../skills/release-docs/SKILL.md) | Use when preparing a release, or when the CI says the documentation is not reviewed for a version: "release docs", "prepare the documentation of the release", "review the docs for 0.7.0" (also in Spanish: "prepara la documentacion de la release"). Compares README and docs/ with what changed since the last release tag, fixes what is no longer true and records the reviewed version. |
| [`role`](../skills/role/SKILL.md) | Use when the user assigns a role between two sessions (architect and executor): "you are the architect", "you are the executor of X", "act as executor", "now you are the architect", "what has the executor done?", "what is delegated?", "delegate N.M" (also in Spanish: "eres el arquitecto", "eres el ejecutor de X", "que ha hecho el ejecutor", "delega la N.M"). Applies the architect/executor protocol of the architect-executor module: sync, delegate, execute, review, close. |
| [`troubleshoot`](../skills/troubleshoot/SKILL.md) | Hypothesis-first troubleshooting protocol with a mandatory confidence gate. Use for any infrastructure diagnosis: Kubernetes, EKS, Terraform, GitOps, AWS. |
<!-- /generated -->

## Hooks

What the plugin registers (`hooks/hooks.json`). "Only for" is the tool of Claude Code, or the kind of session start, that makes the hook run.

<!-- generated:hooks -->
| Hook | Event | Only for | What it does |
|---|---|---|---|
| [`stable-link`](../hooks/stable-link/stable-link.sh) | `SessionStart` | always | Keeps ~/.local/share/infra-agent-harness/current pointing at the installed plugin directory ($CLAUDE_PLUGIN_ROOT, which changes on every update), so that git's core.hooksPath can use a path that survives updates. |
| [`install-check`](../hooks/install-check/install-check.sh) | `SessionStart` | `startup` | Says when the deny rules that link-harness merges are missing from ~/.claude/settings.json. |
| [`pause-notice`](../hooks/pause-notice/pause-notice.sh) | `SessionStart` | `resume` | UserPromptSubmit, and SessionStart when resuming (plugin). |
| [`pause-notice`](../hooks/pause-notice/pause-notice.sh) | `UserPromptSubmit` | always | UserPromptSubmit, and SessionStart when resuming (plugin). |
| [`ro-guard`](../hooks/ro-guard/ro-guard.sh) | `PreToolUse` | `Bash` | In read-only mode (bin/ro mode on) clouds, clusters and other machines are reached only through bin/ro: blocks aws/kubectl/helm/terraform/ssh… (core + packs) outside it, and switching the mode off (only the user does it, from a terminal). |
| [`block-destructive-platform`](../hooks/block-destructive-platform/block-destructive-platform.sh) | `PreToolUse` | `Bash` | Blocks destructive platform commands. |
| [`credential-guard`](../hooks/credential-guard/credential-guard.sh) | `PreToolUse` | `Bash`, `Read`, `Grep` | Agents use credentials but never read, copy or send them, in every profile and mode. |
<!-- /generated -->

## Rule packs

What each file of a pack does, and which reads `bin/ro` allows: [packs/README.md](../packs/README.md).

<!-- generated:packs -->
| Pack | Tools | Rules that block a destructive command | Reads through `bin/ro` |
|---|---|---|---|
| [`aws`](../packs/aws) | `aws` | `aws-delete-terminate-stop`, `aws-s3-rb-rm`, `aws-s3-sync-delete` | yes |
| [`helm`](../packs/helm) | `helm`, `helmfile` | `helm-uninstall`, `helm-rollback`, `helmfile-apply-destroy` | yes |
| [`kubernetes`](../packs/kubernetes) | `kubectl`, `eksctl`, `argocd`, `flux`, `k9s`, `kubectx`, `kubens` | `kubectl-delete-drain-cordon`, `kubectl-scale-to-zero`, `kubectl-rollout-undo`, `kubectl-replace-force`, `eksctl-delete`, `argocd-delete`, `flux-delete-uninstall` | yes |
| [`terraform`](../packs/terraform) | `terraform`, `tofu`, `terragrunt` | `terraform-destroy-import`, `terraform-apply-destroy`, `terraform-state-write`, `terraform-workspace-delete` | no |
<!-- /generated -->

## Commands

In `bin/`. The options are in the header of each file.

<!-- generated:commands -->
| Command | What it does |
|---|---|
| [`aws-scoped`](../bin/aws-scoped) | credential_process helper: a read-only AWS session for the agent, cut from your own session. |
| [`board`](../bin/board) | Read-only dashboard of the works repository: one static HTML page (default) or its JSON data (--json). |
| [`board-auto`](../bin/board-auto) | Rebuild the dashboard in the background after the works repo changes. |
| [`board-github`](../bin/board-github) | Read from GitHub the owner's open pull requests and the branches without one, for the board. |
| [`board-news`](../bin/board-news) | Look for news on your own topics, for the News tab of the board: public feeds, read by a model without tools. |
| [`board-timer`](../bin/board-timer) | Refresh the dashboard every few minutes, also when nobody commits. |
| [`check-work`](../bin/check-work) | Validate work folders (work/&lt;context>/&lt;YYYY-MM-DD.slug>/) against the standard. |
| [`claude-fenced`](../bin/claude-fenced) | Open Claude Code inside a fence (Anthropic's Sandbox Runtime, 'srt'), for a session that nobody watches: it writes only in the project, your home is hidden and only the listed domains answer. |
| [`denylist-scan`](../bin/denylist-scan) | Fail if tracked files contain anything that identifies a real company or person. |
| [`doctor`](../bin/doctor) | Check the setup of this machine for the harness. |
| [`link-harness`](../bin/link-harness) | Install the harness for the agent tools of this machine. |
| [`new-work`](../bin/new-work) | Create a new work folder: work/&lt;context>/&lt;YYYY-MM-DD.slug>/ with README, ROADMAP, RECORD/, evidence/. |
| [`plan-notice`](../bin/plan-notice) | Remind that the plan of a work was not touched by the commit just made. |
| [`posture`](../bin/posture) | The security summary of this machine, one small JSON file the board shows next to the other machines'. |
| [`render-template`](../bin/render-template) | Print a template from templates/ in the record language of a repository. |
| [`ro`](../bin/ro) | Read-only executor (docs/tools.md): runs ONE allow-listed read-only command, here or on another machine over SSH, for executors and their sub-agents. |
| [`security-profile`](../bin/security-profile) | Show or set the security profile of this machine and the packs it uses. |
<!-- /generated -->
