#!/usr/bin/env bash
# Tests for bin/aws-scoped (the credential_process helper of the scoped read-only AWS session) and for its policy
# (packs/aws/scoped-readonly.json). No network and no real AWS: a fake 'aws' first in the PATH records its arguments
# and answers with fixed JSON that carries obvious markers instead of credentials. The fake is the only 'aws' run.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
fail=0
ko() { echo "FAIL: $*"; fail=1; }

SCOPED="$ROOT/bin/aws-scoped"
POLICY="$ROOT/packs/aws/scoped-readonly.json"
mkdir -p "$TMP/bin" "$TMP/tmpdir" "$TMP/cwd"
export FAKE_AWS_LOG="$TMP/aws.log" TMPDIR="$TMP/tmpdir"
unset AWS_REGION AWS_DEFAULT_REGION AWS_PROFILE FAKE_MODE FAKE_PROFILE_REGION

# Markers that stand for the credential values: they must only ever appear in stdout of a good run
M_KEY="FAKEKEYID-MARKER-0001" M_SECRET="FAKESECRETVALUE0000000000000000000001" M_TOKEN="FAKESESSIONTOKEN0000000000000000000001"
M_EXP="2030-01-01T00:00:00+00:00"

# fake aws: FAKE_MODE = ok (default) | noop (the CLI lacks the operation) | stserr | notoken | noexp | nokey | nosecret | nocreds
#   | longterm | root | malformed | expired (refusals seen with real accounts, text as AWS gives it)
cat > "$TMP/bin/aws" <<'EOF'
#!/usr/bin/env bash
if [ "${1-}" = --version ]; then echo "aws-cli/2.39.2 Python/3.13.0 Linux/6.1 exe/x86_64 (fake)"; exit 0; fi
{ printf 'CALL'; for a in "$@"; do printf '\t%s' "$a"; done; printf '\n'; } >> "$FAKE_AWS_LOG"
good='{"Credentials":{"AccessKeyId":"FAKEKEYID-MARKER-0001","SecretAccessKey":"FAKESECRETVALUE0000000000000000000001","SessionToken":"FAKESESSIONTOKEN0000000000000000000001","Expiration":"2030-01-01T00:00:00+00:00"}}'
case "$1 $2" in
  "configure get") [ -n "${FAKE_PROFILE_REGION-}" ] && { echo "$FAKE_PROFILE_REGION"; exit 0; }; exit 1 ;;
  "sts get-scoped-credentials")
    [ "${FAKE_MODE-}" = noop ] && { echo "argument operation: Invalid choice, valid choices are: get-caller-identity" >&2; exit 252; }
    case " $* " in *" help "*) exit 0 ;; esac
    case "${FAKE_MODE-}" in
      stserr) echo "$good"   # a bad fake that also prints values: they must not reach stderr or stdout of the helper
              echo "An error occurred (ValidationError) when calling the GetScopedCredentials operation: the session of an IAM user cannot be scoped" >&2; exit 254 ;;
      notoken) echo '{"Credentials":{"AccessKeyId":"FAKEKEYID-MARKER-0001","SecretAccessKey":"FAKESECRETVALUE0000000000000000000001","Expiration":"2030-01-01T00:00:00+00:00"}}' ;;
      noexp) echo '{"Credentials":{"AccessKeyId":"FAKEKEYID-MARKER-0001","SecretAccessKey":"FAKESECRETVALUE0000000000000000000001","SessionToken":"FAKESESSIONTOKEN0000000000000000000001"}}' ;;
      nokey) echo '{"Credentials":{"AccessKeyId":"","SecretAccessKey":"FAKESECRETVALUE0000000000000000000001","SessionToken":"FAKESESSIONTOKEN0000000000000000000001","Expiration":"2030-01-01T00:00:00+00:00"}}' ;;
      nosecret) echo '{"Credentials":{"AccessKeyId":"FAKEKEYID-MARKER-0001","SessionToken":"FAKESESSIONTOKEN0000000000000000000001","Expiration":"2030-01-01T00:00:00+00:00"}}' ;;
      nocreds) echo '{}' ;;
      longterm) echo "An error occurred (AccessDenied) when calling the GetScopedCredentials operation: Cannot call GetScopedCredentials with long-term credentials. Use GetSessionToken to obtain temporary security credentials first and then call GetScopedCredentials with those credentials." >&2; exit 254 ;;
      root) echo "An error occurred (AccessDenied) when calling the GetScopedCredentials operation: Root sessions are not allowed" >&2; exit 254 ;;
      malformed) echo "An error occurred (MalformedPolicyDocument) when calling the GetScopedCredentials operation: Invalid service prefix for action 'x'" >&2; exit 254 ;;
      expired) echo "Error when retrieving token from sso: Token has expired and refresh failed" >&2; exit 255 ;;
      *) echo "$good" ;;
    esac ;;
  *) exit 3 ;;
esac
EOF
chmod +x "$TMP/bin/aws"
PATH="$TMP/bin:$PATH"; export PATH
command -v aws | grep -q "^$TMP/bin/" || { echo "FAIL: the fake aws is not first in the PATH"; exit 1; }

# run <args…>: OUT/ERR/RC of the helper; the log of fake calls is reset
run() { : > "$FAKE_AWS_LOG"; ( cd "$TMP/cwd" && bash "$SCOPED" "$@" ) >"$TMP/out" 2>"$TMP/err"; RC=$?; OUT="$(cat "$TMP/out")"; ERR="$(cat "$TMP/err")"; }
has() { grep -qF -- "$2" <<<"$3" || ko "$1: lacks '$2'"; }
hasnt() { if grep -qF -- "$2" <<<"$3"; then ko "$1: has '$2'"; fi; }
# the real call (not 'help'): its line of the log
real_call() { awk -F'\t' '$2 == "sts" && $3 == "get-scoped-credentials" && $4 != "help" {print; exit}' "$FAKE_AWS_LOG" 2>/dev/null; }
arg_after() { # $1 option -> the argument that follows it in the real call
  real_call | awk -F'\t' -v o="$1" '{for (i = 2; i < NF; i++) if ($i == o) {print $(i + 1); exit}}'
}
no_real_call() { [ -z "$(real_call)" ] || ko "$1: STS was called"; }

# --- 1. a good run: the output of credential_process
run --source-profile dev --region eu-west-1
[ "$RC" = 0 ] || ko "ok: exit $RC ($ERR)"
jq -e --arg k "$M_KEY" --arg s "$M_SECRET" --arg t "$M_TOKEN" --arg e "$M_EXP" \
  '.Version == 1 and .AccessKeyId == $k and .SecretAccessKey == $s and .SessionToken == $t and .Expiration == $e and (keys | length == 5)' \
  <<<"$OUT" >/dev/null || ko "ok: stdout is not the credential_process JSON (Version 1 and the 4 fields, nothing else)"
[ "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" = 1 ] || ko "ok: stdout is more than one line"
[ -z "$ERR" ] || ko "ok: stderr is not empty"
# credential_process runs on every aws command of the agent: a good run starts the AWS CLI once
[ "$(wc -l < "$FAKE_AWS_LOG" | tr -d ' ')" = 1 ] || ko "ok: the aws CLI was started $(wc -l < "$FAKE_AWS_LOG" | tr -d ' ') times, expected 1 (region given)"

# --- 2. what reaches STS
[ "$(arg_after --profile)" = dev ] || ko "args: --profile is not the source profile"
[ "$(arg_after --region)" = eu-west-1 ] || ko "args: --region is not eu-west-1"
[ "$(arg_after --scoped-session-description)" = infra-agent-harness ] || ko "args: description is not infra-agent-harness"
[ "$(arg_after --policy)" = "$(jq -c . "$POLICY")" ] || ko "args: --policy is not the pack policy, minified"
[ -z "$(arg_after --duration-seconds)" ] || ko "args: --duration-seconds given without --duration"
[ "$(arg_after --output)" = json ] || ko "args: --output is not json"
run --source-profile dev --region eu-west-1 --duration 900
[ "$(arg_after --duration-seconds)" = 900 ] || ko "args: --duration 900 did not arrive as --duration-seconds 900"
echo '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"ec2:Describe*","Resource":"*"}]}' > "$TMP/mine.json"
run --source-profile dev --region eu-west-1 --policy "$TMP/mine.json"
[ "$(arg_after --policy)" = "$(jq -c . "$TMP/mine.json")" ] || ko "args: --policy file is not the one sent"
# the values of the answer are never an argument
run --source-profile dev --region eu-west-1
for m in "$M_KEY" "$M_SECRET" "$M_TOKEN"; do hasnt "log" "$m" "$(cat "$FAKE_AWS_LOG")"; done

# --- 3. no source profile
run --region eu-west-1
[ "$RC" != 0 ] || ko "no profile: exit 0"
has "no profile" "--source-profile is required" "$ERR"; [ -z "$OUT" ] || ko "no profile: stdout not empty"; no_real_call "no profile"
run --source-profile
[ "$RC" != 0 ] || ko "profile without value: exit 0"
run --source-profile dev --region eu-west-1 --bogus
[ "$RC" != 0 ] || ko "unknown argument: exit 0"; has "unknown argument" "unknown argument" "$ERR"

# --- 4. no region: the global endpoint does not offer the operation
run --source-profile dev
[ "$RC" != 0 ] || ko "no region: exit 0"
has "no region" "no region" "$ERR"; has "no region" "global STS endpoint" "$ERR"; [ -z "$OUT" ] || ko "no region: stdout not empty"; no_real_call "no region"
AWS_REGION=eu-west-3 run --source-profile dev
if [ "$RC" != 0 ] || ! [ "$(arg_after --region)" = eu-west-3 ]; then ko "region from AWS_REGION: rc=$RC region=$(arg_after --region)"; fi
AWS_DEFAULT_REGION=eu-west-2 run --source-profile dev
if [ "$RC" != 0 ] || ! [ "$(arg_after --region)" = eu-west-2 ]; then ko "region from AWS_DEFAULT_REGION"; fi
FAKE_PROFILE_REGION=eu-north-1 run --source-profile dev
if [ "$RC" != 0 ] || ! [ "$(arg_after --region)" = eu-north-1 ]; then ko "region from the profile"; fi
AWS_REGION=eu-west-3 run --source-profile dev --region eu-south-2
[ "$(arg_after --region)" = eu-south-2 ] || ko "--region does not win over AWS_REGION"

# --- 5. a CLI without the operation
FAKE_MODE=noop run --source-profile dev --region eu-west-1
[ "$RC" != 0 ] || ko "old CLI: exit 0"
has "old CLI" "get-scoped-credentials" "$ERR"; has "old CLI" "aws-cli/2.39.2" "$ERR"; has "old CLI" "newer AWS CLI" "$ERR"
[ -z "$OUT" ] || ko "old CLI: stdout not empty"

# --- 6. STS refuses: exit code and message come through, no value does
FAKE_MODE=stserr run --source-profile dev --region eu-west-1
[ "$RC" = 254 ] || ko "STS error: exit $RC, expected the 254 of aws"
has "STS error" "the session of an IAM user cannot be scoped" "$ERR"; has "STS error" "ValidationError" "$ERR"
[ -z "$OUT" ] || ko "STS error: stdout not empty"
for m in "$M_KEY" "$M_SECRET" "$M_TOKEN"; do hasnt "STS error stderr" "$m" "$ERR"; hasnt "STS error stdout" "$m" "$OUT"; done
for m in notoken noexp nokey nosecret nocreds; do
  FAKE_MODE=$m run --source-profile dev --region eu-west-1
  [ "$RC" != 0 ] || ko "incomplete answer ($m): exit 0"; [ -z "$OUT" ] || ko "incomplete answer ($m): stdout not empty"
  for v in "$M_KEY" "$M_SECRET" "$M_TOKEN"; do hasnt "incomplete answer ($m) stderr" "$v" "$ERR"; done
done

# --- 7. the policy
jq -e . "$POLICY" >/dev/null || ko "policy: not valid JSON"
len="$(jq -c . "$POLICY" | tr -d '\n' | wc -c | tr -d ' ')"
[ "$(( len ))" -le 2048 ] || ko "policy: $len characters minified, STS accepts 2048"
# STS rejects a wildcard in the service prefix ('*:Describe*' gave MalformedPolicyDocument on a real account)
jq -e '[.Statement[] | .Action | if type == "array" then .[] else . end | select(test("^[a-z0-9-]+:[A-Za-z*]+$") | not)] | length == 0' "$POLICY" >/dev/null \
  || ko "policy: an action without a service name: $(jq -c '[.Statement[] | .Action | if type == "array" then .[] else . end | select(test("^[a-z0-9-]+:[A-Za-z*]+$") | not)]' "$POLICY")"
for a in ec2:Describe* eks:Describe* eks:List* ecs:Describe* s3:List* iam:List* iam:Get* rds:Describe* lambda:List* \
         logs:FilterLogEvents cloudwatch:Get* cloudformation:Describe* cloudtrail:LookupEvents sts:GetCallerIdentity \
         elasticloadbalancing:Describe* autoscaling:Describe* route53:List* apigateway:GET; do
  jq -e --arg a "$a" 'any(.Statement[]; .Effect == "Allow" and (.Action | index($a)))' "$POLICY" >/dev/null || ko "policy: Allow lacks $a"
done
for a in secretsmanager:Get* ssm:Get* dynamodb:Get* dynamodb:BatchGet* sts:AssumeRole sts:Get*; do
  jq -e --arg a "$a" 'any(.Statement[]; .Effect == "Allow" and (.Action | index($a)))' "$POLICY" >/dev/null && ko "policy: Allow must not grant $a"
done
for a in secretsmanager:GetSecretValue secretsmanager:BatchGetSecretValue 'ssm:GetParameter*' 's3:GetObject*' kms:Decrypt \
         ecr:GetAuthorizationToken sts:GetSessionToken sts:GetFederationToken 'sts:AssumeRole*' lambda:GetFunction \
         iam:GetCredentialReport ec2:GetPasswordData; do
  jq -e --arg a "$a" 'any(.Statement[]; .Effect == "Deny" and (.Action | index($a)))' "$POLICY" >/dev/null || ko "policy: Deny lacks $a"
done
for r in 'arn:aws:apigateway:*::/apikeys' 'arn:aws:apigateway:*::/apikeys/*' 'arn:aws:apigateway:*::/usageplans/*/keys' 'arn:aws:apigateway:*::/usageplans/*/keys/*'; do
  jq -e --arg r "$r" 'any(.Statement[]; .Effect == "Deny" and .Action == "apigateway:GET" and (.Resource | index($r)))' "$POLICY" >/dev/null || ko "policy: apigateway:GET not denied on $r"
done
jq -e 'any(.Statement[]; .Effect == "Deny" and (.Action | tostring | test("apigateway:\\*|apigateway:Get")))' "$POLICY" >/dev/null && ko "policy: the rest of apigateway reads must stay allowed"
jq -e 'any(.Statement[]; .Effect == "Deny" and (.Action | index("sts:GetCallerIdentity")))' "$POLICY" >/dev/null && ko "policy: sts:GetCallerIdentity must stay allowed"
# the helper refuses a policy that is too long, not JSON, or missing
{ printf '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["'; i=0; while [ "$i" -lt 150 ]; do printf 'ec2:DescribeInstances%03d","' "$i"; i=$((i + 1)); done; printf 'ec2:DescribeVpcs"],"Resource":"*"}]}\n'; } > "$TMP/long.json"
[ "$(jq -c . "$TMP/long.json" | tr -d '\n' | wc -c | tr -d ' ')" -gt 2048 ] || ko "test setup: long policy is not long"
run --source-profile dev --region eu-west-1 --policy "$TMP/long.json"
[ "$RC" != 0 ] || ko "long policy: exit 0"; has "long policy" "at most 2048" "$ERR"; no_real_call "long policy"
echo "not json" > "$TMP/bad.json"
run --source-profile dev --region eu-west-1 --policy "$TMP/bad.json"
[ "$RC" != 0 ] || ko "bad policy: exit 0"; has "bad policy" "not valid JSON" "$ERR"; no_real_call "bad policy"
printf '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["ec2:Describe*","*:List*"],"Resource":"*"}]}\n' > "$TMP/wild.json"
run --source-profile dev --region eu-west-1 --policy "$TMP/wild.json"
[ "$RC" != 0 ] || ko "wildcard policy: exit 0"; has "wildcard policy" "'*:List*'" "$ERR"; has "wildcard policy" "service name" "$ERR"; no_real_call "wildcard policy"
run --source-profile dev --region eu-west-1 --policy "$TMP/none.json"
[ "$RC" != 0 ] || ko "missing policy: exit 0"; has "missing policy" "not found" "$ERR"; no_real_call "missing policy"

# --- 7b. what to do about the refusals of real accounts
for m in "longterm:uses access keys" "root:root user" "malformed:service name" "expired:aws sso login --profile dev"; do
  FAKE_MODE="${m%%:*}" run --source-profile dev --region eu-west-1
  [ "$RC" != 0 ] || ko "refusal ${m%%:*}: exit 0"; has "refusal ${m%%:*}" "STS refused" "$ERR"; has "refusal ${m%%:*}" "${m#*:}" "$ERR"
done
FAKE_MODE=stserr run --source-profile dev --region eu-west-1
for h in "uses access keys" "root user" "service name" "aws sso login"; do hasnt "other refusal: no hint" "$h" "$ERR"; done

# --- 8. duration
for d in abc 0 129601 -5; do
  run --source-profile dev --region eu-west-1 --duration "$d"
  [ "$RC" != 0 ] || ko "duration $d: exit 0"; no_real_call "duration $d"
done
run --source-profile dev --region eu-west-1 --duration 129600
[ "$RC" = 0 ] || ko "duration 129600: exit $RC"

# --- 9. nothing on disk, no value on stderr, whatever happened
run --source-profile dev --region eu-west-1
[ -z "$(ls -A "$TMP/tmpdir")$(ls -A "$TMP/cwd")" ] || ko "a file was left in TMPDIR or the working directory"
for m in "$M_KEY" "$M_SECRET" "$M_TOKEN"; do hasnt "stderr" "$m" "$ERR"; done
bash -n "$SCOPED" || ko "aws-scoped: syntax"
bash "$SCOPED" --help | grep -q "aws-scoped --source-profile" || ko "--help does not show the usage"

[ "$fail" = 0 ] && echo "aws-scoped: ok" || exit 1
