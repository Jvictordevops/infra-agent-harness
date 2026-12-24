# shellcheck shell=bash
# Example pack acmectl (docs/add-a-pack.md): bin/ro validator for 'acmectl', a fictional command of an on-premises
# platform. Sourced by bin/ro, which provides deny, opt_val, opt_once and in_list.
# Allow-list: only the reads named here, and only the option --site. Everything else is refused.
ro_tool acmectl

check_acmectl() {
  local site
  # 1. The command comes first: '<noun> <verb>'. 'secret show' is not here: it prints a secret.
  case "${1-} ${2-}" in
    "project list"|"project show"|"server list"|"server show"|"volume list"|"volume show") shift 2 ;;
    *) deny "acmectl: '${1-} ${2-}' not allowed (project|server|volume list|show, the command first)" ;;
  esac
  # 2. --site is mandatory, given once, and among the allowed ones. RO_CONTEXTS is the list bin/ro already has
  #    for clusters (and passes to --host); empty means any.
  opt_once --site "$@"
  site="$(opt_val --site "$@")" || deny "acmectl: --site is mandatory"
  case "$site" in ''|-*) deny "acmectl: --site needs a value" ;; esac
  in_list "$site" "${RO_CONTEXTS-}" || deny "acmectl: site $site not in RO_CONTEXTS (${RO_CONTEXTS-})"
  # 3. No other option. This also stops shortened options (--si), options that write files or run programs,
  #    and another token or server.
  while [ $# -gt 0 ]; do
    case "$1" in
      --site) shift ;;   # the next word is its value, checked above
      --site=*) ;;
      -*) deny "acmectl: option $1 not allowed" ;;
    esac
    shift
  done
}
