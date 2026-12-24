#!/usr/bin/env bash
# Tests for the "one hook source per tool" check of bin/doctor (bin/lib/routes.sh): the guards registered in
# two places of the same tool are a FAIL; Claude Code and Copilot CLI each on their own; a file in an unexpected
# format is "unknown", never a FAIL. Throwaway HOME and repo; touches nothing real.
# The "~" in the expected lines is literal text printed by doctor.
# shellcheck disable=SC2088,SC2015
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
unset IAH_PROFILE_FILE IAH_REPO IAH_MODULES
fail=0
ko() { echo "FAIL: $1"; fail=1; }
export GIT_CONFIG_NOSYSTEM=1 IAH_NO_FETCH=1 IAH_PLUGIN=0 IAH_STABLE_LINK="$TMP/share/current" IAH_HOOK_LOG="$TMP/hook.log"

H="$TMP/home"; R="$TMP/repo"
# PATH without a claude command, for the Copilot-only cases
mkdir -p "$TMP/nobin"; NOCLAUDE_PATH="$TMP/nobin"
for t in git jq gitleaks gh bash sed awk grep cat mkdir rm mv ln readlink dirname basename tr cut sort head tail wc paste date uname find printf env mktemp cp chmod ls stat touch tee id hostname xargs sh; do
  p="$(command -v "$t" 2>/dev/null)" && [ -n "$p" ] && [ "${p#/}" != "$p" ] && ln -sf "$p" "$TMP/nobin/$t"
done
GUARD_JSON='{ "hooks": { "PreToolUse": [ { "matcher": "Bash", "hooks": [ { "type": "command", "command": "/opt/h/hooks/ro-guard/ro-guard.sh" } ] } ] } }'
OTHER_JSON='{ "hooks": { "PreToolUse": [ { "matcher": "Bash", "hooks": [ { "type": "command", "command": "/opt/x/lint.sh" } ] } ] } }'

reset() { rm -rf "$H" "$R"; mkdir -p "$H/.claude" "$R"; }
a_on() {   # Claude Code plugin installed and enabled
  mkdir -p "$H/.claude/plugins"
  printf '{ "version": 2, "plugins": { "infra-agent-harness@infra-agent-harness": [ { "scope": "user" } ] } }\n' > "$H/.claude/plugins/installed_plugins.json"
  local cur; cur="$(cat "$H/.claude/settings.json" 2>/dev/null || echo '{}')"
  printf '%s' "$cur" | jq '.enabledPlugins = { "infra-agent-harness@infra-agent-harness": true }' > "$H/.claude/settings.json.new" && mv "$H/.claude/settings.json.new" "$H/.claude/settings.json"
}
b_on() { local cur; cur="$(cat "$H/.claude/settings.json" 2>/dev/null || echo '{}')"
  printf '%s' "$cur" | jq --argjson g "$GUARD_JSON" '. + $g' > "$H/.claude/settings.json.new" && mv "$H/.claude/settings.json.new" "$H/.claude/settings.json"; }
c_on() { local d="$H/.copilot/installed-plugins/${1:-infra-agent-harness/infra-agent-harness}"; mkdir -p "$d/.claude-plugin"
  printf '{ "name": "infra-agent-harness", "version": "0.3.0" }\n' > "$d/.claude-plugin/plugin.json"; }
d1_on() { mkdir -p "$R/.claude"; printf '%s\n' "$GUARD_JSON" > "$R/.claude/settings.json"; }
d2_on() { mkdir -p "$R/.github/hooks"; printf '{ "version": 1, "hooks": { "preToolUse": [ { "type": "command", "bash": "/opt/h/hooks/credential-guard/credential-guard.sh" } ] } }\n' > "$R/.github/hooks/guards.json"; }
doc() { (cd "$TMP" && HOME="$H" IAH_REPO="$R" "$ROOT/bin/doctor" 2>&1); }

CC_FAIL='^FAIL  Claude Code runs the guards [0-9]* times'
CP_FAIL='^FAIL  Copilot CLI runs the guards twice'
WARN_CP='^WARN  Copilot CLI runs without the guards: copilot plugin marketplace add Jvictordevops/infra-agent-harness && copilot plugin install infra-agent-harness@infra-agent-harness$'
want() {   # want <case> <out> <routes-line-regex> <cc-fail:0|1> <copilot-fail:0|1> <warn:0|1>
  local n="$1" out="$2"
  grep -q "^OK    guard hooks registered by: $3" <<<"$out" || ko "$n: routes line not '$3' ($(grep 'guard hooks registered' <<<"$out"))"
  if grep -q "$CC_FAIL" <<<"$out"; then [ "$4" = 1 ] || ko "$n: unexpected Claude Code FAIL"; else [ "$4" = 0 ] || ko "$n: no Claude Code FAIL"; fi
  if grep -q "$CP_FAIL" <<<"$out"; then [ "$5" = 1 ] || ko "$n: unexpected Copilot FAIL"; else [ "$5" = 0 ] || ko "$n: no Copilot FAIL"; fi
  if grep -q "$WARN_CP" <<<"$out"; then [ "$6" = 1 ] || ko "$n: unexpected Copilot warning"; else [ "$6" = 0 ] || ko "$n: no Copilot warning"; fi
}

# Nothing registered, no ~/.copilot
reset; out="$(doc)"; want none "$out" "nowhere\$" 0 0 0
# One route each: no FAIL
reset; a_on; want a "$(doc)" "Claude Code plugin\$" 0 0 0
reset; b_on; want b "$(doc)" "~/.claude/settings.json\$" 0 0 0
reset; c_on; want c "$(doc)" "Copilot CLI plugin\$" 0 0 0
reset; d1_on; want d1 "$(doc)" "repo .claude/settings.json\$" 0 0 0
reset; d2_on; want d2 "$(doc)" "repo .github/hooks\$" 0 0 0
# The Copilot plugin installed directly (old way) is found too; directly and from the marketplace: FAIL, with both folders
direct=_direct/Jvictordevops--infra-agent-harness-512c5f1d
reset; c_on "$direct"; want c-direct "$(doc)" "Copilot CLI plugin\$" 0 0 0
reset; c_on; c_on "$direct"; out="$(doc)"
grep -q "^FAIL  Copilot CLI runs the guards 2 times .*~/.copilot/installed-plugins/$direct, ~/.copilot/installed-plugins/infra-agent-harness/infra-agent-harness)" <<<"$out" || ko "c twice: $(grep Copilot <<<"$out")"
# Two routes for Claude Code: FAIL
reset; a_on; b_on; out="$(doc)"; want a+b "$out" "Claude Code plugin; ~/.claude/settings.json\$" 1 0 0
grep -qF "(registered in: Claude Code plugin, ~/.claude/settings.json)" <<<"$out" || ko "a+b: FAIL does not list the routes"
reset; a_on; d1_on; want a+d1 "$(doc)" "Claude Code plugin; repo .claude/settings.json\$" 1 0 0
reset; b_on; d1_on; want b+d1 "$(doc)" "~/.claude/settings.json; repo .claude/settings.json\$" 1 0 0
reset; a_on; b_on; d1_on; out="$(doc)"; want a+b+d1 "$out" "Claude Code plugin; ~/.claude/settings.json; repo .claude/settings.json\$" 1 0 0
grep -q 'runs the guards 3 times' <<<"$out" || ko "a+b+d1: not 3 times"
# .github/hooks is read by Copilot only: with the Claude Code plugin it is not a double run
reset; a_on; d2_on; want a+d2 "$(doc)" "Claude Code plugin; repo .github/hooks\$" 0 0 0
# Two routes for Copilot: FAIL
reset; c_on; d1_on; want c+d1 "$(doc)" "Copilot CLI plugin; repo .claude/settings.json\$" 0 1 0
reset; c_on; d2_on; want c+d2 "$(doc)" "Copilot CLI plugin; repo .github/hooks\$" 0 1 0
# Manual install (settings.json) plus the Copilot plugin: different tools, no FAIL
reset; b_on; c_on; out="$(doc)"; want b+c "$out" "~/.claude/settings.json; Copilot CLI plugin\$" 0 0 0
! grep -q '^FAIL  .*runs the guards' <<<"$out" || ko "b+c: FAIL for two different tools"
# Copilot installed: warning only when nothing registers the guards for it
reset; mkdir -p "$H/.copilot"; echo '{}' > "$H/.copilot/config.json"; want copilot-dir "$(doc)" "nowhere\$" 0 0 1
reset; mkdir -p "$H/.copilot"; echo '{}' > "$H/.copilot/config.json"; b_on; want copilot-dir+b "$(doc)" "~/.claude/settings.json\$" 0 0 1
reset; mkdir -p "$H/.copilot/installed-plugins"; want copilot-plugins-dir "$(doc)" "nowhere\$" 0 0 1
# Copilot CLI only (no claude command, no ~/.claude/settings.json): no FAIL for the Claude Code hooks
reset; rm -rf "$H/.claude"; c_on; out="$(PATH="$NOCLAUDE_PATH" doc)"
want copilot-only "$out" "Copilot CLI plugin\$" 0 0 0
grep -q '^OK    Claude Code not found' <<<"$out" || ko "copilot-only: no 'Claude Code not found' line"
grep -q '^FAIL  hook ' <<<"$out" && ko "copilot-only: FAIL for a Claude Code hook"
# Same machine with ~/.claude/settings.json but no hooks: Claude Code is there, its checks FAIL
reset; echo '{}' > "$H/.claude/settings.json"; c_on; out="$(PATH="$NOCLAUDE_PATH" doc)"
grep -q '^FAIL  hook ro-guard.sh not registered' <<<"$out" || ko "claude-settings-no-hooks: no FAIL for the Claude Code hooks"
# ~/.copilot with only the skills link-harness writes: no Copilot CLI, no warning
reset; mkdir -p "$H/.copilot/skills"; want copilot-skills-only "$(doc)" "nowhere\$" 0 0 0
reset; mkdir -p "$H/.copilot"; c_on; want copilot-dir+c "$(doc)" "Copilot CLI plugin\$" 0 0 0
reset; mkdir -p "$H/.copilot"; d2_on; want copilot-dir+d2 "$(doc)" "repo .github/hooks\$" 0 0 0
reset; mkdir -p "$H/.copilot"; d1_on; want copilot-dir+d1 "$(doc)" "repo .claude/settings.json\$" 0 0 0
# The Copilot double run is reported even when the user settings also have the guards (Claude Code and Copilot both run)
reset; b_on; c_on; d1_on; want b+c+d1 "$(doc)" "~/.claude/settings.json; Copilot CLI plugin; repo .claude/settings.json\$" 1 1 0
# Another plugin, other hooks, a plugin that is installed but not enabled: not a route
reset; mkdir -p "$H/.copilot/installed-plugins/x/other"; printf '{ "name": "other" }\n' > "$H/.copilot/installed-plugins/x/other/plugin.json"
mkdir -p "$R/.claude"; printf '%s\n' "$OTHER_JSON" > "$R/.claude/settings.json"; want others "$(doc)" "nowhere\$" 0 0 1
reset; a_on; printf '{ "enabledPlugins": { "infra-agent-harness@infra-agent-harness": false } }\n' > "$H/.claude/settings.json"; d1_on
want a-disabled "$(doc)" "repo .claude/settings.json\$" 0 0 0
reset; mkdir -p "$H/.claude/plugins"; printf '{ "plugins": { "infra-agent-harness@m": [] } }\n' > "$H/.claude/plugins/installed_plugins.json"
printf '{ "enabledPlugins": { "infra-agent-harness@m": true } }\n' > "$H/.claude/settings.json"; b_on; want a-uninstalled "$(doc)" "~/.claude/settings.json\$" 0 0 0
# Copilot plugin with plugin.json at the root of the folder
reset; d="$H/.copilot/installed-plugins/_direct/harness"; mkdir -p "$d"; printf '{ "name": "infra-agent-harness" }\n' > "$d/plugin.json"; want c-root "$(doc)" "Copilot CLI plugin\$" 0 0 0

# Unexpected formats: unknown, never a FAIL, no warning that could be wrong
reset; mkdir -p "$H/.claude/plugins"; echo '{ not json' > "$H/.claude/plugins/installed_plugins.json"; b_on
want bad-installed "$(doc)" "~/.claude/settings.json (unknown, could not read: Claude Code plugin)\$" 0 0 0
reset; mkdir -p "$H/.claude/plugins"; echo '{ "plugins": [1,2] }' > "$H/.claude/plugins/installed_plugins.json"; b_on
want odd-installed "$(doc)" "~/.claude/settings.json (unknown, could not read: Claude Code plugin)\$" 0 0 0
reset; echo '[1, 2' > "$H/.claude/settings.json"; d1_on
want bad-settings "$(doc)" "repo .claude/settings.json (unknown, could not read: ~/.claude/settings.json)\$" 0 0 0
reset; a_on; mkdir -p "$R/.claude"; echo '{ oops' > "$R/.claude/settings.json"
want bad-repo "$(doc)" "Claude Code plugin (unknown, could not read: repo .claude/settings.json)\$" 0 0 0
reset; mkdir -p "$H/.copilot"; d="$H/.copilot/installed-plugins/s/p"; mkdir -p "$d"; echo '{ oops' > "$d/plugin.json"
want bad-copilot-plugin "$(doc)" "nowhere (unknown, could not read: Copilot CLI plugin)\$" 0 0 0
reset; mkdir -p "$H/.copilot" "$R/.github/hooks"; echo '"just a string"' > "$R/.github/hooks/x.json"
want bad-github-hooks "$(doc)" "nowhere (unknown, could not read: repo .github/hooks)\$" 0 0 0
reset; a_on; echo '{ oops' > "$H/.claude/settings.json"
want bad-settings-with-plugin "$(doc)" "nowhere (unknown, could not read: Claude Code plugin, ~/.claude/settings.json)\$" 0 0 0
reset; mkdir -p "$H/.copilot" "$R/.claude"; echo '{ oops' > "$R/.claude/settings.json"
want copilot-dir+bad-d1 "$(doc)" "nowhere (unknown, could not read: repo .claude/settings.json)\$" 0 0 0
# A bad file next to a good one: the good ones still count (a Claude Code double run is still caught)
reset; a_on; b_on; mkdir -p "$R/.github/hooks"; echo '{ oops' > "$R/.github/hooks/y.json"
want good+bad "$(doc)" "Claude Code plugin; ~/.claude/settings.json (unknown, could not read: repo .github/hooks)\$" 1 0 0

# Skills of the plugin that are also in your own folders: one WARN each, with the path; silent without the plugin
skw() { grep -c "^WARN  skill '" <<<"$1"; }
own="$H/.copilot/skills"
reset; mkdir -p "$own/role" "$H/.claude/skills/role"; out="$(doc)"; [ "$(skw "$out")" = 0 ] || ko "skills, no plugin: $(grep "skill '" <<<"$out")"
reset; a_on; c_on; mkdir -p "$own/mine" "$H/.claude/skills/mine"; out="$(doc)"
[ "$(skw "$out")" = 0 ] && grep -q '^OK    no skill of the plugin is repeated' <<<"$out" || ko "skills, only your own: $(grep skill <<<"$out")"
reset; c_on; mkdir -p "$own/role" "$own/mine"; ln -s /nowhere "$own/digest"; mkdir -p "$H/.claude/skills/troubleshoot"; out="$(doc)"
[ "$(skw "$out")" = 2 ] || ko "skills, Copilot: expected 2 WARN: $(grep "skill '" <<<"$out")"
grep -q "^WARN  skill 'role' twice for Copilot CLI.*~/.copilot/skills/role\." <<<"$out" || ko "skills, Copilot: 'role' without its path"
reset; c_on; mkdir -p "$H/.claude/skills/role"; ln -s "$H/.claude/skills" "$own"; out="$(doc)"
[ "$(skw "$out")" = 1 ] && grep -q "^WARN  skill 'role' .*a link to $H/.claude/skills" <<<"$out" || ko "skills, Copilot folder is a link: $(grep "skill '" <<<"$out")"
reset; a_on; mkdir -p "$H/.claude/skills/role" "$own/digest"; out="$(doc)"
[ "$(skw "$out")" = 1 ] && grep -q "^WARN  skill 'role' twice for Claude Code: .*infra-agent-harness:role.*~/.claude/skills/role" <<<"$out" || ko "skills, Claude Code: $(grep "skill '" <<<"$out")"

# An awk the guards cannot use: they block everything, so doctor fails and says what to install
reset; a_on; out="$(doc)"; grep -q '^OK    guards can read commands (jq, ' <<<"$out" || ko "guards-read: no OK line with a good awk"
mkdir -p "$TMP/badawk"; printf '#!/bin/sh\ncat >/dev/null\necho "awk: syntax error" >&2\nexit 2\n' > "$TMP/badawk/awk"; chmod +x "$TMP/badawk/awk"
out="$(PATH="$TMP/badawk:$PATH" doc)"
grep -q '^FAIL  guards that cannot read commands .* ro-guard block-destructive-platform credential-guard (awk is .*install gawk' <<<"$out" || ko "guards-deaf: no FAIL with an awk that fails"

# doctor only reads: nothing under HOME or the repo changed
reset; a_on; b_on; c_on; d2_on; before="$(find "$H" "$R" -type f -exec cksum {} + | sort)"; doc >/dev/null
[ "$(find "$H" "$R" -type f -exec cksum {} + | sort)" = "$before" ] || ko "doctor changed files"

if [ "$fail" = 0 ]; then echo "doctor hook routes: all tests passed"; else echo "doctor hook routes: tests FAILED"; exit 1; fi
