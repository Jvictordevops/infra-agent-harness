# Examples

`work-repo/` is a small work repository for a made-up company, `acme`, with one work in it. Nothing here is real.

Read the example work in this order:

1. [Short card of the context](work-repo/contexts/acme/AGENTS.md): what `acme` runs and its rules.
2. [README of the work](work-repo/work/acme/2026-12-18.staging-backup-not-finishing/README.md): goal, state and next steps. An agent reads this first.
3. [Roadmap](work-repo/work/acme/2026-12-18.staging-backup-not-finishing/ROADMAP/2026-12-18.md): the tasks, one done, one in progress, two to come.
4. [Brief](work-repo/work/acme/2026-12-18.staging-backup-not-finishing/RECORD/2026-12-18.brief-why-backup-stops.done.md): what the architect (the session that plans) asks the executor (the session that does the job) to find out.
5. [Result](work-repo/work/acme/2026-12-18.staging-backup-not-finishing/RECORD/2026-12-18.backup-volume-full-of-old-dumps.done.md): what the executor found, with its [evidence](work-repo/work/acme/2026-12-18.staging-backup-not-finishing/evidence/2026-12-18.backup-job/cmd.txt).
6. [Decision](work-repo/work/acme/2026-12-18.staging-backup-not-finishing/RECORD/2026-12-19.decision-retention-in-job.done.md): the options and the one chosen.

In a real work repository `evidence/` is never committed to git. It is here only because this is an example.

`board-news.json` is a small configuration for the News tab of the board; see `board_news` in the [guide](../docs/guide.md).

`packs/acmectl/` is a made-up rule pack to copy into `packs/`; see [Add a pack](../docs/add-a-pack.md). It is not active here.
