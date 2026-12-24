---
id: 2026-12-18.staging-backup-not-finishing
type: inc
type_history: [inc@2026-12-18]
company: acme
status: active
tickets: []
repos: []
updated: 2026-12-19
---
> **Rules:** this README is the only rewritable doc (besides `training/` units, if any); nothing else in the work root except `LESSONS.md`.
> `RECORD/` is append-only (`YYYY-MM-DD.<slug>.<WIP|done>.md`); plan lives in `ROADMAP/<date>.md`; raw data in `evidence/`, scratch in `.tmp/`.
> Method: `docs/method.md` of the harness (`method-full.md` with `method=full`) · ids: objectives `N` · tasks `N.M`/`N.M.K` with their short name · validate with `bin/check-work`.

# Staging database backup stops finishing

## Goal

The nightly backup of the `orders` database in `staging` finishes every night again, and old copies no longer fill its disk.

## Objectives

| Id | Objective | Done when |
|---|---|---|
| **1** | Know why the backup stops | **1.1** output from the cluster shows the cause |
| **2** | Fix it | **2.2** one backup run by hand completes |
| **3** | Prove that it holds | **3.1** three nights in a row complete |

## Status

Cause found (the backup disk is full). The fix is written and waits for Alice to apply it.

## In progress

- **2.1** [~] Keep only recent copies. Waiting for Alice to review and apply the change.

## Next steps

From [ROADMAP/2026-12-18.md](ROADMAP/2026-12-18.md):

- **2.1** Keep only recent copies
- **2.2** Run one backup by hand
- **3.1** Watch three nights

## Constraints

- Agents only read the cluster, through `ro`. Alice applies changes, deletes files and runs jobs.
- Do not read Secrets.

## Map

| File | What |
|---|---|
| [ROADMAP/2026-12-18.md](ROADMAP/2026-12-18.md) | Current roadmap revision |
| [Brief](RECORD/2026-12-18.brief-why-backup-stops.done.md) | What the executor was asked to find |
| [Result](RECORD/2026-12-18.backup-volume-full-of-old-dumps.done.md) | The disk is full of old copies |
| [Decision](RECORD/2026-12-19.decision-retention-in-job.done.md) | Delete old copies inside the job |

## Symptom

The `orders-db-backup` job has not completed since the night of 16 December. The last good copy is from 15 December.

## Hypotheses

| Hypothesis | State (open/discarded/confirmed) | Record |
|---|---|---|
| The backup disk is full | confirmed | [Result](RECORD/2026-12-18.backup-volume-full-of-old-dumps.done.md) |
| The database cannot be reached | discarded | [Result](RECORD/2026-12-18.backup-volume-full-of-old-dumps.done.md) |
| The job runs out of memory | discarded | [Result](RECORD/2026-12-18.backup-volume-full-of-old-dumps.done.md) |

## Root cause

The job writes a new copy (a "dump") every night on a 10 GiB disk and never deletes any. The disk is full. Confidence: high
