# Items of an RSS or Atom feed, one per line: date (YYYY-MM-DD or empty) TAB link TAB title TAB body, as they are written
# (entities and tags stay). A reader of tags by RS="<", so it needs no XML tool and works with gawk, mawk and the awk of macOS.
BEGIN {
  RS = "<"; split("jan feb mar apr may jun jul aug sep oct nov dec", m, " ")
  for (i = 1; i <= 12; i++) mon[m[i]] = sprintf("%02d", i)
}
function day(s,   p, n, i) {
  if (match(s, /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/)) return substr(s, RSTART, 10)
  n = split(s, p, /[ \t\r\n,]+/)
  for (i = 2; i < n; i++) if (tolower(substr(p[i], 1, 3)) in mon && p[i-1] ~ /^[0-9]+$/ && p[i+1] ~ /^[0-9][0-9][0-9][0-9]$/)
    return p[i+1] "-" mon[tolower(substr(p[i], 1, 3))] "-" sprintf("%02d", p[i-1])
  return ""
}
function flat(s) { gsub(/[\t\r\n]+/, " ", s); gsub(/  +/, " ", s); sub(/^ /, "", s); sub(/ $/, "", s); return s }
function add(s) { if (f != "" && length(v[f]) < 30000) v[f] = v[f] s }
function attr(s, name,   q) {
  if (!match(s, "[ \t\r\n]" name "[ \t\r\n]*=[ \t\r\n]*[\"']")) return ""
  s = substr(s, RSTART + RLENGTH - 1); q = substr(s, 1, 1); s = substr(s, 2)
  return substr(s, 1, index(s, q) - 1)
}
function flush(   d, b) {
  d = v["published"]; if (d == "") d = v["pubdate"]; if (d == "") d = v["dc:date"]; if (d == "") d = v["updated"]
  b = v["content"]
  if (length(v["content:encoded"]) > length(b)) b = v["content:encoded"]
  if (length(v["description"]) > length(b)) b = v["description"]
  if (length(v["summary"]) > length(b)) b = v["summary"]
  print day(d) "\t" flat(v["link"]) "\t" flat(v["title"]) "\t" flat(b)
}
{
  if (cdata) {
    i = index($0, "]]>")
    if (!i) { add("<" $0); next }
    add("<" substr($0, 1, i - 1) substr($0, i + 3)); cdata = 0; next
  }
  if (substr($0, 1, 8) == "![CDATA[") {
    s = substr($0, 9); i = index(s, "]]>")
    if (i) add(substr(s, 1, i - 1) substr(s, i + 3)); else { cdata = 1; add(s) }
    next
  }
  i = index($0, ">"); if (!i) next
  t = substr($0, 1, i - 1); rest = substr($0, i + 1)
  name = t; sub(/[ \t\r\n].*$/, "", name); sub(/\/$/, "", name); name = tolower(name)
  if (name == "item" || name == "entry") { inside = 1; f = ""; split("", v); next }
  if (!inside) next
  if (name == "/item" || name == "/entry") { flush(); inside = 0; f = ""; next }
  if (f != "") { if (name == "/" f) f = ""; else add("<" t ">" rest); next }
  if (name == "link" && attr(" " t, "href") != "") {
    if (v["link"] == "" && (attr(" " t, "rel") == "" || attr(" " t, "rel") == "alternate")) v["link"] = attr(" " t, "href")
    next
  }
  if (name ~ /^(title|link|pubdate|published|updated|dc:date|description|summary|content|content:encoded)$/ && t !~ /\/$/ && v[name] == "") { f = name; add(rest) }
}
