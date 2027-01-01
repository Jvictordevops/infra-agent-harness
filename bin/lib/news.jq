# One news file (board/news.json, written by bin/board-news) and $sites (of the topics file) cleaned for the page: only known fields, with their type and
# length, and only https links. Anything else gives nothing.
def s($n): if type == "string" then gsub("[\\x00-\\x1f\\x7f]+"; " ") | .[0:$n] else "" end;
def day: if type == "string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}$") then . else null end;
def https: type == "string" and test("^https://[^\\s<>\"]+$");
def list: if type == "array" then .[] else empty end;
select(type == "object" and .schema == 1 and (.items | type) == "array")
| {at: (.at | if type == "string" then .[0:25] else null end), ok: (.ok == true), error: (.error | s(200)),
   failed: [.sources.failed | list | s(80)],
   sites: [$sites | list | select(type == "object" and (.url | https)) | {name: (.name | s(60)), url, about: (.about | s(160))} | select(.name != "")][0:12],
   topics: [.topics | list | select(type == "object" and (.id | type) == "string") | {id: (.id | s(40)), name: (.name | s(60))}],
   items: [.items | list | select(type == "object" and (.key | https)) | {key, topic: (.topic | s(40)), date: (.date | day), source: (.source | s(80)), added: (.added | day),
     title: (.title | s(200)), what: (.what | s(900)), you: (.you | s(700)), catch: (.catch | s(500)), first: (.first | s(500)),
     maturity: (.maturity as $m | if ["stable", "preview", "experimental"] | index([$m]) then $m else "unknown" end),
     kind: (if .kind == "poc" then "poc" else "inv" end), overlaps: (.overlaps | s(80) | if . == "" then null else . end)} | select(.title != "")],
   titles: [.titles | list | select(type == "object" and (.key | https)) | {key, topic: (.topic | s(40)), title: (.title | s(240)), date: (.date | day), source: (.source | s(80))} | select(.title != "")]}
