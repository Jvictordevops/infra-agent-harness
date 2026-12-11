# shellcheck shell=bash
# shellcheck disable=SC2034,SC2088  # CRED_HIT/CRED_WHAT are read by the callers; '~/' patterns are data, never expanded
# Credential files: the floor "agents never read credential files" (packs/README.md, "Credential files").
# Sourced by hooks/credential-guard, bin/ro and bin/lib/packs.sh. Bash 3.2 compatible.
#
#   . hooks/lib/credentials.sh
#   cred_patterns <harness>    patterns of the core (hooks/credential-guard/credential-files) and of every
#                              pack (packs/*/credential-files), one per line: '~/<path>' or '**/<name>'
#   cred_read_rules <harness>  the same patterns as Claude Code deny rules, JSON array: Read(~/…), Read(//**/…)
#   cred_load <harness>        loads the patterns and the readers (core hooks/credential-guard/readers +
#                              packs/*/credential-readers) into CRED_PATTERNS and CRED_READERS
#   cred_match <path> [lit]    0 if <path> is a credential file, a glob that would match one (~/.aws/*) or a
#                              directory that holds one (~/.aws, ~); sets CRED_HIT to the pattern. Needs cred_load.
#                              With lit not empty, its * ? [ are plain text (they were quoted in the command, so
#                              the shell does not expand them): only the name itself counts, not what it would match.
#   cred_check_line <command>  0 if the command line only uses credentials; 1 if it reads, copies or sends one
#                              (sets CRED_HIT and CRED_WHAT). Needs cred_load.
#   sec_check_line <command>   0 if no command that prints a secret (hooks/credential-guard/secret-commands +
#                              packs/*/secret-commands of the harness given to cred_load) shows it; 1 if its
#                              output ends on the screen, in a file or in a reader (sets CRED_HIT to the line of
#                              the list and CRED_WHAT). Needs cred_load.
#
# What counts as reading (the rule is: read or copy, no; use, yes): a credential path given to a reader (cat, grep,
# cp, curl -T…, python -c…; list in the readers files), read with '<', or sent as '@path' / 'file://path'.
# Using it (ssh -i, --kubeconfig, KUBECONFIG=, source .env), listing it or changing its mode is allowed.
# Guards against mistakes, not against an adversary: a reader missing from the list, a script that opens the
# file itself, or a path built in a variable is not seen (the strict profile's sandbox covers those).
# The globs of cred_patterns/cred_load turn 'set -f' callers' globbing on for the loop and restore it.

_cred_files() { # $1 harness, $2 core file name, $3 pack file name -> existing files, one per line
  local f restore=0
  case $- in *f*) restore=1; set +f ;; esac
  [ -f "$1/hooks/credential-guard/$2" ] && printf '%s\n' "$1/hooks/credential-guard/$2"
  for f in "$1"/packs/*/"$3"; do [ -f "$f" ] && printf '%s\n' "$f"; done
  [ "$restore" = 0 ] || set -f
  return 0
}

_cred_lines() { # files on stdin -> their lines without comments, blank lines and trailing spaces
  local f line
  while IFS= read -r f; do
    while IFS= read -r line || [ -n "$line" ]; do
      line="${line%%[[:space:]]#*}"; line="${line%"${line##*[![:space:]]}"}"
      case "$line" in ''|'#'*) continue ;; esac
      printf '%s\n' "$line"
    done < "$f"
  done
}

cred_patterns() { _cred_files "$1" credential-files credential-files | _cred_lines; }

cred_read_rules() {
  cred_patterns "$1" | while IFS= read -r p; do
    case "$p" in
      '~/'*) printf 'Read(%s)\n' "$p" ;;
      '**/'*) printf 'Read(//%s)\n' "$p" ;;
    esac
  done | jq -R . | jq -s 'reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end)'
}

cred_load() {
  local l a
  CRED_PATTERNS=() CRED_READERS=() CRED_ANCHORS=""
  while IFS= read -r l; do
    CRED_PATTERNS+=("$l")
    # Anchor: a fixed piece every path that matches the pattern contains, for the sink's quick filter.
    # ~/<x>: its first component (.aws, .ssh, .netrc); **/<name>: the name up to its first glob (.env, .key)
    case "$l" in
      '~/'*) a="${l#\~/}"; a="${a%%/*}" ;;
      *) a="${l#\*\*/}"; a="${a#\*}"; a="${a%%[\*\?\[]*}" ;;
    esac
    case "$a" in *[\*\?\[]*) a="" ;; esac
    if [ -n "$a" ]; then CRED_ANCHORS="$CRED_ANCHORS$a"$'\n'; else CRED_ANCHORS="$CRED_ANCHORS*"$'\n'; fi
  done < <(cred_patterns "$1")
  while IFS= read -r l; do CRED_READERS+=("$l"); done < <(_cred_files "$1" readers credential-readers | _cred_lines)
  CRED_HARNESS="$1"   # its secret-commands lists: picked by cred_check_line, used by sec_check_line
}

_cred_has_glob() { case "$1" in *[\*\?\[]*) return 0 ;; esac; return 1; }

cred_match() {
  local n="$1" lit="${2-}" p x base sample h='/~HOME~/'
  # shellcheck disable=SC2088,SC2016  # literal "~/", "$HOME" and "${HOME}" as typed in a command
  case "$n" in
    '~'|'$HOME'|'${HOME}'|"$HOME") n="${h%/}" ;;
    '~/'*) n="$h${n#\~/}" ;;
    '$HOME/'*) n="$h${n#\$HOME/}" ;;
    '${HOME}/'*) n="$h${n#\$\{HOME\}/}" ;;
    "$HOME/"*) n="$h${n#"$HOME"/}" ;;
  esac
  while [ "${n%/}" != "$n" ] && [ "$n" != / ]; do n="${n%/}"; done
  base="${n##*/}"
  for p in ${CRED_PATTERNS[@]+"${CRED_PATTERNS[@]}"}; do
    case "$p" in
      '~/'*)
        x="${p#\~/}"
        # shellcheck disable=SC2053  # the pattern is a glob on purpose
        if [[ "$n" == $h$x || "$n" == */$x || "$n" == $x ]]; then CRED_HIT="$p"; return 0; fi
        # a directory that holds it (~/.aws, ~/, .ssh from the home directory): reading it reads the file
        case "$h$x" in "$n"/*) CRED_HIT="$p"; return 0 ;; esac
        case "$x" in "$n"/*) CRED_HIT="$p"; return 0 ;; esac
        # a glob in the command that would reach the file: ~/.aws/*, /home/u/.ssh/id_*; not one that starts with
        # a glob (*/*), which would match anything
        if [ -z "$lit" ] && _cred_has_glob "$n" && ! _cred_has_glob "${n:0:1}"; then
          sample="${x//\*/x}"
          # shellcheck disable=SC2053
          if [[ "$h$sample" == $n || "$sample" == $n || "/u/$sample" == $n ]]; then CRED_HIT="$p"; return 0; fi
        fi ;;
      '**/'*)
        x="${p#\*\*/}"
        # shellcheck disable=SC2053
        if [[ "$base" == $x ]]; then CRED_HIT="$p"; return 0; fi
        case "$base" in *[!\*\?]*) ;; *) continue ;; esac   # a bare '*' or '?*' names no file in particular
        if [ -z "$lit" ] && _cred_has_glob "$base"; then
          sample="${x//\*/x}"
          # shellcheck disable=SC2053
          if [[ "$sample" == $base ]]; then CRED_HIT="$p"; return 0; fi
        fi ;;
    esac
  done
  return 1
}

# The command line is read by the common parser (hooks/lib/cmdparse.awk) with the sink
# hooks/credential-guard/cred-sink.awk, which prints, per simple command, its words and the path-like pieces of
# each ('W', 'C', 'S'), per target of '<' ('R') and the secret-commands candidates ('K'); its header has the
# format. The wrappers (sudo, timeout, xargs…) are already dropped and the commands that run a text (bash -c,
# eval, ssh host '…', $(…), find -exec…) come as simple commands of their own.
# shellcheck source=hooks/lib/cmdparse.sh
. "$(dirname "${BASH_SOURCE[0]}")/cmdparse.sh"
_CRED_SINK="$(cd "$(dirname "${BASH_SOURCE[0]}")/../credential-guard" && pwd)/cred-sink.awk"

# Is the simple command in _CW (from index $1) a reader? Reader lines: '<command>' or '<command> <word>'
# (a reader only when <word> is one of its arguments). python3.12 also matches 'python'.
_cred_is_reader() {
  local s="$1" cmd="${_CW[$1]##*/}" cmd2 r rc rw k j
  cmd2="${cmd%%[0-9.]*}"
  for ((k = 0; k < ${#CRED_READERS[@]}; k++)); do
    r="${CRED_READERS[$k]}"; rc="${r%% *}"; rw="${r#* }"; [ "$rw" = "$r" ] && rw=""
    [ "$rc" = "$cmd" ] || [ "$rc" = "$cmd2" ] || continue
    [ -z "$rw" ] && return 0
    for ((j = s + 1; j < ${#_CW[@]}; j++)); do [ "${_CW[$j]}" = "$rw" ] && return 0; done
  done
  return 1
}

_cred_has_word() { # 0 if a word of _CW is one of $@ or starts with one of them followed by '.' or '=' (-i.bak)
  local k w o
  for ((k = 0; k < ${#_CW[@]}; k++)); do
    w="${_CW[$k]}"
    for o in "$@"; do case "$w" in "$o"|"$o".*|"$o"=*) return 0 ;; esac; done
  done
  return 1
}

_cred_join() { # $1 first index: words of _CW from there, joined by spaces
  local out="" k
  for ((k = $1; k < ${#_CW[@]}; k++)); do out="$out ${_CW[$k]}"; done
  printf '%s' "${out# }"
}

# Evaluates one simple command (_CW words, _CI/_CF/_CP/_CL candidates). 1 = reads a credential.
_cred_segment() {
  local s=0 cmd k i reader=-1 lit
  cmd="${_CW[0]-}"; cmd="${cmd##*/}"
  for ((i = 0; i < ${#_CP[@]}; i++)); do
    # A quoted glob is text (grep -o 'x.*'), except in the remote path of a copy (scp 'host:~/.ssh/id_*' .):
    # the remote shell expands it
    lit=""; [ "${_CL[$i]-}" = l ] && lit=1
    case "$cmd" in scp|sftp|rsync) case "${_CW[${_CI[$i]}]-}" in *:*) lit="" ;; esac ;; esac
    cred_match "${_CP[$i]}" "$lit" || continue
    case "${_CF[$i]}" in
      s) CRED_WHAT="sent as @file or file://"; return 1 ;;
    esac
    k="${_CI[$i]}"
    [ "$k" -gt "$s" ] || continue
    # scp/sftp/rsync: the identity key (-i, -o IdentityFile=…, -e "ssh -i …") is a use, not a copy
    case "$cmd" in scp|sftp|rsync)
      case "${_CW[$((k - 1))]-}" in -i|-e|-o|-F|-J) continue ;; esac
      case "${_CW[$k]}" in --rsh=*|-i*|-o*) continue ;; esac ;;
    esac
    # The destination of a copy is written, not read (cp .env.example .env); sed -i edits without showing
    case "$cmd" in
      cp|scp|rsync) [ "$k" = $((${#_CW[@]} - 1)) ] && continue ;;
      dd) case "${_CW[$k]}" in of=*) continue ;; esac ;;
      sed) _cred_has_word -i --in-place && continue ;;
    esac
    if [ "$reader" = -1 ]; then if _cred_is_reader "$s"; then reader=1; else reader=0; fi; fi
    [ "$reader" = 1 ] && { CRED_WHAT="given to '$cmd'"; return 1; }
  done
  return 0
}

cred_check_line() {
  local kind a b c d out files=""
  local _CW=() _CI=() _CF=() _CP=() _CL=()
  _sec_files; files="$_SEC_FILES"; SEC_LINES=(); SEC_PICKED="$1"; SEC_OUT=""; SEC_FAILED=0
  # A parser that fails must not look like a line with nothing in it: the caller blocks (CRED_WHAT says why)
  if ! out="$(printf '%s\n' "$1" | CMDP_ROUTE=1 SEC_FILES="$files" CRED_ANCHORS="$CRED_ANCHORS" CRED_HOME="$HOME" cmdparse_run "$_CRED_SINK" 2>/dev/null)"; then
    SEC_FAILED=1; CRED_HIT="(none)"; CRED_WHAT="the command could not be parsed by awk on this machine, so it is blocked"; return 1
  fi
  SEC_OUT="$out"
  while IFS=$'\t' read -r kind a b c d; do
    case "$kind" in
      B) CRED_HIT="(none)"; CRED_WHAT="$a"; return 1 ;;
      K) SEC_LINES+=("$a") ;;
      N) ;;   # the routing: sec_check_line reads it from SEC_OUT
      W) _CW[a]="$b" ;;
      C) _CI+=("$a"); _CF+=("$b"); _CP+=("$c"); _CL+=("$d") ;;
      R) # a target of '<': read, whatever the command
        local rlit=""; [ "$c" = l ] && rlit=1
        if cred_match "$b" "$rlit"; then
          case "$a" in s) CRED_WHAT="sent as @file or file://" ;; *) CRED_WHAT="read with '<'" ;; esac
          return 1
        fi ;;
      S) _cred_segment || return 1; _CW=() _CI=() _CF=() _CP=() _CL=() ;;
    esac
  done <<<"$out"
  return 0
}

# --- Commands that print a secret (the rule is: show, no; use, yes): where does their output go?
# The same awk run that finds the credential paths also reports, per simple command, 'N<TAB>node<TAB>parent<TAB>
# kept<TAB>out' (the format is in the header of hooks/lib/cmdparse.awk): where its standard output goes (the screen,
# a file, /dev/null, piped into a node, the word of the node that holds it as $(…), or where the command that runs
# it goes, for bash -c, eval, ssh…) and whether it is a VAR=$(…) kept in a variable. The prefixes (sudo -u x, VAR=,
# timeout 5…) are already dropped from the words. cred_check_line keeps that output in SEC_OUT and sec_check_line
# follows it for the commands of the secret-commands lists.

_sec_load() { # SEC_OUT -> _SN (the nodes), _SP parent, _SK kept, _SO out, _SW words (node * 100000 + index), _SNW count
  local kind a b c d node=0
  while IFS=$'\t' read -r kind a b c d; do
    case "$kind" in
      N) node="$a"; _SN+=("$a"); _SP[a]="$b"; _SK[a]="$c"; _SO[a]="$d" ;;
      W) _SW[node * 100000 + a]="$b"; _SNW[node]=$((a + 1)) ;;
    esac
  done <<<"$SEC_OUT"
}

_sec_words() { # $1 node -> _CW (its words, the command first: the parser has dropped sudo, VAR=…) and _SEC_S=0
  local n="$1" k m="${_SNW[$1]:-0}"
  _CW=(); _SEC_S=0
  for ((k = 0; k < m; k++)); do _CW[k]="${_SW[$((n * 100000 + k))]-}"; done
}

_sec_files() { # -> _SEC_FILES: the secret-commands files of the core and the packs of CRED_HARNESS, one per line
  local h="${CRED_HARNESS:-.}" f restore=0
  _SEC_FILES=""
  case $- in *f*) restore=1; set +f ;; esac
  [ -f "$h/hooks/credential-guard/secret-commands" ] && _SEC_FILES="$h/hooks/credential-guard/secret-commands"$'\n'
  for f in "$h"/packs/*/secret-commands; do [ -f "$f" ] && _SEC_FILES="$_SEC_FILES$f"$'\n'; done
  [ "$restore" = 0 ] || set -f
  return 0
}

_sec_is_secret() { # _CW/_SEC_S of a node -> 0 if it is one of SEC_LINES (CRED_HIT = the line)
  local cmd="${_CW[$_SEC_S]-}" k m j found f
  cmd="${cmd##*/}"; [ -n "$cmd" ] || return 1
  for ((k = 0; k < ${#SEC_LINES[@]}; k++)); do
    # shellcheck disable=SC2053  # the list holds globs on purpose
    [[ "$cmd" == ${SEC_LINES[$k]%% *} ]] || continue
    read -r -a f <<<"${SEC_LINES[$k]}"
    found=1
    for ((m = 1; m < ${#f[@]}; m++)); do
      found=0
      for ((j = _SEC_S + 1; j < ${#_CW[@]}; j++)); do
        # shellcheck disable=SC2053
        if [[ "${_CW[$j]}" == ${f[$m]} ]]; then found=1; break; fi
      done
      [ "$found" = 1 ] || break
    done
    if [ "$found" = 1 ]; then CRED_HIT="${SEC_LINES[$k]}"; return 0; fi
  done
  return 1
}

_sec_carrier() { # $1 node -> 0 if it passes the secret on to its output: a reader (cat, jq, base64, sed…),
  # echo, printf or tee. _SEC_CMD = its name; _SEC_TEE = 1 if it is tee writing a file
  local k
  _sec_words "$1"; _SEC_TEE=0; _SEC_CMD="${_CW[$_SEC_S]-}"; _SEC_CMD="${_SEC_CMD##*/}"
  case "$_SEC_CMD" in
    '') return 1 ;;
    echo|printf) return 0 ;;
    tee)
      for ((k = _SEC_S + 1; k < ${#_CW[@]}; k++)); do
        case "${_CW[$k]}" in -*|/dev/null|/dev/stdout|/dev/stderr) ;; *) _SEC_TEE=1 ;; esac
      done
      return 0 ;;
  esac
  _cred_is_reader "$_SEC_S"
}

_sec_flow() { # $1 node whose output carries a secret -> 0 used (a tool that is not a reader, a variable,
  # /dev/null); 1 shown or written: on the screen, to a file, or through a reader/echo/tee. Sets CRED_WHAT.
  local n="$1" o p via="" hops=0
  while :; do
    # a node without routing, an unknown value or a loop is not followed: shown, so blocked (fail closed)
    o="${_SO[$n]--}"; hops=$((hops + 1))
    [ "$hops" -le 64 ] || o="?"
    case "$o" in
      0) return 0 ;;
      '>')
        if [ -n "$via" ]; then CRED_WHAT="written to a file through '$via'"; else CRED_WHAT="written to a file"; fi
        return 1 ;;
      '|'*)
        n="${o#|}"
        _sec_carrier "$n" || return 0
        if [ "$_SEC_TEE" = 1 ]; then CRED_WHAT="written to a file by 'tee'"; return 1; fi
        via="$_SEC_CMD"; continue ;;
      '@'*) n="${o#@}"; continue ;;   # a text run by bash -c, eval, ssh…: out where the command that runs it goes
      -|'')
        if [ -n "$via" ]; then CRED_WHAT="shown through '$via'"; else CRED_WHAT="shown on the screen"; fi
        return 1 ;;
      w) ;;
      *) CRED_WHAT="where its output goes could not be followed, so blocked"; return 1 ;;
    esac
    # w: the word of the parent. VAR=$(…) before the command is kept in a variable (TOKEN=$(…) echo done shows
    # nothing). After it, the command decides: export/local VAR=$(…) are not carriers, echo VAR=$(…) is
    p="${_SP[$n]-0}"
    [ "$p" -gt 0 ] 2>/dev/null || { CRED_WHAT="where its output goes could not be followed, so blocked"; return 1; }
    [ "${_SK[$n]-0}" != 1 ] || return 0
    _sec_carrier "$p" || return 0
    if [ "$_SEC_TEE" = 1 ]; then CRED_WHAT="written to a file by 'tee'"; return 1; fi
    via="$_SEC_CMD"; n="$p"
  done
}

sec_check_line() {
  local n
  # The candidate lines (SEC_LINES) and the routing (SEC_OUT) come from cred_check_line of this same line, which
  # reads the lists in the awk it runs anyway: no process of its own. The lines run by bash -c, eval or ssh are
  # part of it.
  if [ "${SEC_PICKED-}" != "$1" ]; then cred_check_line "$1" || true; fi
  if [ "${SEC_FAILED-0}" = 1 ]; then CRED_HIT="(none)"; CRED_WHAT="not parsed by awk on this machine, so blocked"; return 1; fi
  [ "${#SEC_LINES[@]}" -gt 0 ] || return 0
  local _SW=() _SNW=() _SP=() _SK=() _SO=() _SN=() _CW=() _SEC_S=0 _SEC_CMD="" _SEC_TEE=0
  _sec_load
  for n in ${_SN[@]+"${_SN[@]}"}; do
    _sec_words "$n"
    _sec_is_secret || continue
    _sec_flow "$n" || return 1
  done
  return 0
}
