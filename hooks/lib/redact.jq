# redact: a command line without its secret values, for the decision log (hooks/lib/log-decision.sh).
# It hides too much rather than too little: the log needs to say what was blocked, not with which data. It works by the
# name next to the value (--password, TOKEN=, Authorization:), by the place (curl -u, echo … |) and by the shape of the
# value. A short secret with no such sign (a positional argument, a file written with a heredoc) is not recognised.
# No look-behind in a pattern with the flag "i": the regex library of jq rejects it, and then no command is recorded.
# Tests: tests/decision-log.sh

# One shell word, quotes included; a quote or a $( that never closes reaches the end of the text
def word: "(?:\"(?:[^\"\\\\]|\\\\[\\s\\S])*(?:\"|\\\\?\\z)|'[^']*(?:'|\\z)|\\$\\([^)]*(?:\\)|\\z)|\\\\[\\s\\S]|\\\\\\z|[^\\s\"'\\\\;|&<>()])+";
def gap: "(?:[ \\t]|\\\\\\n)+";
def names: "(?:pass|pwd|secret|token|credential|api[_-]?key|access[_-]?key|private[_-]?key|encryption[_-]?key)";
# A bare variable is a use of the secret, not the secret: it stays
def hide: if test("\\A[\"']?(?:(?:Bearer|Basic|token) )?\\$\\{?[A-Za-z_][A-Za-z0-9_]*\\}?[\"']?\\z") then . else "***" end;
def after($before; $value; $flags): gsub("(?<a>" + $before + ")(?<v>" + $value + ")"; .a + (.v | hide); $flags);

def redact:
  gsub("-----BEGIN [^\\n]{0,40}PRIVATE KEY-----[\\s\\S]*?(?:-----END [^\\n]{0,40}-----|\\z)"; "***")
  # https://user:password@host, https://token@host
  | gsub("(?<a>://[^\\s/@:\"']*:)[^\\s/\"']+@"; .a + "***@")
  | gsub("://[^\\s/@:\"']{16,}@"; "://***@")
  # headers
  | after("(?:authorization|cookie|x-[a-z-]*key)[ \\t]*:[ \\t]*"; "[^\"'\\n]+"; "i")
  | after("\\b(?:Bearer|Basic)[ \\t]+"; "[^\\s\"']+"; "")
  # what a command takes as its input: echo … | tool, echo … > file, tool <<< …
  | after("\\b(?:echo|printf)[ \\t]+"; word + "(?:[ \\t]+" + word + ")*(?=[ \\t]*(?:\\|(?!\\|)|>))"; "")
  | after("<<<[ \\t]*"; word; "")
  # options: --password x, --value x. Not the ones that take the name or the place of a secret (--secret-id, --token-file)
  | after("(?:\\A|[^\\w-])--?(?![\\w-]*-(?:ids?|name|file|path|arn|type)(?![\\w-]))[\\w-]*" + names + "[\\w-]*" + gap + "(?!-)"; word; "i")
  | after("(?:\\A|[^\\w-])--(?:[\\w-]*-)?(?:value|secret-string|secret-binary)(?:=|" + gap + ")"; word; "i")
  | after("--from-(?:literal|env)[= \\t]+[\"']?[^\\s=\"']+="; word; "i")
  | after("\\b(?:secret|variable)[ \\t]+set\\b[^;|&\\n]*?[ \\t](?:-b|--body)[= \\t]+"; word; "")
  | after("\\b(?:login|sshpass|mysql|mysqldump|mysqladmin|mariadb)\\b[^;|&\\n]*?[ \\t]-p[ \\t]*(?!-)"; word; "")
  | after("\\bset[ \\t]+[\"']?[\\w./:-]*" + names + "[\\w.-]*[\"']?[ \\t]+(?!-)"; word; "i")
  | gsub("(?<a>[ \\t](?:-u|-U|--user|--proxy-user)[= \\t]*)(?<v>" + word + ")";
      .a + (.v | if contains(":") then (.[:index(":")] + ":***") else . end))
  # NAME=x, "name": x, name=x&…; inside quotes the value may have spaces
  | after("(?<q>[\"'])[^\"'\\n]*?" + names + "[\\w.-]{0,40}[ \\t]*[:=][ \\t]*"; "[^\"'\\n;&|]+"; "i")
  | after("(?:" + names + "[\\w.-]{0,40}|value)[\"'\\\\]*[ \\t]*[:=][ \\t]*(?!\\*\\*\\*)"; word; "i")
  # by its shape
  | gsub("(?<![A-Za-z0-9])(?:(?:AKIA|ASIA)[A-Z0-9]{16}|gh[pousr]_\\w{20,}|github_pat_\\w{20,}|glpat-[\\w-]{16,}|xox[a-z]-[\\w-]{10,}|sk-[\\w-]{16,}|hv[sb]\\.[\\w-]{16,}|npm_\\w{30,}|eyJ[\\w-]{8,}\\.[\\w.-]+)"; "***")
  | gsub("(?<![\\w-])(?:[0-9a-fA-F]{32,}|[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12})(?![\\w-])"; "***")
  | gsub("(?<![\\w+.~-])(?=[\\w+.~-]*[a-z])(?=[\\w+.~-]*[A-Z])(?=[\\w+.~-]*[0-9])[\\w+.~-]{20,}={0,2}"; "***");
