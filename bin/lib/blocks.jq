# What the guards blocked in the last $window days (input: the array of decision-log objects; vars: $today, $window).
# Used by bin/board (the page) and bin/posture (the per-machine summary).
def isdev: (.cwd // "") as $c
  | ($c | startswith("/tmp/")) or $c == "/tmp" or ($c | test("(^|/)infra-agent-harness(/|$)")) or ($c | test("(^|/)_worktrees(/|$)"));
# the tool a reason names: its last 'quoted' word; the destructive guard names it before the first "-"
def tool: (.reason // "") as $r
  | ([$r | scan("'([^']+)'")] | last // null) as $q
  | if $q != null then $q[0] elif .hook == "block-destructive-platform" then ($r | split("-")[0]) else null end;
# does the command name the credential of the reason ("credential <pattern>: given to ...")? Only its first path piece is looked for
def names($cmd; $pat): ($pat | ltrimstr("~/") | ltrimstr("**/") | split("/")[0] | split("*") | map(select(length > 0)) | first // "") as $k
  | ($k != "" and ($cmd | contains($k)));
def probable_fp: (.reason // "") as $r
  | .hook == "credential-guard" and ($r | test("^credential [^:]+: given to "))
    and (($r | capture("^credential (?<p>[^:]+): given to ").p) as $p | (names((.command // ""); $p) | not));
def rd($sc): map(select(.scope == $sc)) | length;
. as $raw
| ($raw | map(select(type == "object" and (.ts | type) == "string" and (.hook | type) == "string" and .decision == "block"))) as $blk
| ((($today + "T00:00:00Z") | fromdate) - ($window - 1) * 86400 | strftime("%Y-%m-%d")) as $from
| ($blk | map(select(.ts[0:10] >= $from and .ts[0:10] <= $today)
    | . + {scope: (if isdev then "dev" else "real" end), day: .ts[0:10], tool: tool, fp: probable_fp, rkey: (.hook + "\t" + (.reason // ""))})) as $e
| ($e | group_by(.rkey) | map({g: ., real: rd("real"), dev: rd("dev"), first: .[0]})
    | sort_by([-.real, -.dev, .first.reason]) | to_entries
    | map(.value + {id: ((.key + 1) | tostring)})) as $groups
| {
    window_days: $window, from: $from, to: $today,
    total: ($e | length), real: ($e | rd("real")), dev: ($e | rd("dev")),
    by_guard: ($e | group_by(.hook) | map({guard: .[0].hook, real: rd("real"), dev: rd("dev")}) | sort_by([-.real, -.dev, .guard])),
    by_day: ($e | group_by(.day) | map({date: .[0].day, real: rd("real"), dev: rd("dev"),
        guards: (group_by(.hook) | map({key: .[0].hook, value: {real: rd("real"), dev: rd("dev")}}) | from_entries)})),
    reasons: ($groups | map(
        (.g | map(select(.scope == "real")) | group_by(.day) | map({day: .[0].day, n: length}) | sort_by([-.n, .day]) | first) as $pk
        | {id, guard: .first.hook, reason: .first.reason, tool: .first.tool, real, dev,
           last: (.g | map(.day) | max),
           peak: ($pk.n // 0), peak_day: ($pk.day // null), friction: (($pk.n // 0) > 5),
           false_positive: (.g | map(select(.fp)) | length)})),
    commands: ($groups | map({key: .id, value: (.g | sort_by(.ts) | reverse | .[0:5]
        | map({ts, cwd: (.cwd // ""), scope, command: ((.command // "") | tostring | .[0:300])}))}) | from_entries)
  }
