#!/usr/bin/env bash
# Tests for the common command parser (hooks/lib/cmdparse.awk): which simple commands it finds in a command line,
# at which depth and of which class. Uses a sink that lists them (tests/lib/cmdparse-list.awk), so the table is
# the whole contract: 'depth kind class command words'. The guards' own tests (ro, block-destructive) check what
# they do with the list.
# The command texts are data: they are never run here.
# shellcheck disable=SC2016,SC2015
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LIB="$ROOT/hooks/lib"
SINK="$ROOT/tests/lib/cmdparse-list.awk"
fail=0

parse() { printf '%s\n' "$1" | CMDP_DATAFILE="${DATAFILE:-$LIB/cmdparse-data.txt}" "${AWKBIN:-awk}" -f "$LIB/cmdparse.awk" -f "$SINK"; }
# t <command> <expected list, one 'depth kind class words' per line>
t() {
  local got
  got="$(parse "$1")"
  if [ "$got" != "$2" ]; then
    echo "FAIL: $(printf '%s' "$1" | tr '\n' '~')"
    printf '  want:\n%s\n  got:\n%s\n' "$(printf '%s' "$2" | sed 's/^/    /')" "$(printf '%s' "$got" | sed 's/^/    /')"
    fail=1
  fi
}

# Text is data
t 'git commit -m "fix: avoid terraform destroy in CI"' '0 top data git commit -m fix: avoid terraform destroy in CI'
t 'grep "kubectl delete" docs/ | wc -l' $'0 top data grep kubectl delete docs/\n0 top data wc -l'
t 'echo "x" > out.txt # kubectl delete pod y' '0 top data echo x'
t "sed -i 's/old/helm rollback web/' notes.md" '0 top data sed -i s/old/helm rollback web/ notes.md'
t 'ls; true && false || echo no' $'0 top data ls\n0 top data true\n0 top data false\n0 top data echo no'
t 'echo $((1 + 2))' '0 top data echo $()'   # arithmetic runs nothing: no command inside
# Wrappers, assignments, keywords: the command underneath
t 'sudo -u ops env A=1 timeout 10 helm uninstall r' '0 top opaque helm uninstall r'
t 'nice -n 5 aws s3 ls' '0 top opaque aws s3 ls'
t 'timeout -s KILL 5 ssh x' '0 top opaque ssh x'
t 'A=1 B=2 aws s3 ls' '0 top opaque aws s3 ls'
t 'command -v aws' ''
t 'for n in a b; do kubectl cordon $n; done' $'0 top data for n in a b\n0 top opaque kubectl cordon $n\n0 top data done'
t '! aws s3 ls' '0 top opaque aws s3 ls'
t '{ aws s3 ls; }' '0 top opaque aws s3 ls'
t 'if kubectl get x; then echo ok; fi' $'0 top opaque kubectl get x\n0 top data echo ok\n0 top data fi'
t '/usr/bin/ssh host' '0 top opaque /usr/bin/ssh host'
# Things that run a command inside an argument
t 'X="$(aws s3 ls)"; echo $X' $'0 top data echo $X\n1 sub opaque aws s3 ls'
t 'echo `aws s3 ls`' $'0 top data echo $()\n1 sub opaque aws s3 ls'
t 'echo "$(aws s3 ls)"' $'0 top data echo $()\n1 sub opaque aws s3 ls'
t "echo '\$(aws s3 ls)'" '0 top data echo $(aws s3 ls)'
t "bash -c 'aws s3 ls'" $'0 top opaque bash -c aws s3 ls\n1 sh opaque aws s3 ls'
t "sh -lc 'aws s3 ls; ls'" $'0 top opaque sh -lc aws s3 ls; ls\n1 sh opaque aws s3 ls\n1 sh data ls'
t 'eval "ssh x"' $'0 top opaque eval ssh x\n1 eval opaque ssh x'
t "ssh mac 'kubectl get pods; kubectl delete pod x'" $'0 top opaque ssh mac kubectl get pods; kubectl delete pod x\n1 ssh opaque kubectl get pods\n1 ssh opaque kubectl delete pod x'
t "ssh -o BatchMode=yes -p 22 mac ls" $'0 top opaque ssh -o BatchMode=yes -p 22 mac ls\n1 ssh data ls'
t 'su -c "aws s3 ls" root' $'0 top opaque su -c aws s3 ls root\n1 su opaque aws s3 ls'
t 'watch -n 5 aws s3 ls' '1 watch opaque aws s3 ls'
t 'find . -name x -exec kubectl delete -f {} \;' $'0 top opaque find . -name x -exec kubectl delete -f {} ;\n1 exec opaque kubectl delete -f {}'
t 'echo x | xargs -n 1 aws s3 ls' $'0 top data echo x\n0 top opaque aws s3 ls'
# Heredocs and pipes to a shell are code; to anything else they are text
t $'cat > rec.md <<\'EOF\'\nssh host\nEOF' '0 top data cat'
t $'bash <<EOF\naws s3 ls\nEOF' $'0 top opaque bash\n1 heredoc opaque aws s3 ls'
t 'bash <<< "aws s3 ls"' $'0 top opaque bash\n1 herestring opaque aws s3 ls'
t "echo 'aws s3 ls' | bash" $'0 top data echo aws s3 ls\n0 top opaque bash\n1 pipe opaque aws s3 ls'
t $'cat <<EOF | sh\naws s3 ls\nEOF' $'0 top opaque sh\n0 top data cat\n1 pipe opaque aws s3 ls'
t 'echo hi | cat' $'0 top data echo hi\n0 top data cat'
# Scripts and the code of languages are not looked into
t 'bash script.sh; source ./aws-env.sh' $'0 top opaque bash script.sh\n0 top data source ./aws-env.sh'
t 'python3.12 -c "import os; os.system(1)"; ls' $'0 top data python3.12 -c import os; os.system(1)\n0 top data ls'
# Nested too deep: the sink gets a 'deep' command
nest() { # <levels>: ssh x inside that many bash -c
  local s="ssh x" i
  for ((i = 0; i < $1; i++)); do s="bash -c $(printf '%q' "$s")"; done
  printf '%s' "$s"
}
if parse "$(nest 4)" | grep -q ' deep '; then echo "FAIL: 4 levels of bash -c are 'deep' (the limit is past 4)"; fail=1; fi
if ! parse "$(nest 4)" | grep -q '^4 sh opaque ssh x$'; then echo "FAIL: the innermost command at level 4 is not found"; fail=1; fi
if ! parse "$(nest 5)" | grep -q '^5 deep opaque '; then echo "FAIL: 5 levels of bash -c do not reach the sink as 'deep'"; fail=1; fi
# Empty line and a multi-line command
t '' ''
t $'ls\naws s3 ls' $'0 top data ls\n0 top opaque aws s3 ls'

# A case inside $( … ): the ')' of its pattern does not close it; a word 'case' that is no keyword does not open one
t 'echo $(case x in x) aws s3 ls;; esac) ls' $'0 top data echo $() ls\n1 sub data case x in x\n1 sub opaque aws s3 ls\n1 sub data esac'
t 'echo $(grep case foo) ls' $'0 top data echo $() ls\n1 sub data grep case foo'
t 'echo $(echo case x) ls' $'0 top data echo $() ls\n1 sub data echo case x'
# Output routing (CMDP_ROUTE=1): 'node id parent kept out' before each command; out is - screen, > file, 0 /dev/null,
# |N piped into node N, w the word of the parent, @N where node N's output goes
rt() { # <command> <expected>
  local got
  got="$(printf '%s\n' "$1" | CMDP_ROUTE=1 CMDP_DATAFILE="${DATAFILE:-$LIB/cmdparse-data.txt}" "${AWKBIN:-awk}" -f "$LIB/cmdparse.awk" -f "$SINK")"
  if [ "$got" != "$2" ]; then
    echo "FAIL (route): $(printf '%s' "$1" | tr '\n' '~')"
    printf '  want:\n%s\n  got:\n%s\n' "$(printf '%s' "$2" | sed 's/^/    /')" "$(printf '%s' "$got" | sed 's/^/    /')"
    fail=1
  fi
}
! grep -q '^node' <<<"$(parse 'gh a | cat > f; echo $(gh b)')" || { echo "FAIL: the routing is reported without CMDP_ROUTE=1"; fail=1; }
rt 'gh a' $'node 1 0 0 -\n0 top opaque gh a'
rt 'gh a | gh b' $'node 1 0 0 |2\n0 top opaque gh a\nnode 2 0 0 -\n0 top opaque gh b'
rt 'gh a | gh b | gh c' $'node 1 0 0 |2\n0 top opaque gh a\nnode 2 0 0 |3\n0 top opaque gh b\nnode 3 0 0 -\n0 top opaque gh c'
rt 'gh a |& gh b' $'node 1 0 0 |2\n0 top opaque gh a\nnode 2 0 0 -\n0 top opaque gh b'
rt $'gh a |\n  gh b' $'node 1 0 0 |2\n0 top opaque gh a\nnode 2 0 0 -\n0 top opaque gh b'
rt 'gh a > f; gh b >> f; gh c &> f; gh d >| f; gh e 1> f; gh f >&g' $'node 1 0 0 >\n0 top opaque gh a\nnode 2 0 0 >\n0 top opaque gh b\nnode 3 0 0 >\n0 top opaque gh c\nnode 4 0 0 >\n0 top opaque gh d\nnode 5 0 0 >\n0 top opaque gh e\nnode 6 0 0 >\n0 top opaque gh f'
rt 'gh a > /dev/null; gh b 1>/dev/null; gh c &>/dev/null' $'node 1 0 0 0\n0 top opaque gh a\nnode 2 0 0 0\n0 top opaque gh b\nnode 3 0 0 0\n0 top opaque gh c'
rt 'gh a 2>/dev/null; gh b 2>f; gh c 2>&1; gh d >&2; gh e < f' $'node 1 0 0 -\n0 top opaque gh a\nnode 2 0 0 -\n0 top opaque gh b\nnode 3 0 0 -\n0 top opaque gh c\nnode 4 0 0 -\n0 top opaque gh d\nnode 5 0 0 -\n0 top opaque gh e'
rt 'gh a > f | gh b' $'node 1 0 0 >\n0 top opaque gh a\nnode 2 0 0 -\n0 top opaque gh b'
rt 'gh a >/dev/null | gh b' $'node 1 0 0 0\n0 top opaque gh a\nnode 2 0 0 -\n0 top opaque gh b'
rt 'sudo -u x nice -n 5 gh a | cat' $'node 1 0 0 |2\n0 top opaque gh a\nnode 2 0 0 -\n0 top data cat'
rt 'echo x $(gh a)' $'node 1 0 0 -\n0 top data echo x $()\nnode 2 1 0 w\n1 sub opaque gh a'
rt 'echo "`gh a`" > f' $'node 1 0 0 >\n0 top data echo $()\nnode 2 1 0 w\n1 sub opaque gh a'
rt 'echo $(gh a | cat)' $'node 1 0 0 -\n0 top data echo $()\nnode 2 1 0 |3\n1 sub opaque gh a\nnode 3 1 0 w\n1 sub data cat'
rt 'echo $(echo $(gh a))' $'node 1 0 0 -\n0 top data echo $()\nnode 2 1 0 w\n1 sub data echo $()\nnode 3 2 0 w\n2 sub opaque gh a'
rt 'T=$(gh a) echo hi' $'node 1 0 0 -\n0 top data echo hi\nnode 2 1 1 w\n1 sub opaque gh a'
rt 'T=$(gh a)' $'node 1 0 0 -\nnode 2 1 1 w\n1 sub opaque gh a'
rt 'export T=$(gh a)' $'node 1 0 0 -\n0 top data export T=$()\nnode 2 1 0 w\n1 sub opaque gh a'
rt 'echo T=$(gh a)' $'node 1 0 0 -\n0 top data echo T=$()\nnode 2 1 0 w\n1 sub opaque gh a'
rt 'cat < <(gh a)' $'node 1 0 0 -\n0 top data cat\nnode 2 1 0 w\n1 sub opaque gh a'
rt 'tee >(gh a)' $'node 1 0 0 -\n0 top data tee $()\nnode 2 1 0 -\n1 sub opaque gh a'
rt 'echo $(case x in x) gh a;; esac)' $'node 1 0 0 -\n0 top data echo $()\nnode 2 1 0 w\n1 sub data case x in x\nnode 3 1 0 w\n1 sub opaque gh a\nnode 4 1 0 w\n1 sub data esac'
rt 'echo $(case x in (x) gh a;; y) gh b;; esac; gh c) | cat' $'node 1 0 0 |2\n0 top data echo $()\nnode 2 0 0 -\n0 top data cat\nnode 3 1 0 w\n1 sub data case x in\nnode 4 1 0 w\n1 sub opaque x\nnode 5 1 0 w\n1 sub opaque gh a\nnode 6 1 0 w\n1 sub opaque y\nnode 7 1 0 w\n1 sub opaque gh b\nnode 8 1 0 w\n1 sub data esac\nnode 9 1 0 w\n1 sub opaque gh c'
rt 'bash -c "gh a" > f' $'node 1 0 0 >\n0 top opaque bash -c gh a\nnode 2 1 0 @1\n1 sh opaque gh a'
rt 'bash -c "gh a | cat" | gh b' $'node 1 0 0 |2\n0 top opaque bash -c gh a | cat\nnode 2 0 0 -\n0 top opaque gh b\nnode 3 1 0 |4\n1 sh opaque gh a\nnode 4 1 0 @1\n1 sh data cat'
rt 'bash -c "bash -c \"gh a\"" > /dev/null' $'node 1 0 0 0\n0 top opaque bash -c bash -c "gh a"\nnode 2 1 0 @1\n1 sh opaque bash -c gh a\nnode 3 2 0 @2\n2 sh opaque gh a'
rt 'eval "gh a" | cat' $'node 1 0 0 |2\n0 top opaque eval gh a\nnode 2 0 0 -\n0 top data cat\nnode 3 1 0 @1\n1 eval opaque gh a'
rt 'ssh h gh a > f' $'node 1 0 0 >\n0 top opaque ssh h gh a\nnode 2 1 0 @1\n1 ssh opaque gh a'
rt 'su -c "gh a" root | cat' $'node 1 0 0 |2\n0 top opaque su -c gh a root\nnode 2 0 0 -\n0 top data cat\nnode 3 1 0 @1\n1 su opaque gh a'
rt 'watch gh a | cat' $'node 1 0 0 |2\nnode 2 0 0 -\n0 top data cat\nnode 3 1 0 @1\n1 watch opaque gh a'
rt 'find . -exec gh a \; > f' $'node 1 0 0 >\n0 top opaque find . -exec gh a ;\nnode 2 1 0 @1\n1 exec opaque gh a'
rt 'echo "gh a" | bash > f' $'node 1 0 0 |2\n0 top data echo gh a\nnode 2 0 0 >\n0 top opaque bash\nnode 3 2 0 @2\n1 pipe opaque gh a'
rt 'bash <<< "gh a"' $'node 1 0 0 -\n0 top opaque bash\nnode 2 1 0 @1\n1 herestring opaque gh a'
rt $'bash <<EOF > f\ngh a\nEOF' $'node 1 0 0 >\n0 top opaque bash\nnode 2 1 0 @1\n1 heredoc opaque gh a'
rt $'cat <<EOF | gh b\nx\nEOF' $'node 2 0 0 -\n0 top opaque gh b\nnode 1 0 0 |2\n0 top data cat'

# The list of data commands is needed: without it the parser fails (exit 2), and so the guard blocks
DATAFILE="$ROOT/does-not-exist" parse 'ls' >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] || { echo "FAIL: a missing list of data commands should make the parser exit 2, got $rc"; fail=1; }
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
printf '# only a comment\n' > "$T/empty.txt"
DATAFILE="$T/empty.txt" parse 'ls' >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] || { echo "FAIL: an empty list of data commands should make the parser exit 2, got $rc"; fail=1; }

[ "$fail" = 0 ] && echo "cmdparse: all tests passed" || { echo "cmdparse: tests FAILED"; exit 1; }
