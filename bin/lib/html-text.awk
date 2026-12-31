# The text of an HTML page or fragment, without tags, scripts, styles or menus. When it has an <article> or a <main>, only
# what is inside. Works with gawk, mawk and the awk of macOS.
BEGIN { RS = "<" }
NR == 1 { out = $0; next }
{
  i = index($0, ">"); name = i ? substr($0, 1, i - 1) : $0; rest = i ? substr($0, i + 1) : ""
  sub(/[ \t\r\n].*$/, "", name); sub(/(.)\/$/, "&", name); name = tolower(name)
  if (skip != "") { if (name == "/" skip) { skip = ""; out = out " " rest } next }
  if (name ~ /^(script|style|nav|header|footer|svg|noscript|template|form)$/) { skip = name; next }
  if ((name == "article" || name == "main") && !body) { body = 1; out = "" }
  if ((name == "/article" || name == "/main") && body == 1) { body = 2 }
  if (body == 2) next
  if (length(out) < 40000) out = out (name ~ /^\/?(a|b|i|em|strong|code|span)$/ ? "" : " ") rest
}
END { gsub(/[ \t\r\n]+/, " ", out); print out }
