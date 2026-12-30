# One cache file of bin/board-github -> the fields bin/board knows, with their types; anything else is dropped.
# A file of another shape gives nothing. Args: $account, $host ("" = none), $personal (from .harness.conf).
def s: if type == "string" then . else "" end;
def sn: if type == "string" and . != "" then . else null end;
def list: if type == "array" then .[] else empty end;
def one($words): . as $v | if any($words[]; . == $v) then $v else "none" end;
if type != "object" or .schema != 1 then empty else {
  account: $account, host: ($host | sn), personal: $personal,
  at: (.at | sn), ok: (.ok == true), tried_at: (.tried_at | sn), error: (.error | s), branches_at: (.branches_at | sn),
  prs: [ .prs | list
    | select(type == "object" and (.url | type) == "string" and (.url | test("^https://github\\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/pull/[0-9]+$")))
    | {url, repo: (.repo | s), number: (.number | if type == "number" then . else 0 end), title: (.title | s), date: (.date | sn),
       draft: (.draft == true), review: (.review | one(["approved", "changes", "required"])),
       checks: (.checks | one(["ok", "fail", "pending"])), failing: ([.failing | list | strings][0:3]), head: (.head | s)} ],
  branches: [ .branches | list
    | select(type == "object" and (.repo | sn) != null and (.name | sn) != null)
    | {repo, name, date: (.date | sn), subject: (.subject | s), places: [.places | list | strings], unpushed: (.unpushed == true),
       pr: (.pr | if type == "object" and (.number | type) == "number" and (.state == "merged" or .state == "closed")
                  then {number, state} else null end)} ],
  links: (.links | if type == "object" then with_entries(select(.value == "open" or .value == "merged" or .value == "closed")) else {} end)
} end
