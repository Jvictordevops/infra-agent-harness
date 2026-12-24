#!/usr/bin/env bash
# Where the guards (ro-guard, block-destructive-platform, credential-guard) are registered, per tool, offline.
# Sourced by bin/doctor, which provides ok/warn/fail, REPO and HOME, and by bin/link-harness (route_copilot_plugin).
# Read-only: it only reads JSON files and looks at the skill folders.
# One hook source per tool: a tool that finds the guards in two places runs them twice.
#   Claude Code reads: (a) the plugin, (b) ~/.claude/settings.json, (d1) the repo's .claude/settings.json
#   Copilot CLI reads: (c) the Copilot plugin, (d1) the repo's .claude/settings.json, (d2) the repo's .github/hooks/*.json
# Each route answers yes, no or unknown (a file that is not the JSON we expect): unknown never makes a FAIL.

# The "~" in the route names is text for the report, not a path.
# shellcheck disable=SC2088
ROUTE_GUARDS='(ro-guard|block-destructive-platform|credential-guard)\.sh'

# route_file_has_guards <file>: yes | no | unknown. A guard script name anywhere in a string of the file counts.
route_file_has_guards() {
  [ -f "$1" ] || { echo no; return; }
  jq -e 'type == "object"' "$1" >/dev/null 2>&1 || { echo unknown; return; }
  if jq -e --arg re "$ROUTE_GUARDS" '[.. | strings | select(test($re))] | length > 0' "$1" >/dev/null 2>&1; then echo yes; else echo no; fi
}

# route_claude_plugin: yes | no | unknown. Installed (installed_plugins.json) and enabled (enabledPlugins).
route_claude_plugin() {
  local ip="$HOME/.claude/plugins/installed_plugins.json" st="$HOME/.claude/settings.json" keys k
  [ -f "$ip" ] || { echo no; return; }
  jq -e '(.plugins | type) == "object"' "$ip" >/dev/null 2>&1 || { echo unknown; return; }
  keys="$(jq -r '.plugins | to_entries[] | select(.key | startswith("infra-agent-harness@"))
                 | select((.value | type) == "array" and (.value | length) > 0) | .key' "$ip" 2>/dev/null)" || { echo unknown; return; }
  [ -n "$keys" ] || { echo no; return; }
  [ -f "$st" ] || { echo no; return; }
  jq -e 'type == "object"' "$st" >/dev/null 2>&1 || { echo unknown; return; }
  while IFS= read -r k; do
    jq -e --arg k "$k" '(.enabledPlugins // {}) | (type == "object") and .[$k] == true' "$st" >/dev/null 2>&1 && { echo yes; return; }
  done <<<"$keys"
  echo no
}

# copilot_plugin_dirs: the folders of the Copilot plugin, one per line: ~/.copilot/installed-plugins/<source>/<name>/ with a
# plugin.json named infra-agent-harness. <source> is the marketplace, or _direct for an install without one. "?" = a
# plugin.json that cannot be read.
copilot_plugin_dirs() {
  local d f
  for d in "$HOME"/.copilot/installed-plugins/*/*/; do
    [ -d "$d" ] || continue
    f=""
    [ -f "${d}.claude-plugin/plugin.json" ] && f="${d}.claude-plugin/plugin.json"
    [ -z "$f" ] && [ -f "${d}plugin.json" ] && f="${d}plugin.json"
    [ -n "$f" ] || continue
    if ! jq -e 'type == "object"' "$f" >/dev/null 2>&1; then echo "?"; continue; fi
    if jq -e '.name == "infra-agent-harness"' "$f" >/dev/null 2>&1; then printf '%s\n' "${d%/}"; fi
  done
}

# route_copilot_plugin: yes | no | unknown
route_copilot_plugin() {
  local l; l="$(copilot_plugin_dirs)"
  if grep -q '^/' <<<"$l"; then echo yes; elif [ -n "$l" ]; then echo unknown; else echo no; fi
}

# route_repo_github_hooks: yes | no | unknown, over .github/hooks/*.json of the repo.
route_repo_github_hooks() {
  local f r res=no
  for f in "$REPO"/.github/hooks/*.json; do
    [ -f "$f" ] || continue
    r="$(route_file_has_guards "$f")"
    [ "$r" = yes ] && { echo yes; return; }
    [ "$r" = unknown ] && res=unknown
  done
  echo "$res"
}

# hook_routes_check: print one line with the routes found; FAIL when one tool would run the guards twice;
# WARN when Copilot CLI is installed and nothing registers the guards for it.
hook_routes_check() {
  local ra rb rc rd1 rd2 found="" unk="" n lst
  ra="$(route_claude_plugin)"; rb="$(route_file_has_guards "$HOME/.claude/settings.json")"; rc="$(route_copilot_plugin)"
  if [ -n "${REPO:-}" ]; then
    rd1="$(route_file_has_guards "$REPO/.claude/settings.json")"; rd2="$(route_repo_github_hooks)"
  else rd1=no; rd2=no; fi
  route_note() { case "$2" in yes) found="${found:+$found; }$1" ;; unknown) unk="${unk:+$unk, }$1" ;; esac; }
  route_note "Claude Code plugin" "$ra"; route_note "~/.claude/settings.json" "$rb"; route_note "Copilot CLI plugin" "$rc"
  route_note "repo .claude/settings.json" "$rd1"; route_note "repo .github/hooks" "$rd2"
  ok "guard hooks registered by: ${found:-nowhere}${unk:+ (unknown, could not read: $unk)}"

  n=0; lst=""
  [ "$ra" = yes ] && { n=$((n + 1)); lst="${lst:+$lst, }Claude Code plugin"; }
  [ "$rb" = yes ] && { n=$((n + 1)); lst="${lst:+$lst, }~/.claude/settings.json"; }
  [ "$rd1" = yes ] && { n=$((n + 1)); lst="${lst:+$lst, }repo .claude/settings.json"; }
  [ "$n" -gt 1 ] && fail "Claude Code runs the guards $n times (registered in: $lst): keep one source (docs/guide.md, Copilot CLI)"

  if [ "$rc" = yes ] && { [ "$rd1" = yes ] || [ "$rd2" = yes ]; }; then
    lst=""
    [ "$rd1" = yes ] && lst="repo .claude/settings.json"
    [ "$rd2" = yes ] && lst="${lst:+$lst, }repo .github/hooks"
    fail "Copilot CLI runs the guards twice (Copilot plugin and $lst): keep one source (docs/guide.md, Copilot CLI)"
  fi

  # The plugin can be installed twice in Copilot: directly from the repository (old way) and from the marketplace
  n="$(copilot_plugin_dirs | grep -c '^/')"
  if [ "$n" -gt 1 ]; then
    fail "Copilot CLI runs the guards $n times (the plugin is installed $n times: $(copilot_plugin_dirs | grep '^/' | sed "s|^$HOME|~|" | paste -sd, - | sed 's/,/, /g')): copilot plugin uninstall infra-agent-harness removes the direct one"
  fi

  # Copilot CLI in use: its config or plugin folder. A bare ~/.copilot (link-harness writes skills/ there) is not enough.
  if { [ -f "$HOME/.copilot/config.json" ] || [ -d "$HOME/.copilot/installed-plugins" ]; } && [ "$rc" = no ] && [ "$rd1" = no ] && [ "$rd2" = no ]; then
    warn "Copilot CLI runs without the guards: copilot plugin marketplace add Jvictordevops/infra-agent-harness && copilot plugin install infra-agent-harness@infra-agent-harness"
  fi
  return 0
}

# repeated_skills <harness root> <folder>: the skills of the harness that are also in that folder, one per line
repeated_skills() {
  local d n
  for d in "$1"/skills/*/; do
    n="$(basename "$d")"
    if [ -e "$2/$n" ] || [ -L "$2/$n" ]; then printf '%s\n' "$n"; fi
  done
}

# skills_repeated_check <harness root>: WARN for each skill that a tool gets from the plugin and also from your own
# folder. Copilot CLI shows one skill per name, and it may be the old one; Claude Code lists both.
skills_repeated_check() {
  local n found=0 any=0 cs="$HOME/.copilot/skills"
  if [ "$(route_copilot_plugin)" = yes ]; then
    any=1
    for n in $(repeated_skills "$1" "$cs"); do
      found=1
      if [ -L "$cs" ]; then warn "skill '$n' twice for Copilot CLI, which shows only one: in the plugin and in ~/.copilot/skills, a link to $(readlink "$cs"). Replace that link by a folder with only your own skills"
      else warn "skill '$n' twice for Copilot CLI, which shows only one: in the plugin and in ~/.copilot/skills/$n. Remove that one (link-harness does it if it is a link of the harness)"; fi
    done
  fi
  if [ "$(route_claude_plugin)" = yes ]; then
    any=1
    for n in $(repeated_skills "$1" "$HOME/.claude/skills"); do
      found=1; warn "skill '$n' twice for Claude Code: in the plugin (infra-agent-harness:$n) and in ~/.claude/skills/$n. Remove that one (link-harness does it if it is a link of the harness)"
    done
  fi
  [ "$any" = 0 ] || [ "$found" = 1 ] || ok "no skill of the plugin is repeated in your own skill folders"
  return 0
}
