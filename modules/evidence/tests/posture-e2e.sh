#!/usr/bin/env bash
# End-to-end test of `bin/evidence posture` (the security summary of each machine through the evidence store) with the
# real server.py on 127.0.0.1, a throwaway HOME and token, and two simulated machines (IAH_MACHINE + own state dir).
# Touches nothing real. Usage: bash modules/evidence/tests/posture-e2e.sh
# 'cond && ok || ko' is intended: ko exits.
# shellcheck disable=SC2015
set -euo pipefail
for need in zstd openssl python3 jq; do command -v "$need" >/dev/null 2>&1 || { echo "posture-e2e: this test needs '$need'"; exit 1; }; done
MOD="$(cd "$(dirname "$0")/.." && pwd)"
HARNESS="$(cd "$MOD/../.." && pwd)"
# shellcheck source-path=SCRIPTDIR source=../../../tests/lib/portable.sh
. "$HARNESS/tests/lib/portable.sh"   # grep_q
T="$(cd "$(mktemp -d)" && pwd -P)"; SRV_PID=""
cleanup() { [ -n "$SRV_PID" ] && kill "$SRV_PID" 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
[ -d "$HOME/.local/share/mise/shims" ] && export PATH="$HOME/.local/share/mise/shims:$PATH"
export HOME="$T/home"; mkdir -p "$HOME"
unset EVIDENCE_KEY EVIDENCE_CLIENT_CONF EVIDENCE_ARCHIVE IAH_EVIDENCE_CONF IAH_REPO IAH_MODULES IAH_LANG IAH_METHOD IAH_HOOK_LOG XDG_STATE_HOME
ok() { printf '  OK   %s\n' "$*"; }
ko() { printf '  FAIL %s\n' "$*"; exit 1; }
mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }
EV="$MOD/bin/evidence"
PORT="$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')"

CONF="$HOME/.config/infra-agent-harness"; CLI="$CONF/clip"
mkdir -p "$T/conf" "$T/data" "$CLI"
openssl rand -hex 32 > "$T/conf/token"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 1 -subj "/CN=localhost" \
  -addext "subjectAltName=DNS:localhost,IP:127.0.0.1" -keyout "$T/conf/server.key" -out "$T/conf/server.crt" 2>/dev/null
cp "$T/conf/server.crt" "$T/conf/token" "$CLI/"; echo "https://localhost:$PORT" > "$CLI/url"
CLIP_CONF="$T/conf" CLIP_DATA="$T/data" CLIP_BIND=127.0.0.1 CLIP_PORT="$PORT" python3 "$MOD/server/server.py" 2>/dev/null &
SRV_PID=$!
for _ in $(seq 20); do curl -s --cacert "$CLI/server.crt" "https://localhost:$PORT/health" | grep_q ok && break; sleep 0.3; done
printf 'server_host=localhost\nserver_port=%s\n' "$PORT" > "$CONF/evidence.conf"

# A decision log with one block, made up
LOG="$T/hook.jsonl"
printf '%s\n' '{"ts":"2030-01-30T10:00:00Z","hook":"credential-guard","decision":"block","reason":"credential ~/.ssh/id_rsa: given to '"'cat'"'","cwd":"/home/alice/work/acme","command":"cat ~/.ssh/id_rsa"}' > "$LOG"
export IAH_HOOK_LOG="$LOG" IAH_TODAY=2030-02-01
A="$T/stateA"; B="$T/stateB"
machine_a() { XDG_STATE_HOME="$A" IAH_MACHINE=host-a "$@"; }
machine_b() { XDG_STATE_HOME="$B" IAH_MACHINE=host-b "$@"; }
PA="$A/infra-agent-harness/posture"; PB="$B/infra-agent-harness/posture"

machine_a "$EV" posture sync | grep_q "uploaded host-a\." && ok "A builds its summary and uploads it" || ko "A upload"
[ "$(mode "$PA")" = 700 ] && [ "$(mode "$PA/host-a.json")" = 600 ] && ok "A: directory 700, file 600" || ko "A modes"
jq -e '.machine == "host-a" and .blocks.total == 1 and .blocks.real == 1 and (.doctor.issues | type) == "array"' "$PA/host-a.json" >/dev/null \
  && ok "the summary has the machine, the block counts and the doctor issues" || ko "A content"
grep -q 'id_rsa\|cat ' "$PA/host-a.json" && ko "the summary holds the command or the reason" || ok "no command and no reason in the summary"

machine_b "$EV" posture sync | grep_q "uploaded host-b\." && ok "B uploads its own" || ko "B upload"
jq -e '.machine == "host-a"' "$PB/host-a.json" >/dev/null && [ "$(mode "$PB/host-a.json")" = 600 ] && ok "B has A's summary (file 600)" || ko "B pull"
machine_a "$EV" posture pull | grep_q "1 machine summary" && jq -e '.machine == "host-b"' "$PA/host-b.json" >/dev/null && ok "A pulls B's" || ko "A pull"

machine_a "$EV" posture sync | grep_q "host-a unchanged, not uploaded" && ok "unchanged summary: nothing uploaded again" || ko "no re-upload"
n="$(find "$T/data/harness-posture" -name '*.tar.zst' | wc -l | tr -d ' ')"; [ "$n" = 2 ] && ok "the store holds 2 packages (one per machine)" || ko "package count $n"

# A change goes up as a new package; the other machine takes the newest
printf '%s\n' '{"ts":"2030-01-31T10:00:00Z","hook":"ro-guard","decision":"block","reason":"x '"'kubectl'"'","cwd":"/home/alice/work/acme","command":"kubectl delete x"}' >> "$LOG"
sleep 1; machine_a "$EV" posture sync | grep_q "uploaded host-a\." && ok "a changed summary is uploaded as a new package" || ko "changed upload"
machine_b "$EV" posture pull >/dev/null && jq -e '.blocks.total == 2' "$PB/host-a.json" >/dev/null && ok "B takes the newest of A" || ko "newest"
[ ! -e "$PB/host-b.json.new" ] && [ "$(find "$PB" -maxdepth 1 -name '.pull.*' | wc -l | tr -d ' ')" = 0 ] && ok "no half-written files left" || ko "leftovers"

# A machine never gets its own file overwritten from the store, and what comes down is cleaned
mkdir -p "$T/evil"; printf '%s' '{"schema":1,"machine":"host-c","generated_at":"2030-02-01T09:00:00+01:00","ro_mode":true,"doctor":{"ok":1,"warn":1,"fail":0,"issues":[{"id":"x","level":"warn","message":"m","command":"SECRET-CMD"}]},"blocks":null,"token":"SECRET-TOKEN"}' > "$T/evil/host-c.json"
tar -C "$T/evil" -cf - host-c.json | zstd -q -c > "$T/evil/p.tar.zst"
curl -s --fail --cacert "$CLI/server.crt" -X PUT -H "X-Clip-Token: $(cat "$CLI/token")" -T "$T/evil/p.tar.zst" "https://localhost:$PORT/ev/harness-posture/host-c.20300201T080000Z.tar.zst" >/dev/null
printf 'not a tar' | zstd -q -c > "$T/evil/bad.tar.zst"
curl -s --fail --cacert "$CLI/server.crt" -X PUT -H "X-Clip-Token: $(cat "$CLI/token")" -T "$T/evil/bad.tar.zst" "https://localhost:$PORT/ev/harness-posture/host-d.20300201T080000Z.tar.zst" >/dev/null
machine_a "$EV" posture pull 2>&1 | grep_q "host-d.*not a summary" && ok "a package that is not a summary is skipped, said" || ko "bad package"
[ ! -e "$PA/host-d.json" ] && jq -e '.machine == "host-c" and .ro_mode == true' "$PA/host-c.json" >/dev/null && ok "a valid one from a third machine arrives" || ko "host-c"
grep -q 'SECRET' "$PA/host-c.json" && ko "unknown fields were kept" || ok "unknown fields (a token, a command) are dropped"
jq -e '.machine == "host-a"' "$PA/host-a.json" >/dev/null && ok "A's own file is its own" || ko "own file"

"$EV" posture status | grep_q "store: " && ok "status" || ko "status"
# Store not reachable: pending, exit 0, own summary still built
cp "$CLI/url" "$T/url.on"; echo "https://localhost:1" > "$CLI/url"
machine_b "$EV" posture sync | grep_q "pending" && ok "store unreachable: pending, no error" || ko "offline"
cp "$T/url.on" "$CLI/url"
# No client configured at all
EVIDENCE_CLIENT_CONF="$T/none" machine_b "$EV" posture sync | grep_q "not reachable" && ok "client not configured: pending, no error" || ko "unconfigured"
echo "ALL TESTS PASSED"
