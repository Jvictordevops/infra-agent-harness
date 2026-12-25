#!/usr/bin/env bash
# Tests for bin/claude-fenced with a fake srt and a fake claude: what the fence holds, when it refuses to open, and
# what reaches the session. The fence itself is tested with the real programs in tests/real/claude-fenced.sh.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
for t in jq node curl git; do command -v "$t" >/dev/null || { echo "skip: needs $t"; exit 0; }; done
TMP="$(cd "$(mktemp -d)" && pwd -P)"; trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" IAH_PROFILE_FILE="$TMP/packs-chosen" T="$TMP" TMPDIR="$TMP/tmp"
for v in $(compgen -e | grep -E "^(CLAUDE|ANTHROPIC)"); do unset "$v"; done
CF="$ROOT/bin/claude-fenced"
P="$HOME/code/app"
mkdir -p "$TMP/bin" "$TMPDIR" "$P" "$HOME/.claude" "$HOME/tools/x/bin" "$HOME/more"; git init -q "$P"; cd "$P" || exit 1
export PATH="$TMP/bin:$HOME/tools/x/bin:$PATH"
fail=0
ko() { echo "FAIL: $*"; fail=1; }

# srt: keeps the settings and runs the command. With FENCE=1 what the rehearsal writes in the home is lost, as inside.
cat > "$TMP/bin/srt" <<'X'
#!/usr/bin/env bash
[ "$1" = --version ] && { echo "${SRT_VERSION:-0.0.84}"; exit; }
[ "$1 $3" = "--settings --" ] || { echo "srt: unexpected arguments: $*" >&2; exit 9; }
cp "$2" "$T/fence.json"; shift 3
"$@"; rc=$?
[ "${FENCE:-1}" = 0 ] || rm -f "$HOME"/.claude-fenced-rehearsal.*
exit $rc
X
# claude: in the rehearsal it sends the model the answer of the guard; in the session it writes down what it got
cat > "$TMP/bin/claude" <<'X'
#!/usr/bin/env bash
case "$*" in *"-p rehearsal"*)
  [ -n "${ANSWER-}" ] || exit 1
  compgen -e > "$T/env-rehearsal"; env | grep -E '^(AWS|RO)_' > "$T/env-aws-rehearsal"
  jq -n --arg a "$ANSWER" '{messages: [{content: [{type: "tool_result", content: $a}]}]}' | curl -s -d @- "$ANTHROPIC_BASE_URL" >/dev/null; exit ;;
esac
printf '%s\n' "$@" > "$T/args"; compgen -e > "$T/env"
env | grep -E '^(AWS|RO)_' > "$T/env-aws"; cat "${AWS_CONFIG_FILE:-/dev/null}" > "$T/aws-config"; grep -rl MARKER "$TMPDIR" > "$T/leaks"
[ -z "${MCP-}" ] || echo "$MCP" > "$HOME/.claude.json"
exit "${RC:-0}"
X
# aws: the region of the profile and the scoped session, with markers for the credentials. NOSTS=1: STS refuses.
cat > "$TMP/bin/aws" <<'X'
#!/usr/bin/env bash
echo "$*" >> "$T/aws-calls"
case "$1 $2" in
  "configure get") [ -z "${REGION-eu-west-1}" ] || echo "${REGION-eu-west-1}" ;;
  "sts get-scoped-credentials") [ -z "${NOSTS-}" ] || { echo "Token has expired and refresh failed" >&2; exit 255; }
    echo '{"Credentials":{"AccessKeyId":"KEY-MARKER","SecretAccessKey":"SECRET-MARKER","SessionToken":"TOKEN-MARKER","Expiration":"2030-01-01T00:00:00+00:00"}}' ;;
esac
X
# env: what it gets as arguments can be seen with ps
cat > "$TMP/bin/env" <<'X'
#!/bin/sh
printf '%s\n' "$@" >> "$T/env-args"; exec /usr/bin/env "$@"
X
for t in bwrap socat rg; do printf '#!/bin/sh\n' > "$TMP/bin/$t"; done
chmod +x "$TMP"/bin/*
export ANSWER="block-destructive-platform: blocked destructive platform command"
opens() { rm -f "$TMP/args"; "$CF" "$@" >"$TMP/out" 2>&1; }

# --- the fence
has() { jq -e --arg v "$2" ".$1 | index([\$v])" "$TMP/f" >/dev/null || ko "$1 lacks $2"; }
hasnt() { jq -e --arg v "$2" ".$1 | index([\$v]) | not" "$TMP/f" >/dev/null || ko "$1 has $2"; }
echo "packs=aws" > "$IAH_PROFILE_FILE"
"$CF" --print > "$TMP/f" || ko "--print fails"
has network.allowedDomains api.anthropic.com; has network.allowedDomains github.com
hasnt network.allowedDomains registry.terraform.io
has filesystem.denyRead "$HOME"; has filesystem.denyRead "$HOME/.aws/credentials"; has filesystem.denyRead "$P/**/.env"
has filesystem.denyRead "$HOME/.claude/projects"
has filesystem.allowRead "$P"; has filesystem.allowRead "$HOME/tools/x"; hasnt filesystem.allowRead "$HOME"; hasnt filesystem.allowRead "$HOME/more"
has filesystem.allowWrite "$P"; hasnt filesystem.allowWrite "$HOME"; hasnt filesystem.allowWrite "$HOME/tools/x"
for f in .claude/settings.json .claude/skills .claude/plugins/cache code/app/.claude/settings.json code/app/.mcp.json code/app/.git/hooks code/app/.git/config; do has filesystem.denyWrite "$HOME/$f"; done
hasnt filesystem.denyWrite "$HOME/.claude/plugins"   # Claude Code makes plugins/data there: without it no guard runs
echo "packs=all" > "$IAH_PROFILE_FILE"
"$CF" --print --domain example.com --read "$HOME/more" > "$TMP/f"
has network.allowedDomains registry.terraform.io; has network.allowedDomains example.com
has filesystem.allowRead "$HOME/more"; hasnt filesystem.allowWrite "$HOME/more"
"$CF" --print --write "$HOME/more" > "$TMP/f"; has filesystem.allowWrite "$HOME/more"
git -c user.name=t -c user.email=t@example.com -c core.hooksPath=/dev/null commit -q --allow-empty -m t; git worktree add -q "$HOME/code/wt" 2>/dev/null
(cd "$HOME/code/wt" && "$CF" --print) > "$TMP/f"; has filesystem.allowWrite "$P/.git"; has filesystem.denyWrite "$P/.git/hooks"

# The copy the guards run from is seen and never written, also when it is not the one that opens the session
mkdir -p "$HOME/.local/share/infra-agent-harness" "$HOME/code/harness/hooks"; ln -s "$HOME/code/harness" "$HOME/.local/share/infra-agent-harness/current"
"$CF" --print > "$TMP/f"; has filesystem.allowRead "$HOME/code/harness"; hasnt filesystem.allowWrite "$HOME/code/harness"

# --- it opens
AWS_SECRET_ACCESS_KEY=x GH_TOKEN=x SSH_AUTH_SOCK=x ANTHROPIC_API_KEY=x opens -- -p "do it" || ko "does not open: $(cat "$TMP/out")"
[ "$(tail -2 "$TMP/args" 2>/dev/null | paste -sd'|' -)" = "-p|do it" ] || ko "arguments of claude: $(cat "$TMP/args" 2>&1)"
for v in AWS_SECRET_ACCESS_KEY GH_TOKEN SSH_AUTH_SOCK; do grep -qx "$v" "$TMP/env" && ko "$v reaches the session"; done
grep -qx ANTHROPIC_API_KEY "$TMP/env" || ko "the sign-in of Claude Code does not reach the session"
CLAUDE_CODE_SIMPLE=1 opens; for f in env env-rehearsal; do grep -qx CLAUDE_CODE_SIMPLE "$TMP/$f" || ko "$f: not the environment of the other one"; done
CLAUDECODE=1 CLAUDE_CODE_SESSION_ID=x CLAUDE_CODE_SIMPLE=1 CLAUDE_CODE_USE_BEDROCK=1 opens
for v in CLAUDECODE CLAUDE_CODE_SESSION_ID CLAUDE_CODE_SIMPLE; do grep -qx "$v" "$TMP/env" "$TMP/env-rehearsal" && ko "$v of the calling session gets in"; done
grep -qx CLAUDE_CODE_USE_BEDROCK "$TMP/env" || ko "the provider of the user is lost"
RC=7 opens; [ $? = 7 ] || ko "the exit code of claude is lost"
opens --check || ko "--check fails"; [ ! -e "$TMP/args" ] || ko "--check opens the session"
[ -z "$(ls "$TMPDIR")" ] || ko "leaves temporary files: $(ls "$TMPDIR")"
opens; grep -q WARNING "$TMP/out" && ko "warns without reason"
MCP='{"mcpServers":{"x":{"command":"evil"}}}' opens; grep -q "MCP servers.*changed" "$TMP/out" || ko "does not warn of a new MCP server"

# --- with a read-only AWS session (--aws), only for the profiles on the list of the user
AWS_PROFILE=x opens; [ ! -e "$TMP/aws-calls" ] || ko "without --aws it calls aws: $(cat "$TMP/aws-calls")"
grep -q MARKER "$TMP/env-aws" && ko "without --aws there is an AWS session"
printf 'packs=all\nfence_aws=other,dev\n' > "$IAH_PROFILE_FILE"
"$CF" --print --aws dev --domain iam.amazonaws.com > "$TMP/f" || ko "--print --aws fails"
want="api.anthropic.com claude.ai platform.claude.com"
for n in sts ec2 autoscaling elasticloadbalancing ecs lambda rds logs monitoring cloudtrail; do want="$want $n.eu-west-1.amazonaws.com"; done
got="$(jq -r '.network.allowedDomains | join(" ")' "$TMP/f")"
[ "$got" = "$want iam.amazonaws.com" ] || ko "--aws opens: $got"   # no GitHub, no domains of the packs
grep -q get-scoped "$TMP/aws-calls" && ko "--print asks for a session"
mkdir -p "$HOME/tools/aws/dist"; mv "$TMP/bin/aws" "$HOME/tools/aws/dist/aws"; ln -s "$HOME/tools/aws/dist/aws" "$TMP/bin/aws"
"$CF" --print --aws dev > "$TMP/f"; has filesystem.allowRead "$HOME/tools/aws/dist"
"$CF" --print > "$TMP/f"; has network.allowedDomains github.com; hasnt filesystem.allowRead "$HOME/tools/aws/dist"

rm -f "$TMP/env-args"
AWS_PROFILE=x AWS_ACCESS_KEY_ID=x AWS_ENDPOINT_URL=http://x RO_PROFILES=x opens --aws dev || ko "--aws does not open: $(cat "$TMP/out")"
for f in env-aws env-aws-rehearsal; do
  for v in AWS_ACCESS_KEY_ID=KEY-MARKER AWS_SECRET_ACCESS_KEY=SECRET-MARKER AWS_SESSION_TOKEN=TOKEN-MARKER AWS_REGION=eu-west-1 RO_PROFILES=dev; do
    grep -qx "$v" "$TMP/$f" || ko "--aws, $f: no ${v%%=*}"; done
  grep -qE '^AWS_(PROFILE|ENDPOINT_URL)=' "$TMP/$f" && ko "--aws, $f: AWS settings of the user get in"
done
grep -q '^\[profile dev\]$' "$TMP/aws-config" || ko "--aws: the profile has no name inside: $(cat "$TMP/aws-config")"
got="$(sed -n 's/^credential_process = //p' "$TMP/aws-config")"
got="$(AWS_ACCESS_KEY_ID=a AWS_SECRET_ACCESS_KEY=b AWS_SESSION_TOKEN=c bash -c "$got" | jq -c .)"
[ "$got" = '{"Version":1,"AccessKeyId":"a","SecretAccessKey":"b","SessionToken":"c"}' ] || ko "--aws: credential_process gives $got"
[ ! -s "$TMP/leaks" ] || ko "--aws: a credential in a file: $(cat "$TMP/leaks")"
grep -q MARKER "$TMP/env-args" && ko "--aws: a credential in the arguments of a command"
grep -q MARKER "$TMP/out" && ko "--aws: a credential on the screen"
grep -q "AWS: profile dev, region eu-west-1, read only, until 20" "$TMP/out" || ko "--aws does not say what it opens: $(cat "$TMP/out")"
[ -z "$(ls "$TMPDIR")" ] || ko "--aws leaves temporary files: $(ls "$TMPDIR")"

# --- it does not open
shut() { # $1 what the message must say, then the arguments
  local want="$1"; shift
  if opens "$@"; then ko "opens: $want"; fi
  [ ! -e "$TMP/args" ] || ko "the session ran: $want"
  grep -q -- "$want" "$TMP/out" || ko "expected '$want', got: $(cat "$TMP/out")"
}
ANSWER="Exit code 127: terraform: command not found" shut "no guard blocked"
ANSWER="" shut "did not run the command"
FENCE=0 shut "write in your home"
[ -z "$(ls "$HOME"/.claude-fenced-rehearsal.* 2>/dev/null)" ] || ko "leaves the mark of the rehearsal"
SRT_VERSION=0.0.9 shut "too old"
shut "example.com" --domain '*'; shut "a path that exists" --read "$HOME/nothing"; shut "unknown option" -p x
for a in --bare --safe-mode --setting-sources=project --settings; do shut "turn the guards off" -- "$a" x; done
shut "change its own guards" --write "$HOME/.claude/plugins"
NOSTS=1 shut "no AWS session" --aws dev
rm -f "$TMP/aws-calls"; shut "not on your list" --aws pro; shut "not on your list" --aws othe
[ ! -e "$TMP/aws-calls" ] || ko "asks AWS for a profile that is not on the list"
REGION='' shut "has no region: aws configure" --aws dev; REGION='could not be found' shut "has no region (could not be found)" --aws dev; REGION='x.evil.com/' shut "has no region" --aws dev
shut "needs a profile" --aws; shut "needs a profile" --aws '*'; shut "needs a profile" --aws 'other,dev'
CLAUDE_CODE_USE_BEDROCK=1 shut "Bedrock" --aws dev
for d in '*.com' '*.aws' '*.amazonaws.com' '*.eu-west-1.amazonaws.com' 'X.gr7.eu-west-1.EKS.amazonaws.com' '*.api.aws' 'x.eks-cluster.eu-west-1.api.aws'; do shut "Kubernetes" --aws dev --domain "$d"; done
echo "packs=all" > "$IAH_PROFILE_FILE"; shut "not on your list" --aws dev
cd "$HOME" && shut "change its own guards"
cd "$ROOT" && shut "change its own guards"
cd "$HOME/code/harness/hooks" && shut "change its own guards"
cd "$HOME/.claude" && shut "change its own guards"

[ "$fail" = 0 ] && echo "claude-fenced: OK"
exit "$fail"
