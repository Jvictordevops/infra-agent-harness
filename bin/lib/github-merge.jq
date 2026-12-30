# All the cleaned sources (lib/github.jq), in the configured order -> the "github" object of the board, without the
# links to tasks. Nothing when there is no source. The same pull request or branch seen by two accounts is one.
if length == 0 then empty else
  ([.[] | . as $s | .prs[] | . + {account: $s.account, personal: $s.personal}] | group_by(.url) | map(.[0])
    | sort_by([.date // "", .number]) | reverse) as $prs
  | ($prs | map({key: (.repo + " " + .head), value: true}) | from_entries) as $open
  | {
      sources: map({account, host, personal, at, ok, tried_at, error, branches_at}),
      prs: $prs,
      branches: ([.[] | . as $s | .branches[] | . + {account: $s.account, personal: $s.personal}]
        | group_by([.repo, .name])
        | map(. as $g
            | ($g | max_by(.date // "")) as $last
            | $g[0] + {date: $last.date, subject: $last.subject,
                       places: (reduce $g[].places[] as $p ([]; if index([$p]) then . else . + [$p] end)),
                       unpushed: any($g[]; .unpushed), pr: ([$g[].pr | select(. != null)] | first // null)})
        | map(select($open[.repo + " " + .name] != true))
        | map(.url = (if .places | index(["github"]) then "https://github.com/" + .repo + "/tree/" + (.name | split("/") | map(@uri) | join("/")) else null end))
        | sort_by([.date // "", .repo, .name]) | reverse),
      links: (. as $all
        | (reduce ($all | sort_by(.at // "") | .[].links) as $l ({}; . + $l))
          + ([$all[].links | to_entries[] | select(.value == "merged")] | from_entries))
    }
end
