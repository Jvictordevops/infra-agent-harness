#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2016  # '~/…' and '$(…)' are passed to the helpers as the agent types them
# Tests for the example pack acmectl: one case that passes and one that blocks for each rule. Runs nothing real.
# It runs from packs/<name>/, not from examples/: copy the folder first (docs/add-a-pack.md).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# shellcheck source=tests/lib/pack-test.sh
. "$ROOT/tests/lib/pack-test.sh"

# ro.sh: the reads pass
ro_ok acmectl project list --site s1
ro_ok acmectl server list --site s1
ro_ok acmectl server show web-1 --site=s1
ro_ok acmectl volume show data-1 --site s1
RO_CONTEXTS=s1 ro_ok acmectl server list --site s1
# ro.sh: changes, secrets and unknown commands are refused
ro_no acmectl server delete web-1 --site s1
ro_no acmectl server restart web-1 --site s1
ro_no acmectl secret show db --site s1
ro_no acmectl --site s1 server list
# ro.sh: --site is mandatory, once, with a value, and in the list
ro_no acmectl server list
ro_no acmectl server list --site
ro_no acmectl server list --site=
ro_no acmectl server list --site s1 --site s2
ro_no acmectl server list --site s1 --site=s2
RO_CONTEXTS=s1 ro_no acmectl server list --site s2
# ro.sh: no other option, also shortened or writing a file
ro_no acmectl server list --site s1 --si s2
ro_no acmectl server list --site s1 --output-file out.txt

# destructive.rules
blk "acmectl server delete web-1"
blk "acmectl --site s1 volume delete data-1"
blk "bash -c 'acmectl project delete shop'"
alw "acmectl server list --site s1"
alw "acmectl server show delete-me --site s1"

# permissions.json
denied "acmectl server delete web-1"
denied "acmectl --site s1 server delete web-1"
asked "acmectl server restart web-1"
unruled "acmectl server list --site s1"

# guard-tools: in read-only mode, only through bin/ro
guarded "acmectl server list --site s1"
guarded "timeout 10 acmectl server show web-1"

# credential-files: reading is blocked, using is not
credblk "cat ~/.acmectl/token"
credread "~/.acmectl/token"
readdenied "~/.acmectl/token"
credok "ls -l ~/.acmectl/token"

# secret-commands: showing the secret is blocked, using it is not
credblk "acmectl secret show db --site s1"
credblk "acmectl --site s1 secret show db > db.txt"
credok 'PASS=$(acmectl secret show db --site s1)'

pack_done "acmectl pack"
