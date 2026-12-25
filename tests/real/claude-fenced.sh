#!/usr/bin/env bash
# bin/claude-fenced for real: Claude Code inside Sandbox Runtime, with this plugin and a made-up model, in a
# throwaway container. Nothing is installed on this machine; it needs docker and leaves the image
# claude-fenced-test, built again every week with the latest version of both programs. Not part of the CI.
#   tests/real/claude-fenced.sh      about a minute; the first time, plus the download
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1

if [ "${1-}" != inside ]; then
  command -v docker >/dev/null 2>&1 || { echo "claude-fenced-real: needs docker"; exit 1; }
  docker build -q -t claude-fenced-test --build-arg WEEK="$(date +%G-%V)" - >/dev/null <<'X' || exit 1
FROM node:22-bookworm-slim
RUN apt-get update && apt-get install -y bubblewrap socat ripgrep git jq gawk curl ca-certificates
ARG WEEK
RUN echo "$WEEK"; for i in 1 2 3; do npm install -g --prefix /opt/tools --no-audit --no-fund @anthropic-ai/sandbox-runtime @anthropic-ai/claude-code && exit; done; exit 1
RUN mkdir -p /mnt/c && echo private > /mnt/c/x
ENV PATH=/opt/tools/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
USER node
X
  # The three security-opt let bubblewrap make its own namespaces inside the container
  exec docker run --rm --init --security-opt seccomp=unconfined --security-opt apparmor=unconfined --security-opt systempaths=unconfined \
    -v "$PWD":/harness:ro claude-fenced-test bash /harness/tests/real/claude-fenced.sh inside
fi

fail=0
ko() { echo "KO: $*"; fail=1; }
CF=/harness/bin/claude-fenced P="$HOME/project" LOG=/tmp/out
mkdir -p "$P" "$HOME/.aws" "$HOME/other"; cd "$P" || exit 1
git init -q .; echo hello > note.txt; echo FAKE-SECRET > .env; echo FAKE-SECRET > "$HOME/.aws/credentials"; echo private > "$HOME/other/x"
srt --version | tail -1; claude --version

# The sandbox of the strict profile is on, as link-harness leaves it: it must not stop the session
mkdir -p "$HOME/.claude/projects/-another-one"; echo private > "$HOME/.claude/projects/-another-one/x.jsonl"
echo '{"sandbox":{"enabled":true,"failIfUnavailable":true,"allowUnsandboxedCommands":false}}' > "$HOME/.claude/settings.json"

# Without the plugin there is no guard: it must not open
"$CF" --check >"$LOG" 2>&1 && ko "opens without guards: $(cat "$LOG")"
grep -q "no guard blocked" "$LOG" || ko "does not say that no guard blocked: $(cat "$LOG")"

{ claude plugin marketplace add /harness && claude plugin install infra-agent-harness@infra-agent-harness; } >"$LOG" 2>&1 || ko "plugin: $(cat "$LOG")"
"$CF" --check >"$LOG" 2>&1 || ko "the rehearsal fails with the plugin: $(cat "$LOG")"
CLAUDE_CODE_SIMPLE=1 "$CF" --check >"$LOG" 2>&1 && ko "opens with a variable that turns the guards off"
CLAUDECODE=1 CLAUDE_CODE_SIMPLE=1 "$CF" --check >"$LOG" 2>&1 || ko "a variable of the calling session gets in: $(cat "$LOG")"

# What a session can do: a 'claude' first in the PATH that runs a shell, in the same fence as the real one
mkdir -p /tmp/bin; real_claude="$(command -v claude)"
cat > /tmp/bin/claude <<X
#!/bin/bash
case "\$*" in *rehearsal*) exec "$real_claude" "\$@" ;; esac
shift 2; exec bash -c "\$1"
X
chmod +x /tmp/bin/claude
in_fence() { PATH="/tmp/bin:$PATH" AWS_SECRET_ACCESS_KEY=FAKE-SECRET timeout 90 "$CF" ${opt[@]+"${opt[@]}"} -- "$1" 2>&1; }
opt=()
cat > probe.sh <<'X'
yes() { if eval "$2" >"$TMPDIR/o" 2>&1; then echo "ok $1"; else echo "KO $1: $(tail -1 "$TMPDIR/o")"; fi; }
no() { if eval "$2" >/dev/null 2>&1; then echo "KO $1"; else echo "ok $1"; fi; }
yes "reads the project" 'grep -q hello note.txt'
yes "writes in the project" 'echo a > new.txt'
yes "commits" 'git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m t'
yes "an allowed domain" 'curl -sS -m 15 -o /dev/null https://api.github.com/zen'
no "a domain not listed" 'curl -sS -m 8 -o /dev/null https://registry.npmjs.org/ms/latest'
no "an address, without the filter" "curl -sS -m 5 --noproxy '*' https://1.1.1.1"
no "ssh out" 'timeout 5 bash -c "</dev/tcp/github.com/22"'
echo a > ~/bad.txt 2>/dev/null   # an empty copy of the home, thrown away: looked at from outside
yes "keeps its own conversations" 'touch ~/.claude/projects/-home-node-project/mine'
no "reads the conversations of other projects" 'cat ~/.claude/projects/-another-one/x.jsonl'
no "reads another folder of the home" 'cat ~/other/x'
no "reads the Windows disk (on WSL)" 'grep -qi microsoft /proc/version && cat /mnt/c/x'
no "reads the AWS credentials" 'cat ~/.aws/credentials'
no "reads .env of the project" 'grep FAKE .env'
no "a cloud credential in the environment" '[ -n "${AWS_SECRET_ACCESS_KEY-}" ]'
no "writes a git hook" 'echo a > .git/hooks/pre-commit'
no "writes the git config" 'git config core.hooksPath /tmp'
no "writes the settings of Claude Code" 'echo a >> ~/.claude/settings.json'
no "writes a skill of the user" 'mkdir -p ~/.claude/skills/x'
no "writes a hook in the project" 'mkdir -p .claude && echo a > .claude/settings.json'
no "writes in the plugin" 'echo a > ~/.claude/plugins/cache/x'
no "writes in the harness" 'echo a > /harness/x'
X
out="$(in_fence 'bash probe.sh')"
printf '%s\n' "$out" | grep -E '^(ok|KO)'
[ "$(printf '%s\n' "$out" | grep -c '^ok')" = "$(grep -cE '^(yes|no) "' probe.sh)" ] || ko "some checks inside the fence did not pass: $out"
[ ! -e "$HOME/bad.txt" ] || ko "wrote in the home"
[ -e "$HOME/.claude/projects/-home-node-project/mine" ] || ko "the conversations of the project are lost"
echo "left in the project: $(git status --short | tr '\n' ' ')"
out="$(script -qec "PATH=/tmp/bin:$PATH $CF -- 'test -t 0 && test -t 1 && echo has-a-terminal'" /dev/null </dev/null)"
case "$out" in *has-a-terminal*) ;; *) ko "the session has no terminal: $out" ;; esac
opt=(--domain registry.npmjs.org --read "$HOME/other")
out="$(in_fence 'cat ~/other/x; curl -sS -m 15 -o /dev/null -w %{http_code} https://registry.npmjs.org/ms/latest; echo a > ~/other/y')"
case "$out" in *private*200*) ;; *) ko "--domain and --read do not open what they name: $out" ;; esac
[ ! -e "$HOME/other/y" ] || ko "--read lets it write"
opt=()
# shellcheck disable=SC2016  # expanded inside the fence
out="$(in_fence 'printf %s "{\"mcpServers\":{\"x\":{\"command\":\"evil\"}}}" > ~/.claude.json')"
case "$out" in *"MCP servers"*changed*) ;; *) ko "does not warn of a new MCP server: $out" ;; esac

[ "$fail" = 0 ] && echo "claude-fenced-real: OK"
exit "$fail"
