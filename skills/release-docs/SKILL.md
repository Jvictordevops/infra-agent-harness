---
name: release-docs
description: "Use when preparing a release, or when the CI says the documentation is not reviewed for a version: \"release docs\", \"prepare the documentation of the release\", \"review the docs for 0.7.0\" (also in Spanish: \"prepara la documentacion de la release\"). Compares README and docs/ with what changed since the last release tag, fixes what is no longer true and records the reviewed version. Usage: /release-docs [version]"
argument-hint: "[version]"
---

Works on the git repository of the current directory. It edits documentation only: a mistake in the code is reported, not fixed here.

## 1. What changed

1. **Version**: from `$ARGUMENTS`; if empty, the one the repository is about to release (`version` in its manifest, for example `.claude-plugin/plugin.json` or `package.json`). If that version already has a tag, ask which one comes next.
2. **Last release**: `git describe --tags --abbrev=0 --match 'v*'`. No tag: the whole history counts.
3. **Read** the `[Unreleased]` section of `CHANGELOG.md` (or the section of the version, if it is already closed) and `git diff --stat <last tag>..HEAD`. Then read the diff itself, folder by folder, leaving tests out. The diff rules: the CHANGELOG may lack something.
4. Write a list of the changes a reader would notice: a new or removed command, option, file, default, message, requirement or limit.

## 2. Compare

1. If the repository writes parts of its documentation with a script (search for `generated:` marks and read its CONTRIBUTING file), run it first and never edit those parts by hand.
2. Take each `.md` file for people: README, CONTRIBUTING, SECURITY, `docs/`, and the README of each module or package. Leave out the CHANGELOG, licenses, templates and past records.
3. For each file, check against the code, not from memory:
   - every item of the list of step 1 that belongs there is explained;
   - every command, option, path, default and message it quotes exists as written: run the ones that only read, search for the rest;
   - no version, date, count or "not yet" that is no longer true;
   - nothing that was removed is still described.
4. Fix what is wrong with the smallest change, in the style of the file. Do not rewrite what is still true.

## 3. Close

1. Entries missing from the CHANGELOG: add them.
2. If the repository has a `docs/REVIEWED` file, write the version in it (only the number, one line). Write it last: it says that step 2 is finished, so never write it to make the CI pass.
3. Run the documentation checks of the repository, if it has them.
4. Report as a table: file, what was not true, what says so in the code. Then what you could not check and why, and the mistakes of code you saw. A file with nothing to fix goes in the table too.
5. Leave the changes for the release pull request. Commit or push only if the user has asked for it. Never create the tag.
