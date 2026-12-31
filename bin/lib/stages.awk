# The "Stages" section of a ROADMAP, shared by bin/board and bin/check-work (one parser, one format):
#   1. **name** — goal: 7.1, 7.2       numbered: the path, in order
#   - **name** — goal: 5.9             bulleted: a group outside that order
# The ids follow the last ": " of the item; an item may continue on indented lines (a bullet
# under it is a note and is left out). The caller sets `stageword`
# (the heading word of the repository language; "Stages" and "Etapas" are always read), passes the lines of the
# section to stage_line(), calls stage_flush() when the section or the file ends, and defines
# stage_out(ordered, name, goal, ids joined by \037).
function stage_heading(h) { return (h == "Stages" || h == "Etapas" || (stageword != "" && h == stageword)) }
function stage_trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
function stage_flush(   t, name, rest, ids, out, p, q, last, n, a, i, x) {
  t = stage_buf; stage_buf = ""
  if (!match(t, /^\*\*[^*]+\*\*/)) return
  name = substr(t, 3, RLENGTH - 4); rest = substr(t, RLENGTH + 1)
  p = 0; last = 0
  while ((q = index(substr(rest, p + 1), ": ")) > 0) { p += q; last = p }
  ids = ""
  if (last > 0) { ids = substr(rest, last + 2); rest = substr(rest, 1, last - 1) }
  rest = stage_trim(rest); sub(/^(-|—|–)[ \t]*/, "", rest)
  out = ""; n = split(ids, a, ",")
  for (i = 1; i <= n; i++) {
    x = stage_trim(a[i]); sub(/\.$/, "", x); sub(/[ \t]+\(.*$/, "", x)   # "7.3 (optional)" is 7.3
    if (x ~ /^[0-9]+(\.[0-9]+)*$/) out = out (out == "" ? "" : "\037") x
  }
  stage_out(stage_ordered, stage_trim(name), stage_trim(rest), out)
}
function stage_line(line,   n) {   # stage_flush() matches too: RLENGTH is kept in n
  sub(/\r$/, "", line)
  if (match(line, /^[0-9]+[.)][ \t]+/)) { n = RLENGTH; stage_flush(); stage_ordered = 1; stage_buf = substr(line, n + 1) }
  else if (match(line, /^[-*][ \t]+/)) { n = RLENGTH; stage_flush(); stage_ordered = 0; stage_buf = substr(line, n + 1) }
  else if (line ~ /^[ \t]+[-*][ \t]/) return   # a note under a stage is not part of it
  else if (stage_buf != "" && line ~ /^[ \t]+[^ \t]/) stage_buf = stage_buf " " stage_trim(line)
  else stage_flush()
}
