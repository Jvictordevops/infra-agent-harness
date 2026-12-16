# shellcheck shell=bash
# Checks of 'bin/doctor --security': is this machine set up as docs/threat-model.md recommends ("What to set up, in
# order")? Read-only, and it never prints the value of a variable or a credential: only names. Sourced by bin/doctor,
# which provides ok/warn/fail (they only append to an array), HARNESS, REPO and the profile/packs libraries.
#
#   security_checks [--no-network]
#   security_json                      after security_checks: the same checks as one JSON document (bin/doctor --security --json)
#
# Overrides for the tests: AWS_CONFIG_FILE (AWS config, only read), RO_MODE_FILE (mode file), IAH_RO_BIN (the 'ro' to call), IAH_SECURITY_SETTINGS (settings.json
# of the user). The role of the cloud is only SHOWN (ro sts get-caller-identity, already allowed): whether it can write
# is not checked, because that would need a new operation in 'ro'. Kubernetes: ro kubectl auth can-i --list.
# Bash 3.2 compatible.

# Every check goes through _sec <ok|warn|fail> <id> <message>: it shows the line as before (ok/warn/fail of bin/doctor) and keeps
# it for security_json. The ids are stable, without spaces and unique in one run (a repeated one gets -2, -3...):
#   profile, ro-mode, sandbox, permission-prompts, credential-env, aws-scoped-<profile>, aws-scoped-ro-mode-<profile>,
#   cloud-role-skipped, aws-role-<profile>, aws-role-none, k8s-<context>, k8s-none
_SEC_ID=(); _SEC_LV=(); _SEC_MSG=()
_sec_slug() { printf '%s' "$1" | tr -c 'A-Za-z0-9_.-' '-'; }
_sec() {
  local lv="$1" id="$2" n=1 x
  shift 2
  for x in ${_SEC_ID[@]+"${_SEC_ID[@]}"}; do
    case "$x" in "$id"|"$id"-[0-9]*) n=$((n + 1)) ;; esac
  done
  [ "$n" = 1 ] || id="$id-$n"
  _SEC_ID+=("$id"); _SEC_LV+=("$lv"); _SEC_MSG+=("$*")
  "$lv" "$*"
}

# Names of environment variables that give an agent a cloud or tool credential (exact names; *_TOKEN/*_SECRET/*_PASSWORD below)
_SEC_ENV_NAMES=" AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AZURE_CLIENT_SECRET GOOGLE_APPLICATION_CREDENTIALS KUBECONFIG VAULT_TOKEN "

# Settings files that can leave the permission prompts off: $1 = path. Prints what it finds, one phrase per line.
_sec_bypass_in() {
  [ -f "$1" ] || return 0
  jq -r '
    (if .permissions.defaultMode == "bypassPermissions" then "permissions.defaultMode=bypassPermissions" else empty end),
    (if .skipDangerousModePermissionPrompt == true then "skipDangerousModePermissionPrompt=true" else empty end),
    (if ((.permissions.allow // []) | map(select(. == "Bash" or . == "Bash(*)")) | length) > 0 then "permissions.allow has Bash(*)" else empty end)
  ' "$1" 2>/dev/null
}

# 0 if the profile $1 has a credential_process that runs aws-scoped in the AWS config $2 (a plain read of that file;
# never a credentials file). Only the lines of that profile count: [profile NAME], or [default].
_sec_scoped_profile() {
  [ -f "$2" ] || return 1
  awk -v want="$1" '
    /^[ \t]*\[/ { n = $0; sub(/^[ \t]*\[[ \t]*/, "", n); sub(/[ \t]*\].*$/, "", n); sub(/^profile[ \t]+/, "", n); insec = (n == want); next }
    insec && /^[ \t]*credential_process[ \t]*=/ && /aws-scoped/ { found = 1 }
    END { exit !found }
  ' "$2"
}

security_checks() {
  local nonet=0 a
  _SEC_ID=(); _SEC_LV=(); _SEC_MSG=()
  for a in "$@"; do [ "$a" = --no-network ] && nonet=1; done
  local ro_bin="${IAH_RO_BIN:-$HARNESS/bin/ro}"
  local mode="${RO_MODE_FILE:-$HOME/.config/infra-agent-harness/ro-mode}"
  local settings="${IAH_SECURITY_SETTINGS:-$HOME/.claude/settings.json}"
  local prof packs

  # 0. Profile and environment: always shown
  prof="$(profile_name)"; packs="$(profile_packs "$HARNESS" | paste -sd, -)"
  _sec ok profile "profile: $prof · packs: ${packs:-none} · environment: not defined (7.4)"

  # 1. Read-only mode
  if [ -f "$mode" ]; then _sec ok ro-mode "read-only mode is on (ro mode status)"
  else _sec warn ro-mode "read-only mode is off: ro mode on (before you open the session). With it off the agent can reach clouds and clusters directly"; fi

  # 2. Sandbox: only the strict profile asks for it
  if [ "$prof" = strict ]; then
    if jq -e '.sandbox.enabled == true' "$settings" >/dev/null 2>&1; then _sec ok sandbox "sandbox: on (profile strict)"
    else _sec warn sandbox "sandbox: profile strict asks for it but settings.json has it off: bin/link-harness (docs/tools.md)"; fi
  else
    _sec ok sandbox "sandbox: not asked by profile $prof (strict turns it on; docs/tools.md)"
  fi

  # 3. Permission prompts left off, in the settings the agent loads
  local f out found="" repo_files=""
  [ -n "${REPO:-}" ] && repo_files="$REPO/.claude/settings.json $REPO/.claude/settings.local.json"
  for f in "$settings" "$(dirname "$settings")/settings.local.json" $repo_files; do
    out="$(_sec_bypass_in "$f")"
    [ -z "$out" ] || found="$found
        $f: $(printf '%s' "$out" | paste -sd, -)"
  done
  if [ -z "$found" ]; then
    _sec ok permission-prompts "no settings file turns the permission prompts off (limit: the flag of a session already open is not visible from here)"
  elif [ "$prof" = strict ]; then
    _sec fail permission-prompts "permission prompts turned off, and profile strict does not allow it:$found
        Remove those entries."
  else
    _sec warn permission-prompts "permission prompts turned off:$found
        Remove those entries unless you want it. Limit: the flag of a session already open is not visible from here."
  fi

  # 4. Credentials in the environment of the agent (names only; compgen -e never prints values)
  local names="" n
  for n in $(compgen -e); do
    case "$n" in CLAUDE_CODE_*) continue ;; esac   # variables of Claude Code itself, not the user's credentials
    case "$_SEC_ENV_NAMES" in *" $n "*) names="$names $n"; continue ;; esac
    case "$n" in *_TOKEN|*_SECRET|*_PASSWORD) names="$names $n" ;; esac
  done
  if [ -z "$names" ]; then _sec ok credential-env "no credential variables in the environment"
  else _sec warn credential-env "credential variables in the environment:$names. The agent inherits them: take them out of your shell start and use a profile (--profile) or 'ro'"; fi

  # 5. Is the AWS session of the agent cut down? (reads ~/.aws/config only: no network, no credentials file)
  local cfg="${AWS_CONFIG_FILE:-$HOME/.aws/config}" sp
  if [ -n "${RO_PROFILES-}" ]; then
    for sp in $(printf '%s' "$RO_PROFILES" | tr ',' ' '); do
      if _sec_scoped_profile "$sp" "$cfg"; then
        _sec ok "aws-scoped-$(_sec_slug "$sp")" "scoped: read-only policy for profile '$sp' (credential_process with aws-scoped)"
        # the source profile is in the same config: only read-only mode (ro) keeps the agent from using it
        [ -f "$mode" ] || _sec warn "aws-scoped-ro-mode-$(_sec_slug "$sp")" "scoped profile '$sp', but read-only mode is off: the agent can still use the source profile (aws --profile <source>). Turn the mode on: ro mode on"
      else _sec warn "aws-scoped-$(_sec_slug "$sp")" "not scoped: profile '$sp' does not use aws-scoped. With a role that can write, make a read-only session for the agent: docs/guide.md, 'A read-only AWS session for the agent'"; fi
    done
  fi

  # 6. Role the agent uses (shown, not judged)
  if [ "$nonet" = 1 ]; then
    _sec ok cloud-role-skipped "cloud role and cluster permissions: not looked at (--no-network)"
    return 0
  fi
  local p arn role
  if [ -n "${RO_PROFILES-}" ]; then
    for p in $(printf '%s' "$RO_PROFILES" | tr ',' ' '); do
      arn="$("$ro_bin" aws sts get-caller-identity --profile "$p" 2>/dev/null | jq -r '.Arn // empty' 2>/dev/null)"
      if [ -n "$arn" ]; then
        role="${arn##*:}"; role="${role#assumed-role/}"; role="${role%%/*}"; role="${role#role/}"
        _sec ok "aws-role-$(_sec_slug "$p")" "AWS profile '$p' uses '${role:-unknown}'. Whether it can write is not checked: use a read-only role for the agent (docs/threat-model.md)"
      else
        _sec warn "aws-role-$(_sec_slug "$p")" "AWS profile '$p': the role could not be shown (no network, expired login or ro refused). Use a read-only role for the agent"
      fi
    done
  else
    _sec warn aws-role-none "RO_PROFILES is empty: the AWS role the agent uses could not be shown"
  fi
  if [ -n "${RO_CONTEXTS-}" ]; then
    for p in $(printf '%s' "$RO_CONTEXTS" | tr ',' ' '); do
      out="$("$ro_bin" kubectl auth can-i --list --context "$p" 2>/dev/null)" || out=""
      if [ -z "$out" ]; then
        _sec warn "k8s-$(_sec_slug "$p")" "Kubernetes context '$p': permissions could not be checked (no access or ro refused)"
      elif printf '%s\n' "$out" | awk 'NR>1 && ($0 ~ /\*/ || $0 ~ /(create|delete|patch|update)/) {f=1} END {exit !f}'; then
        _sec warn "k8s-$(_sec_slug "$p")" "Kubernetes context '$p': the role can change things (* or create/delete/patch/update in 'auth can-i --list'). Use a read-only role for the agent"
      else
        _sec ok "k8s-$(_sec_slug "$p")" "Kubernetes context '$p': 'auth can-i --list' shows no create/delete/patch/update/*"
      fi
    done
  else
    _sec warn k8s-none "RO_CONTEXTS is empty: the Kubernetes permissions the agent has could not be checked"
  fi
  return 0
}

# The checks of the last security_checks as one JSON document on stdout (bin/doctor --security --json). Needs jq.
# schema 1: machine (IAH_MACHINE, else the short host name), platform (wsl|macos|linux), generated_at (ISO 8601 with offset),
# harness{version, commit} (null when unknown), ro_mode (true when the mode file exists), checks[{id, level ok|warn|fail,
# message}] and summary{ok, warn, fail}. The message is the line of the text output with its line breaks folded into spaces.
# Same promise as the text: only names, never the value of a variable or the content of a file.
security_json() {
  local mode="${RO_MODE_FILE:-$HOME/.config/infra-agent-harness/ro-mode}" i z now machine ver commit rom=false
  z="$(date +%z)"; case "$z" in [+-][0-9][0-9][0-9][0-9]) z="${z%??}:${z#???}" ;; esac
  now="$(date +%Y-%m-%dT%H:%M:%S)$z"
  machine="${IAH_MACHINE:-$(hostname -s 2>/dev/null || hostname 2>/dev/null || echo unknown)}"
  ver="$(jq -r '.version // empty' "$HARNESS/.claude-plugin/plugin.json" 2>/dev/null || true)"
  commit="$(git -C "$HARNESS" rev-parse --short HEAD 2>/dev/null || true)"
  [ ! -f "$mode" ] || rom=true
  for ((i = 0; i < ${#_SEC_ID[@]}; i++)); do
    printf '%s\t%s\t%s\n' "${_SEC_LV[$i]}" "${_SEC_ID[$i]}" "$(printf '%s' "${_SEC_MSG[$i]}" | tr '\n\t' '  ' | sed 's/  */ /g')"
  done | jq -R -s --arg machine "$machine" --arg platform "${MACHINE:-linux}" --arg now "$now" --arg ver "$ver" --arg commit "$commit" --argjson rom "$rom" '
    (split("\n") | map(select(length > 0) | split("\t") | {id: .[1], level: .[0], message: .[2]})) as $c
    | { schema: 1, machine: $machine, platform: $platform, generated_at: $now,
        harness: {version: ($ver | if . == "" then null else . end), commit: ($commit | if . == "" then null else . end)},
        ro_mode: $rom, checks: $c,
        summary: {ok: ($c | map(select(.level == "ok")) | length), warn: ($c | map(select(.level == "warn")) | length), fail: ($c | map(select(.level == "fail")) | length)} }'
}
