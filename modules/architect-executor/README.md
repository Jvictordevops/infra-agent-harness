# architect-executor module

Optional module of infra-agent-harness. It gives one work two roles in two sessions: one session plans, writes briefs and reviews (**architect**), the other does the work and writes a result record and evidence (**executor**). The only channel between them is git. The sessions may run on the same machine or on different ones, with the same tool or different tools; nothing here requires two machines.

Typical use: the executor session has what the architect lacks (VPN, cloud CLI, a cluster, another tool, a different machine) and the architect keeps the plan.

## Enable

```bash
echo 'modules=architect-executor' >> .harness.conf     # or: modules=architect-executor,evidence
<harness>/bin/link-harness                      # links the role skill with the rest
<harness>/bin/doctor                            # architect-executor checks appear once the module is active
```

The `role` skill refuses to work if `architect-executor` is not in `modules=` of the work repo. Do this in the clone each session uses.

The old name `two-machine` still works as an alias; `bin/doctor` warns: "module two-machine was renamed architect-executor: change modules= in .harness.conf".

## One machine, two sessions

**On one machine, give each session its own clone of the work repo.** Two sessions in the same folder see each other's uncommitted changes and `git pull --rebase` fails. A git worktree does not fit: the protocol pulls and pushes one branch, and git does not allow the same branch in two worktrees.

## Roles

- **Roles belong to the session, not the tool.** You say "you are the architect" or "you are the executor of X" and the `role` skill applies. Any tool may take either role on the same work.
- **Machine name:** `$IAH_MACHINE`, else the short hostname. It is information for records ("where it ran"), not a requirement; the harness has no fixed machine names.
- **Who writes what:**

| Role | Writes | Never writes |
|---|---|---|
| Architect | README, ROADMAP, briefs, decision records | evidence of the executor |
| Executor | new records, `evidence/` | README, ROADMAP, committed records |

Records are new files, so the two sessions do not conflict in git.

## Brief and result

- **Brief** = a record by the architect (`RECORD/<date>.brief-<slug>.done.md`, with its task line). Under *Proposal / Result* it opens with the brief sheet, then says what to do, the constraints (read-only, accounts, environments), which evidence to bring back and when it is done. It is the only "prompt in a file" the method allows.
- **Brief sheet** = five short answers the architect writes before any step of the brief: what must be true at the end, whether it is already solved elsewhere, what is taken for granted without checking, which questions are open and who decides them, and how it is tested. No brief is written while a question is open: the architect asks you, or first delegates a read-only brief to find the fact out.
- **Result** = a record by the executor with the same task id, a self-contained *Facts* section (key data written out, not only links) and a confidence line. The architect reviews it against the evidence and the brief sheet and, with your OK, strikes the task.

## Delegated task marker

In the current ROADMAP revision a delegated task is an in-progress item with the executor word and a link to the brief:

```markdown
- **2.3** [~] Inventory of the node groups. Read-only, list sizes and versions. ⇢ executor → [brief](../RECORD/2030-01-02.brief-node-groups.done.md)
```

The word is the vocabulary key `VOC_EXECUTOR` of the repo language (`executor` in `en`, `ejecutor` in `es`). After review the architect strikes the item and removes the marker. The marker may carry an expected date, `⇢ executor (2030-03-14)` (absolute ISO date); it generalizes to any person or team (`⇢ alice`, see `docs/method-full.md` §7.2).

## A delegated task, step by step

1. **Architect session:** "you are the architect of X". The skill checks the module, syncs (`git pull --rebase`), loads the work.
2. "Delegate 2.3": the skill fills in the brief sheet, asks you what is still open, writes the brief, marks the ROADMAP item `[~]` with the executor marker, adds it to README *In progress*, runs `bin/check-work --changed`, commits and pushes. It tells you what to say in the other session.
3. **Executor session:** "you are the executor of X". Same start: check, pull, load. It lists the items with the marker that have no result record yet.
4. The executor reads the brief and runs it inside the constraints. Evidence goes to `evidence/<date>.<slug>/`, filtered, the command next to its result, no secrets.
5. It writes the result record (same task id), runs `bin/check-work --changed`, commits, pulls, pushes. It tells you what to say in the architect session.
6. **Architect session:** "what has the executor done?". It reads the result and the evidence it cites, compares them with the brief sheet, summarizes, proposes, and waits for your OK. With OK it strikes the item; otherwise it writes a new brief that links the previous one.

## Read-only executor

When the brief says read-only (or the cloud role is admin anyway), switch the guard on in the executor session: `bin/ro mode on`. Every access to clouds, clusters or another machine then goes through `bin/ro`, sub-agents included (see `docs/tools.md`).

- `bin/ro aws … --profile P`, `bin/ro kubectl … --context C`: one allow-listed read-only command, no shell inside.
- `bin/ro --host <ssh-alias> <command>`: runs it on another machine over SSH. The command is validated here and **again on the remote machine** with its own copy of `bin/ro` (its own paths and limits). The remote copy is `~/infra-agent-harness/bin/ro` unless `RO_REMOTE_BIN` says otherwise. Keep the remote harness up to date.
- Per-task limits: `RO_PROFILES=…`, `RO_CONTEXTS=…`. The brief names the allowed ones.

An agent does not start another autonomous agent on the remote machine over SSH: you open the executor session there.

## SSH: closed by default

SSH into a machine is only for installing and maintaining the harness and for `bin/ro --host`. Keep it **closed** and open it only when needed:

- keys only (no passwords), no root, only your user, no full-disk access;
- open it when you ask for it, close it when done;
- if the address of the machine changes, update `HostName` of its alias in `~/.ssh/config`.

## Evidence

- **With the `evidence` module** (`modules=architect-executor,evidence`): the work is marked `evidence_store:` by the evidence command's `init`; the `role` skill runs `sync` when a role starts (and the executor again when it finishes) and `archive` when the work closes. See `modules/evidence/README.md`.
- **Without it:** evidence stays where it was made and is **never in git**. The result record must carry the key data in *Facts*, because the architect will not see the files. The executor says so in its reply.

## Checks and tests

- `bin/doctor` with the module active: machine name (informational), `ssh` present, the `two-machine` rename warning, `RO_REMOTE_BIN`, `role` skill linked. No network calls.
