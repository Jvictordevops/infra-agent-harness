# Sink of credential-guard for hooks/lib/cmdparse.awk: which words of each simple command could be a credential
# path. It does not decide: hooks/lib/credentials.sh does (cred_match, readers, copies). Output, one line each:
#   W<TAB>index<TAB>word            a word of the simple command (0 = the command), then, per path-like piece of
#   C<TAB>index<TAB>flag<TAB>piece<TAB>lit
#                                   it that could be a credential: flag s = sent as @path or file://path, - =
#                                   plain; lit l = its * ? [ were all quoted or escaped (plain text, not a glob)
#   S                               the end of the simple command
#   R<TAB>flag<TAB>piece<TAB>lit    a piece of the target of '<' (read), same fields: blocks on its own
#   N<TAB>node<TAB>par<TAB>kept<TAB>out
#                                   the routing of a simple command (before its W lines; the format is in the header
#                                   of hooks/lib/cmdparse.awk): where its output goes, for the secret-commands check
#   K<TAB>line                      a line of the secret-commands files (SEC_FILES) whose anchor is in the
#                                   command line (sec_check_line looks only at those)
# The first argument of jq is a program, not a path: it is not reported (jq '.key' is not a *.key file). The
# files it reads still are (jq . f, jq -f f, jq --rawfile n f). The program of sed can read files (1r f, R f) or
# run commands (e), so it is reported, except when it is one substitution and nothing else (sed "s|$HOME|~|"):
# that only changes text. yq is not exempt: load("…").
# Environment: CRED_ANCHORS (one per line), CRED_HOME, SEC_FILES (one path per line).

# Quick filter: only pieces that could be a credential path go to the shell side (an unquoted glob in raw, a bare
# home directory, or an anchor of a pattern inside). An anchor "*" (a pattern with no fixed piece) lets
# everything through. A ~ typed inside quotes (or escaped) is text, as the shell does not expand it there
# (grep '~' f, awk '$1 ~ /x/'): the parser marks it \004 in raw, like a quoted * ? [.
function maybe(p, raw,   i) {
  sub(/\/+$/, "", p)
  if (raw ~ /[*?[]/ || (p == "~" && index(raw, "\004") == 0) || p == "$HOME" || p == "${HOME}" || p == home) return 1
  for (i = 1; i <= nanch; i++) if (anch[i] == "*" || index(p, anch[i]) > 0) return 1
  return 0
}
# The anchors come in the environment: the awk of macOS refuses a newline in a -v value
BEGIN { home = ENVIRON["CRED_HOME"]; nanch = split(ENVIRON["CRED_ANCHORS"], anch, "\n"); if (anch[nanch] == "") nanch-- }

# 1 if t is one sed substitution and nothing else: s, a delimiter, two parts and flags that only choose what to
# replace or print. Not with the flags e (runs the result) or w (writes a file), an address, or a second command.
function only_subst(t,   d, i, c, k) {
  if (t !~ /^s[^A-Za-z0-9\\ \t]/ || t ~ /\n/) return 0
  d = substr(t, 2, 1); k = 0
  for (i = 3; i <= length(t); i++) {
    c = substr(t, i, 1)
    if (c == "\\") i++
    else if (c == d && ++k == 2) return substr(t, i + 1) ~ /^[gpIiMm0-9]*$/
  }
  return 0
}
# The programs of sed: every -e, or the first positional when there is no -e or -f
function sed_programs(n, V,   j, w, first, given, rest) {
  first = given = rest = 0
  for (j = 2; j <= n; j++) {
    w = V[j]
    if (rest || w !~ /^-./) { if (!first) first = j; continue }
    if (w == "--") { rest = 1; continue }
    if (w ~ /^-[nErsuz]*e$/ || w == "--expression") { given = 1; j++; if (j <= n && only_subst(V[j])) EX[j] = 1; continue }
    if (w ~ /^--expression=/) { given = 1; if (only_subst(substr(w, 14))) EX[j] = 1; continue }
    if (w ~ /^-[nErsuz]*f$/ || w == "--file") { given = 1; j++; continue }
    if (w ~ /^-[nErsuz]*[ef]/ || w ~ /^--/) given = 1   # -es…, -ffile, --file=f and options not known: no exemption
  }
  if (first && !given && only_subst(V[first])) EX[first] = 1
}

# EX[j] = 1 for the words of V[2..n] that are a program and not a path: the one of jq, and those of sed that only
# substitute (sed_programs). In jq, options that take a value are skipped
# (jq: --arg, --argjson, --slurpfile, --rawfile take a name and a value; --indent, -L one; -f/--from-file one,
# and then there is no program among the positionals).
function program_words(b, n, V,   j, w, given) {
  split("", EX); given = 0
  if (b == "sed") sed_programs(n, V)
  if (b != "jq") return
  for (j = 2; j <= n; j++) {
    w = V[j]
    if (w == "--") { if (!given && j < n) EX[j + 1] = 1; return }
    if (w !~ /^-./) { if (!given) EX[j] = 1; return }
    if (w ~ /^--(arg|argjson|slurpfile|rawfile)$/) { j += 2; continue }
    if (w == "--from-file" || w ~ /^-[A-Za-z]*f$/) { given = 1; j++; continue }
    if (w == "--indent" || w == "--library-path" || w ~ /^-[A-Za-z]*L$/) { j++; continue }
  }
}

# The path-like pieces of a word as typed (raw, with its quoted * ? [ ~ as \001-\004): split at the characters that
# separate paths inside a word (a=b:~/.aws/credentials, --opt=@path, "a;b"). Calls report(flag, piece, lit).
function pieces(raw, idx, redir,   t, n, parts, i, p, pr, flag, l) {
  t = raw; gsub(/file:\/\//, "@", t)
  n = split(t, parts, /[ \047"=:,()<>;|&`]/)
  for (i = 1; i <= n; i++) {
    p = parts[i]; flag = redir ? "r" : "-"
    if (substr(p, 1, 1) == "@") { flag = "s"; sub(/^@+/, "", p) }
    pr = unlit(p); l = (p != pr && p !~ /[*?[]/) ? "l" : "-"
    if (pr == "" || !maybe(pr, p)) continue
    if (redir) print "R\t" flag "\t" pr "\t" l
    else print "C\t" idx "\t" flag "\t" pr "\t" l
  }
}

function cmd_seen(d, k, cls, n, V,   j, w) {
  if (k == "deep") hit("A command nested too deeply to inspect.")
  program_words(base(V[1]), n, V)
  for (j = 1; j <= n; j++) {
    w = V[j]; gsub(/[\t\n]/, " ", w)
    print "W\t" (j - 1) "\t" w
    if (!(j in EX)) pieces(VL[j], j - 1, 0)
  }
  print "S"
}
# Only '<' reads. Output targets (> >> &>) and descriptor copies are not arguments.
function cmd_redir(d, kind, target, islit) { if (kind == "in") pieces(islit, -1, 1) }
# Where the output of each simple command goes (the parser reports it with CMDP_ROUTE=1): N<TAB>node<TAB>par<TAB>kept<TAB>out
function cmd_node(id, par, kept, out) { print "N\t" id "\t" par "\t" kept "\t" out }

END {
  # First the lines of the secret-commands files (SEC_FILES, one path per line) whose anchor, their longest
  # piece without * ? [, is in the command line: K<TAB>line
  nsf = split(ENVIRON["SEC_FILES"], sf, "\n")
  for (fi = 1; fi <= nsf; fi++) {
    if (sf[fi] == "") continue
    while ((getline sl < sf[fi]) > 0) {
      sub(/[ \t]+#.*$/, "", sl); sub(/[ \t]+$/, "", sl)
      if (sl == "" || sl ~ /^#/) continue
      sn = split(sl, sw, /[ \t]+/); sbest = ""
      for (sk = 1; sk <= sn; sk++) { sm = split(sw[sk], spc, /[*?[]/); for (sj = 1; sj <= sm; sj++) if (length(spc[sj]) > length(sbest)) sbest = spc[sj] }
      if (index(buf, sbest) > 0) print "K\t" sl
    }
    close(sf[fi])
  }
}
