#!/usr/bin/env bash
# Tests for hooks/lib/log-decision.sh and hooks/lib/redact.jq: the decision log says what was blocked without the
# secret values of the command, and a log written before that is cleaned once. Every secret here is made up.
# shellcheck disable=SC2016,SC1003  # commands are written as the agent types them, with literal $HOME, $(…) and \
# shellcheck disable=SC2030,SC2031  # each old log is used in its own subshell
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
export IAH_HOOK_LOG="$TMP/hook-decisions.jsonl"   # keep test blocks out of the real decision log
: > "$IAH_HOOK_LOG.redacted"   # nothing to clean here: the clean-up of an old log has its own tests, below
# shellcheck source=hooks/lib/log-decision.sh
. "$ROOT/hooks/lib/log-decision.sh"
fail=0
ko() { echo "FAIL: $*"; fail=1; }
logged() { : > "$IAH_HOOK_LOG"; log_decision t "$1" r; jq -r .command "$IAH_HOOK_LOG"; }

# --- A secret does not reach the log. 'leak' marks every made-up value; what is left must still name the command
hides() { # $1 command, $2 text that must stay
  local out; out="$(logged "$1")"
  case "$out" in *leak*) ko "secret in the log: $1 -> $out" ;; esac
  case "$out" in *"${2-}"*) ;; *) ko "'$2' is lost: $1 -> $out" ;; esac
}
hides "aws ssm put-parameter --name /app/key --type String --overwrite --value 'leak.a1'" "aws ssm put-parameter --name /app/key"
hides 'aws ssm put-parameter --value=leak1 --name /app/x' "--name /app/x"
hides 'aws ssm put-parameter --name /app/x --value "leak \" leak"' "/app/x"
hides $'aws ssm put-parameter --name /app/x --value \\\n  leak1' "/app/x"
hides "aws ssm put-parameter --name /app/x --value 'leak without its closing quote" "/app/x"
hides 'aws ssm put-parameter --name /app/x --value "leak\' "/app/x"
hides "aws secretsmanager create-secret --name db --secret-string '{\"user\":\"leak\"}'" "--name db"
hides 'aws configure set aws_secret_access_key leak/leak+leak' "aws configure set aws_secret_access_key"
hides 'mytool --password leak1 --region eu-west-1' "--region eu-west-1"
hides 'mytool --db-password="leak leak" run' "run"
hides 'DB_PASSWORD=leak1 terraform plan' "terraform plan"
hides "export API_KEY='leak leak'; ls" "; ls"
hides 'TOKEN=$(printf leak1) ls' "ls"
hides 'helm upgrade x ./c --set db.password=leak1' "helm upgrade x ./c"
hides 'kubectl create secret generic db --from-literal=user=leak1 -n app' "-n app"
hides "curl -d 'password=leak leak&user=me' https://example.com" "curl -d"
hides "curl -d '{\"password\": \"leak1\", \"a\": 1}' https://example.com" "https://example.com"
hides 'curl -d "{\"api_key\":\"leak1\"}" https://example.com' "curl -d"
hides "curl -H 'Authorization: Bearer leak1' https://example.com" "https://example.com"
hides 'curl -H "X-Api-Key: leak1" https://example.com' "https://example.com"
hides 'git clone https://me:leak1@example.com/r.git' "example.com/r.git"
hides 'git clone https://leakleakleakleakleak@example.com/r.git' "example.com/r.git"
hides "curl -H 'Cookie: sid=leak1; other=leak2' https://example.com" "https://example.com"
hides 'curl -H "X-Auth: Bearer leak1" https://example.com' "https://example.com"
hides 'docker login -u me -p leak1 ghcr.io' "ghcr.io"
hides 'mysql -u root -pleak1 app' "mysql -u root"
hides 'sshpass -p leak1 ssh host' "ssh host"
hides 'gh secret set NPM_TOKEN --body leak1' "gh secret set NPM_TOKEN"
hides 'echo leak1 | docker login --password-stdin' "| docker login --password-stdin"
hides 'printf "%s;" "leak leak" | gh secret set X' "| gh secret set X"
hides 'docker login --password-stdin <<< leak1' "docker login --password-stdin"
hides $'cat > .env <<X\nDB_PASS=leak1\nX' "cat > .env"
hides 'aws cloudformation deploy --parameter-overrides DbPass=leak1 --stack-name s' "--stack-name s"

# --- Values with the shape of a secret, wherever they are. Built in pieces: a scanner must not see one in this file
U="ABCDEFGHJKLMNPQR" L="abcdefghijkmnopqrstuvwxyz"
shape() { # $1 the value, $2 its name
  case "$(logged "tool run $1 end")" in *"$1"*) ko "$2 in the log" ;; "tool run "*" end") ;; *) ko "$2: the rest of the command is lost" ;; esac
}
shape "AK""IA$U" "access key id"
shape "gh""p_$U$L" "GitHub token"
shape "ey""J$L.$L.$U" "JWT"
shape "Xy7$L$U" "long mixed value"
shape "0123456789abcdef0123456789abcdef" "long hex value"
shape "01234567-89ab-cdef-0123-456789abcdef" "uuid"
shape "https://hooks.example.com/services/Xy7$L$U" "webhook address"
case "$(logged "$(printf 'x -----BEGIN RSA %s KEY-----\nleak\n-----END RSA %s KEY----- y' PRIVATE PRIVATE)")" in *leak*) ko "private key in the log" ;; esac

# --- A secret cut by the 300 characters is hidden too: the values go before the cut
P="$(printf 'x%.0s' $(seq 1 270))"
hides "$P --password 'leakleakleakleakleakleakleakleakleakleak'" "xxx"
[ "$(logged "$P$P" | tr -d '\n' | wc -c)" -le 300 ] || ko "the command is not cut to 300 characters"

# --- What is not a secret stays, so the log is still useful
keeps() { local out; out="$(logged "$1")"; [ "$out" = "$1" ] || ko "changed without need: $1 -> $out"; }
while IFS= read -r c; do [ -n "$c" ] && keeps "$c"; done <<'EOF'
cat ~/.aws/credentials
kubectl delete pod web-7d9f8b6c5-x2x4z -n app --context prod
terraform destroy -target=module.vpc
aws secretsmanager get-secret-value --secret-id app/db --profile dev --region eu-west-1
aws ssm get-parameter --name /app/key --with-decryption
gh auth token
curl -H "Authorization: Bearer $TOKEN" https://example.com
mytool --password "$DB_PASSWORD" --token-file ./t
docker login ghcr.io -u me --password-stdin
SSH_AUTH_SOCK=/run/agent.sock ssh host uptime
sudo -u root cat /etc/shadow
openssl rsa -in server.key -noout
cd /home/alice/work/acme && git log --author bob | head -3
EOF

# --- The guards use it: a command blocked by a real hook leaves no secret
: > "$IAH_HOOK_LOG"
jq -n '{tool_name:"Bash", tool_input:{command:"DB_PASSWORD=leak1 cat ~/.aws/credentials"}}' | "$ROOT/hooks/credential-guard/credential-guard.sh" >/dev/null 2>&1
[ "$(wc -l < "$IAH_HOOK_LOG")" -eq 1 ] || ko "the hook did not log its block"
grep -q leak "$IAH_HOOK_LOG" && ko "the hook logs the secret"

# --- If the values cannot be hidden, the block is logged without its command
mkdir -p "$TMP/broken"; cp "$ROOT/hooks/lib/log-decision.sh" "$TMP/broken/"; echo 'def redact: error("x");' > "$TMP/broken/redact.jq"
( export IAH_HOOK_LOG="$TMP/broken.jsonl"
  # shellcheck source=/dev/null
  . "$TMP/broken/log-decision.sh"; log_decision t 'x --password leak1' r )
[ -e "$TMP/broken.jsonl.redacted" ] || ko "a log made by this version is not marked as clean"
[ "$(jq -r '.hook + " " + .decision' "$TMP/broken.jsonl" 2>/dev/null)" = "t block" ] || ko "a block is lost when the values cannot be hidden"
grep -q leak "$TMP/broken.jsonl" 2>/dev/null && ko "the command is logged as it is when the values cannot be hidden"

# --- A log from an earlier version is cleaned once, with the next block, and keeps its lines and its mode
OLD="$TMP/old/log.jsonl"; mkdir -p "$TMP/old"
{ jq -cn '{ts:"2030-01-01T00:00:00Z",hook:"ro-guard",decision:"block",command:"x --value leak1",reason:"r",cwd:"/w"}'
  echo 'not json --password leak1'
  jq -cn '{ts:"2030-01-02T00:00:00Z",hook:"ro-guard",decision:"block",command:"ssh host",reason:"r",cwd:"/w"}'; } > "$OLD"
chmod 600 "$OLD"
( export IAH_HOOK_LOG="$OLD"; log_decision t 'ls' r )
cleaned() { for _ in $(seq 300); do [ -e "$1.redacted" ] && return; sleep 0.1; done; ko "the old log is not cleaned: $1"; }
cleaned "$OLD"
grep -q leak "$OLD" && ko "an old log keeps its secrets"
[ "$(wc -l < "$OLD")" -eq 4 ] || ko "cleaning an old log loses lines ($(wc -l < "$OLD") of 4)"
[ "$(jq -Rr 'fromjson? | .command' "$OLD" | tail -n 2 | tr '\n' ,)" = "ssh host,ls," ] || ko "cleaning an old log changes what is not a secret"
# shellcheck disable=SC2012  # only the mode of one file
[ "$(ls -l "$OLD" | cut -c1-10)" = "-rw-------" ] || ko "cleaning an old log changes its mode"
[ "$(find "$TMP/old" -type f | wc -l)" -le 2 ] || ko "cleaning an old log leaves copies behind: $(ls "$TMP/old")"

# --- A long old log does not delay the guard, and what is blocked meanwhile is kept
LONG="$TMP/long.jsonl"
jq -nc 'range(400) | {ts:"2030-01-01T00:00:00Z",hook:"ro-guard",decision:"block",command:"x --value leak\(.) --name a",reason:"r",cwd:"/w"}' > "$LONG"
t0=$SECONDS
( export IAH_HOOK_LOG="$LONG"; log_decision t 'first' r; log_decision t 'second' r )
[ $((SECONDS - t0)) -le 2 ] || ko "cleaning a long log delays the guard ($((SECONDS - t0)) s)"
cleaned "$LONG"
grep -q leak "$LONG" && ko "a long old log keeps its secrets"
[ "$(wc -l < "$LONG")" -eq 402 ] || ko "cleaning a long log loses lines"
[ "$(tail -n 2 "$LONG" | jq -r .command | tr '\n' ,)" = "first,second," ] || ko "cleaning a long log loses new blocks"

# Down here and in pieces: next to the lines above, gitleaks takes the made-up password for a real one
C="cu""rl"
hides "$C -u me:leak1 https://example.com" "$C -u me:"
hides "$C -u 'me:leak leak' https://example.com" "https://example.com"

[ "$fail" = 0 ] && echo "decision-log: all tests passed"
exit "$fail"
