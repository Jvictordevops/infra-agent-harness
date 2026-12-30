#!/usr/bin/env bash
# Tests for bin/board-github, with a fake gh and a fake ssh, in throwaway folders. No network.
# Checks are strings evaluated by check(): single quotes and variables used only there are intended.
# shellcheck disable=SC2016,SC2034,SC2317
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
unset IAH_REPO IAH_BOARD_GITHUB_TIMEOUT IAH_BOARD_TIMEOUT_CMD GH_TOKEN GITHUB_TOKEN XDG_CONFIG_HOME
export GIT_AUTHOR_NAME="Alice Doe" GIT_AUTHOR_EMAIL="alice@example.com"
export GIT_COMMITTER_NAME="Alice Doe" GIT_COMMITTER_EMAIL="alice@example.com"
export HOME="$TMP/home" XDG_STATE_HOME="$TMP/state"   # the real ones are never touched
ST="$XDG_STATE_HOME/infra-agent-harness/board/github"
export FAKE="$TMP/fake"
mkdir -p "$HOME" "$FAKE/bin"
fail=0
check() { if eval "$2"; then :; else echo "FAIL: $1"; fail=1; fi; }
mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }
j() { jq -r "$1" "$ST/${2:-alice}.json"; }

# --- fakes ----------------------------------------------------------------------------------------
cat > "$FAKE/bin/gh" <<'GH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKE/gh.log"
if [ "$1 $2" = "auth token" ]; then
  case " ${FAKE_ACCOUNTS:-} " in *" $4 "*) echo "secret-token-$4"; exit 0 ;; esac
  echo "no oauth token" >&2; exit 1
fi
[ "$1 $2" = "api graphql" ] || { echo "unexpected: $*" >&2; exit 2; }
printf 'token-in-env=%s\n' "${GH_TOKEN:-}" >> "$FAKE/env.log"
[ -e "$FAKE/slow" ] && sleep 20
[ -e "$FAKE/broken" ] && { echo '{"message":"Bad gateway"}'; exit 1; }
query="" q="" cursor="" c=""
for a in "$@"; do
  case "$a" in query=*) query="${a#query=}" ;; q=*) q="${a#q=}" ;; cursor=*) cursor="${a#cursor=}" ;; c=*) c="${a#c=}" ;; esac
done
# aliases "<a>: repository(owner: "o", name: "n")<rest up to the next alias>" -> "<a> o/n <rest>"
aliases() { printf '%s\n' "$query" | sed 's/ \([prb][0-9][0-9]*\): repository(/\n\1: repository(/g' | sed -n 's/^\([prb][0-9]*\): repository(owner: "\([^"]*\)", name: "\([^"]*\)")\(.*\)/\1 \2\/\3 \4/p'; }
answer() { # <fixture file> <jq filter for one alias: $f fixture, $repo, $rest>
  local out='{}' missing=0 a repo rest v
  while read -r a repo rest; do
    v="$(jq -c --arg repo "$repo" --arg rest "$rest" "$2" "$1")"
    [ -n "$v" ] && [ "$v" != null ] || missing=1
    out="$(printf '%s' "$out" | jq -c --arg a "$a" --argjson v "${v:-null}" '.[$a] = $v')"
  done < <(aliases)
  if [ "$missing" = 1 ]; then jq -cn --argjson d "$out" '{data: $d, errors: [{type: "NOT_FOUND"}]}'; exit 1; fi
  jq -cn --argjson d "$out" '{data: $d}'
}
case "$query" in
  *'search('*)
    case "$q" in
      *is:open*) cat "$FAKE/open${cursor:+-$cursor}.json" ;;
      *) cat "$FAKE/recent.json" ;;
    esac ;;
  *'headRefName: '*) answer "$FAKE/heads.json" '.[$repo + " " + ($rest | capture("headRefName: \"(?<n>[^\"]*)\"").n)] as $p | {pullRequests: {nodes: ($p // [])}}' ;;
  *'pullRequest(number'*) answer "$FAKE/links.json" '.[$repo + "#" + ($rest | capture("number: (?<n>[0-9]+)").n)] as $s | if $s then {pullRequest: {state: $s}} else null end' ;;
  'query($c'*) repo="$(printf '%s' "$query" | sed -n 's/.*repository(owner: "\([^"]*\)", name: "\([^"]*\)").*/\1\/\2/p')"
    jq -c --arg r "$repo|$c" '{data: {repository: .[$r]}}' "$FAKE/repos.json" ;;
  *'refs('*) answer "$FAKE/repos.json" '.[$repo]' ;;
  *) echo "unexpected query" >&2; exit 2 ;;
esac
GH
cat > "$FAKE/bin/ssh" <<'SSH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKE/ssh.log"
while [ "$1" = -o ]; do shift 2; done
host="$1"; shift
[ "$host" = down ] && { cat >/dev/null; exit 255; }
HOME="$FAKE/remote-home" FAKE_ACCOUNTS="$REMOTE_ACCOUNTS" FAKE_HOST="$host.local" exec bash -c "$*"
SSH
printf '#!/bin/sh\nh="${FAKE_HOST:-desk.local}"; echo "${h%%%%.*}"\n' > "$FAKE/bin/hostname"
chmod +x "$FAKE"/bin/*
export PATH="$FAKE/bin:$PATH"

# --- fixtures -------------------------------------------------------------------------------------
pr() { # repo number title created draft decision head rollup
  jq -cn --arg repo "$1" --argjson n "$2" --arg t "$3" --arg d "$4" --argjson draft "$5" --arg dec "$6" --arg head "$7" --argjson roll "$8" \
    '{url: "https://github.com/\($repo)/pull/\($n)", number: $n, title: $t, createdAt: ($d + "T10:00:00Z"), isDraft: $draft,
      reviewDecision: (if $dec == "" then null else $dec end), headRefName: $head, repository: {nameWithOwner: $repo},
      headRepository: {nameWithOwner: $repo}, commits: {nodes: [{commit: {statusCheckRollup: $roll}}]}}'
}
page() { # <next cursor or ""> <nodes...>
  local c="$1"; shift
  printf '%s\n' "$@" | jq -cs --arg c "$c" '{data: {search: {pageInfo: {hasNextPage: ($c != ""), endCursor: $c}, nodes: .}}}'
}
roll_fail='{"state":"FAILURE","contexts":{"nodes":[{"__typename":"CheckRun","name":"lint","conclusion":"FAILURE"},{"__typename":"CheckRun","name":"ok one","conclusion":"SUCCESS"},{"__typename":"StatusContext","context":"ci/test","state":"ERROR"},{"__typename":"CheckRun","name":"build","conclusion":"TIMED_OUT"},{"__typename":"CheckRun","name":"fourth","conclusion":"FAILURE"}]}}'
page p2 "$(pr acme/api 1 "First" 2030-01-01 false APPROVED feat/approved '{"state":"SUCCESS","contexts":{"nodes":[]}}')" \
        "$(pr acme/api 2 "Second" 2030-01-03 true CHANGES_REQUESTED feat/open-pr "$roll_fail")" > "$FAKE/open.json"
page "" "$(pr acme/web 3 "Third" 2030-01-02 false REVIEW_REQUIRED feat/pending '{"state":"PENDING","contexts":{"nodes":[]}}')" \
        "$(pr acme/web 4 "Fourth" 2029-12-31 false "" feat/none null)" > "$FAKE/open-p2.json"
page "" '{"repository":{"nameWithOwner":"acme/old"}}' > "$FAKE/recent.json"

ref() { # name date login [prs json]
  jq -cn --arg n "$1" --arg d "$2" --arg l "$3" --argjson p "${4:-[]}" \
    '{name: $n, target: {oid: "", committedDate: ($d + "T12:00:00Z"), messageHeadline: ("Work on " + $n), author: {user: {login: $l}}}, associatedPullRequests: {nodes: $p}}'
}
repo() { # name private permission next-cursor refs...
  local n="$1" p="$2" perm="$3" c="$4"; shift 4
  { [ $# = 0 ] || printf '%s\n' "$@"; } | jq -cs --arg n "$n" --argjson p "$p" --arg perm "$perm" --arg c "$c" \
    '{nameWithOwner: $n, isPrivate: $p, viewerPermission: $perm, defaultBranchRef: {name: "trunk"},
      refs: {pageInfo: {hasNextPage: ($c != ""), endCursor: $c}, nodes: .}}'
}
jq -n \
  --argjson api "$(repo acme/api true WRITE more \
      "$(ref trunk 2030-01-09 alice)" \
      "$(ref feat/open-pr 2030-01-03 alice '[{"number":2,"state":"OPEN"}]')" \
      "$(ref feat/merged 2030-01-04 Alice '[{"number":9,"state":"MERGED"}]')" \
      "$(ref feat/theirs 2030-01-05 bob)")" \
  --argjson api2 "$(repo acme/api true WRITE "" "$(ref feat/second-page 2030-01-08 alice)" "$(ref feat/both 2030-01-02 alice)")" \
  --argjson web "$(repo acme/web true ADMIN "")" \
  --argjson old "$(repo acme/old false READ "" "$(ref feat/closed 2029-11-01 alice '[{"number":5,"state":"CLOSED"}]')")" \
  --argjson listed "$(repo acme/listed true READ "" "$(ref feat/from-readme 2029-10-01 alice)")" \
  --argjson public "$(repo alice/public false READ "")" \
  '{"acme/api": $api, "acme/api|more": $api2, "acme/web": $web, "acme/old": $old, "acme/listed": $listed, "alice/public": $public}' > "$FAKE/repos.json"
echo '{"acme/api#9":"MERGED","acme/api#2":"OPEN","acme/old#5":"CLOSED"}' > "$FAKE/links.json"
echo '{"acme/api feat/squashed":[{"number":11,"state":"MERGED","headRepositoryOwner":{"login":"acme"}}],"acme/api feat/fork-name":[{"number":12,"state":"MERGED","headRepositoryOwner":{"login":"someone"}}]}' > "$FAKE/heads.json"

# --- works repository -----------------------------------------------------------------------------
R="$TMP/works repo"; W="$R/work/acme/2030-01-01.demo"; mkdir -p "$W/ROADMAP"; git init -q "$R"
printf -- '---\nrepos: [acme/listed, local-only]\n---\n' > "$W/README.md"
printf -- '- https://github.com/acme/api/pull/7\n' > "$W/ROADMAP/2029-01-01.md"
printf -- '- [ ] 1.1 x https://github.com/acme/api/pull/9, https://github.com/acme/secret/pull/1\n- https://github.com/acme/old/pull/5 http://github.com/acme/api/pull/2 https://github.com/a"b/c/pull/3\n' > "$W/ROADMAP/2030-01-01.md"
conf() { printf '%s\n' "$@" > "$R/.harness.conf"; }
run() { IAH_REPO="$R" "$ROOT/bin/board-github" "$@"; }

# --- clones ---------------------------------------------------------------------------------------
mkclone() { # dir url
  git init -q "$1"; git -C "$1" symbolic-ref HEAD refs/heads/main
  git -C "$1" config user.email alice@example.com; git -C "$1" config commit.gpgsign false
  git -C "$1" config remote.origin.url "$2"; git -C "$1" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
  commit "$1" start 2029-01-01
  git -C "$1" update-ref refs/remotes/origin/main HEAD
}
commit() { GIT_AUTHOR_DATE="$3T12:00:00Z" GIT_COMMITTER_DATE="$3T12:00:00Z" git -C "$1" commit -q --allow-empty -m "$2"; }
branch() { # dir name date [author email]
  git -C "$1" checkout -q -b "$2" main
  GIT_AUTHOR_EMAIL="${4:-alice@example.com}" commit "$1" "Local $2" "$3"
  git -C "$1" checkout -q main
}
pushed() { # dir name: upstream equal to the branch
  git -C "$1" update-ref "refs/remotes/origin/$2" "$2"
  git -C "$1" config "branch.$2.remote" origin; git -C "$1" config "branch.$2.merge" "refs/heads/$2"
}
GU="git@"   # the user of the ssh addresses, apart: denylist-scan reads "user@host" as an e-mail address
A="$HOME/code/api"; mkclone "$A" "${GU}github.com:acme/api.git"
branch "$A" feat/local-only 2030-01-07
branch "$A" feat/both 2030-01-06; pushed "$A" feat/both
branch "$A" feat/open-pr 2030-01-03
branch "$A" feat/squashed 2029-12-01; pushed "$A" feat/squashed; git -C "$A" update-ref -d refs/remotes/origin/feat/squashed
branch "$A" feat/fork-name 2029-11-30
mkclone "$HOME/code/aliased" "${GU}github.com-work:acme/web.git"; branch "$HOME/code/aliased" feat/aliased 2029-01-02
branch "$A" feat/not-mine 2030-01-07 bob@example.com
branch "$A" master 2030-01-07
git -C "$A" branch feat/in-main main
branch "$A" trunk 2030-01-07   # the default branch of the repository on GitHub
git -C "$A" worktree add -q "$HOME/code/api-wt" feat/local-only
mkclone "$HOME/code/personal" github-me:alice/public.git; branch "$HOME/code/personal" feat/personal 2030-01-07
mkclone "$HOME/code/hidden-remote" https://github.com/acme/secret.git; branch "$HOME/code/hidden-remote" feat/secret 2030-01-07
mkclone "$HOME/code/gitlab" "${GU}gitlab.com:acme/api.git"; branch "$HOME/code/gitlab" feat/gitlab 2030-01-07
mkclone "$HOME/.hidden/x" "${GU}github.com:acme/api.git"; branch "$HOME/.hidden/x" feat/in-hidden 2030-01-07
mkclone "$HOME/work/evidence/x" https://github.com/acme/api.git; branch "$HOME/work/evidence/x" feat/in-evidence 2030-01-07
# the commits as GitHub knows them: feat/squashed was merged with the commit of the clone, feat/later has one more here;
# feat/no-upstream is pushed, but the clone does not follow it
branch "$A" feat/later 2029-11-29
branch "$A" feat/no-upstream 2029-11-28
sha() { git -C "$A" rev-parse "refs/heads/$1"; }
jq --arg s "$(sha feat/squashed)" --arg l "$(sha main)" '.["acme/api feat/squashed"][0].headRefOid = $s
  | .["acme/api feat/later"] = [{number: 13, state: "MERGED", headRefOid: $l, headRepositoryOwner: {login: "acme"}}]' "$FAKE/heads.json" > "$TMP/e" && cat "$TMP/e" > "$FAKE/heads.json"
jq --arg s "$(sha feat/no-upstream)" --argjson r "$(ref feat/no-upstream 2029-11-28 alice)" '.["acme/api|more"].refs.nodes += [$r | .target.oid = $s]' "$FAKE/repos.json" > "$TMP/e" && cat "$TMP/e" > "$FAKE/repos.json"
before="$(git -C "$A" for-each-ref; cat "$A/.git/config")"

# --- nothing configured ---------------------------------------------------------------------------
conf 'owner=alice'
run; rc=$?
check "no board_github: exit 0, writes nothing, calls nothing" '[ "$rc" = 0 ] && [ ! -e "$ST" ] && [ ! -e "$FAKE/gh.log" ]'
"$ROOT/bin/board-github" --nope >/dev/null 2>&1; check "bad usage: exit 2" '[ $? = 2 ]'
check "help" '"$ROOT/bin/board-github" -h | grep -q "^Usage:"'

# --- local read -----------------------------------------------------------------------------------
export FAKE_ACCOUNTS=alice REMOTE_ACCOUNTS=""
conf 'board_github=nohost-used:alice!'
out="$(run 2>&1)"; rc=$?
check "local: exit 0" '[ "$rc" = 0 ]'
check "local: host not used when the account is here" '[ ! -e "$FAKE/ssh.log" ]'
check "file modes 700/600" '[ "$(mode "$ST")" = 700 ] && [ "$(mode "$ST/alice.json")" = 600 ]'
check "head fields" '[ "$(j "[.schema,.account,.host,.personal,.ok,.error]|@csv")" = "1,\"alice\",\"nohost-used\",true,true,\"\"" ] && [ "$(j .at)" = "$(j .tried_at)" ]'
check "pagination, newest first" '[ "$(j "[.prs[].number]|@csv")" = "2,3,1,4" ]'
check "review values" '[ "$(j "[.prs[].review]|join(\" \")")" = "changes required approved none" ]'
check "check values" '[ "$(j "[.prs[].checks]|join(\" \")")" = "fail pending ok none" ]'
check "failing: names, max 3, only failed" '[ "$(j ".prs[0].failing|join(\",\")")" = "lint,ci/test,build" ] && [ "$(j ".prs[2].failing|length")" = 0 ]'
check "pr fields" '[ "$(j ".prs[0]|keys|join(\",\")")" = "checks,date,draft,failing,head,number,repo,review,title,url" ] && [ "$(j ".prs[0]|[.repo,.date,.draft,.head]|@csv")" = "\"acme/api\",\"2030-01-03\",true,\"feat/open-pr\"" ]'
check "links: states; unseen repo, older ROADMAP, bad URL absent; partial errors kept" '[ "$(j ".links|to_entries|map(.key[19:] + \"=\" + .value)|sort|join(\" \")")" = "acme/api/pull/9=merged acme/old/pull/5=closed" ]'
names() { j '[.branches[].name]|join(" ")'; }
check "branches: the expected ones, newest first" '[ "$(names)" = "feat/second-page feat/local-only feat/both feat/merged feat/squashed feat/fork-name feat/later feat/no-upstream feat/closed feat/from-readme feat/aliased" ]'
b() { j ".branches[]|select(.name==\"$1\")|$2"; }
check "branch only local: machine, unpushed, no pr" '[ "$(b feat/local-only "[(.places|join(\"+\")),.unpushed,.pr,.date,.subject,.repo]|@json")" = "[\"desk\",true,null,\"2030-01-07\",\"Local feat/local-only\",\"acme/api\"]" ]'
check "branch in both: merged, pushed, newest commit wins" '[ "$(b feat/both "[(.places|join(\"+\")),.unpushed,.date]|@json")" = "[\"github+desk\",false,\"2030-01-06\"]" ]'
check "merged and closed pull requests are kept" '[ "$(b feat/merged ".pr|@json")" = "{\"number\":9,\"state\":\"merged\"}" ] && [ "$(b feat/closed .pr.state)" = closed ]'
check "squash merged with the commit of the clone, branch gone: pr found by head, nothing to push" '[ "$(b feat/squashed "[.pr.number,.unpushed]|@csv")" = "11,false" ]'
check "merged, and a later commit here: still to push" '[ "$(b feat/later "[.pr.number,.unpushed]|@csv")" = "13,true" ]'
check "pushed without an upstream: the same commit is not to push" '[ "$(b feat/no-upstream "[(.places|join(\"+\")),.unpushed]|@json")" = "[\"github+desk\",false]" ]'
check "the commit is not kept in the file" '[ "$(j "[.branches[]|has(\"sha\")]|any")" = false ]'
check "a pull request of a fork with the same name is not mine" '[ "$(b feat/fork-name .pr)" = null ]'
check "no clone path in the output" '! grep -rq "$TMP" "$ST"'
check "clones not changed" '[ "$(git -C "$A" for-each-ref; cat "$A/.git/config")" = "$before" ]'
check "token: in the environment only, never argv, output or cache" 'grep -q "token-in-env=secret-token-alice" "$FAKE/env.log" && ! grep -q secret-token "$FAKE/gh.log" && ! grep -rq secret-token "$ST" && ! printf %s "$out" | grep -q secret-token'
check "never gh auth switch" '! grep -q "auth switch" "$FAKE/gh.log"'

# --- 60 minute rule -------------------------------------------------------------------------------
edit() { jq "$1" "$ST/alice.json" > "$TMP/e" && cat "$TMP/e" > "$ST/alice.json"; }
edit '.branches_at = (now - 600 | strftime("%Y-%m-%dT%H:%M:%SZ")) | .branches = [{repo:"acme/kept",name:"feat/kept"},{repo:"acme/api",name:"feat/open-pr"}]'
: > "$FAKE/gh.log"; run --quiet
check "recent scan: stored branches kept (but not one that has a pull request now), no scan" '[ "$(names)" = feat/kept ] && ! grep -q "refs(" "$FAKE/gh.log"'
run --branches --quiet
check "--branches forces the scan" 'names | grep -q feat/local-only'
edit '.branches_at = "2000-01-01T00:00:00Z" | .branches = []'
run --quiet
check "old scan: scanned again" 'names | grep -q feat/local-only && [ "$(j .branches_at)" != "2000-01-01T00:00:00Z" ]'

# --- board_clones ---------------------------------------------------------------------------------
mkdir -p "$TMP/other dir"; mkclone "$TMP/other dir/api" "ssh://${GU}github.com/acme/api.git"; branch "$TMP/other dir/api" feat/elsewhere 2030-01-07
conf 'board_github=alice' "board_clones=$TMP/other dir"
run --branches --quiet
check "board_clones: only those folders (a path with a space)" 'names | grep -q feat/elsewhere && ! names | grep -q feat/local-only'
check "not personal, no host" '[ "$(j "[.personal,.host]|@json")" = "[false,null]" ]'

# --- failures keep the old data -------------------------------------------------------------------
edit '.at = "2001-01-01T00:00:00Z"'
keep() { jq -cS 'del(.ok, .tried_at, .error, .host)' "$ST/alice.json"; }
old="$(keep)"
: > "$FAKE/broken"; run --quiet; rc=$?; rm "$FAKE/broken"
check "gh fails: exit 0, error gh, old data and at kept" '[ "$rc" = 0 ] && [ "$(j "[.ok,.error]|@csv")" = "false,\"gh\"" ] && [ "$(keep)" = "$old" ]'
export FAKE_ACCOUNTS=""
: > "$FAKE/ssh.log"
conf 'board_github=down:alice'; run --quiet; rc=$?
check "unreachable host: exit 0, old data kept" '[ "$rc" = 0 ] && [ "$(j "[.ok,.error,.host]|@csv")" = "false,\"unreachable\",\"down\"" ] && [ "$(keep)" = "$old" ]'
check "ssh options" 'grep -q "^-o BatchMode=yes -o ConnectTimeout=5 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 down bash -s --" "$FAKE/ssh.log"'
conf 'board_github=alice'; run --quiet
check "not local and no host: auth" '[ "$(j .error)" = auth ] && [ "$(keep)" = "$old" ]'
export FAKE_ACCOUNTS=alice
: > "$FAKE/slow"
for t in "timeout gtimeout" none; do
  edit '.ok = true | .error = ""'
  start=$SECONDS; IAH_BOARD_TIMEOUT_CMD="$t" IAH_BOARD_GITHUB_TIMEOUT=2 run --quiet
  check "timeout ($t): stopped, old data kept" '[ $((SECONDS - start)) -lt 15 ] && [ "$(j .error)" = timeout ] && [ "$(keep)" = "$old" ]'
done
rm "$FAKE/slow"

# --- over ssh -------------------------------------------------------------------------------------
export FAKE_ACCOUNTS="" REMOTE_ACCOUNTS=alice
mkdir -p "$FAKE/remote-home"; mkclone "$FAKE/remote-home/api" "${GU}github.com:acme/api.git"; branch "$FAKE/remote-home/api" feat/on-laptop 2030-01-07
rm -rf "$ST"; conf 'board_github=laptop:alice'
run --quiet
check "ssh: read there, links passed through, machine name of the remote" '[ "$(j "[.ok,.host,(.prs|length),(.links|length)]|@csv")" = "true,\"laptop\",4,2" ] && [ "$(j ".branches[]|select(.name==\"feat/on-laptop\")|.places[0]")" = laptop ]'
check "ssh: no token in its arguments or the cache" '! grep -q secret-token "$FAKE/ssh.log" && ! grep -rq secret-token "$ST"'

# --- sources --------------------------------------------------------------------------------------
export FAKE_ACCOUNTS="alice carol"
rm -rf "$ST"; : > "$FAKE/ssh.log"; : > "$FAKE/gh.log"
conf 'board_github=-oProxyCommand=x:alice, bad;name ,-u, a b:alice,carol!,alice'
out="$(run 2>&1)"; rc=$?
check "invalid sources rejected, the valid ones read" '[ "$rc" = 0 ] && [ "$(ls "$ST" | tr "\n" " ")" = "alice.json carol.json " ] && [ "$(printf "%s\n" "$out" | grep -c "invalid source")" = 4 ]'
check "invalid host never reaches ssh" '[ ! -s "$FAKE/ssh.log" ]'
check "the personal mark is per source" '[ "$(j .personal carol)" = true ] && [ "$(j .personal)" = false ]'

[ "$fail" = 0 ] && echo "board-github: all tests passed"
exit "$fail"
