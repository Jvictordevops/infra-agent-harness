# Normalizer of a machine posture summary (schema 1): keeps only the known fields, with their types and sizes,
# and gives `empty` for anything that is not a summary. Used by bin/posture (own file, files that come from other
# machines) and by bin/board (what it reads). The result holds no commands and no secrets: names and counts.
def clean($n): if type == "string" then explode | map(if . < 32 or . == 127 then 32 else . end) | implode | .[0:$n] else null end;
def cnt: if type == "number" and . >= 0 and . < 1000000000 then floor else 0 end;
def iso: if type == "string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}") then .[0:25] else null end;
def day: if type == "string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}$") then . else null end;
def lvl: if . == "warn" or . == "fail" then . else empty end;
if type == "object" and .schema == 1 and (.machine | type) == "string" and (.generated_at | iso) != null then
  { schema: 1,
    machine: (.machine | clean(64)),
    platform: (.platform | clean(16)),
    generated_at: (.generated_at | iso),
    harness: { version: (.harness.version | clean(24)), commit: (.harness.commit | clean(16)) },
    ro_mode: (.ro_mode == true),
    doctor: { ok: (.doctor.ok | cnt), warn: (.doctor.warn | cnt), fail: (.doctor.fail | cnt),
              issues: [ (.doctor.issues // []) | if type == "array" then .[0:30][] else empty end
                        | select(type == "object" and (.level | lvl) != null)
                        | { id: (.id | clean(80)), level: .level, message: (.message | clean(300)) } ] },
    blocks: (if (.blocks | type) == "object" then
      { window_days: (.blocks.window_days | cnt), from: (.blocks.from | day), to: (.blocks.to | day),
        total: (.blocks.total | cnt), real: (.blocks.real | cnt), dev: (.blocks.dev | cnt),
        friction: (.blocks.friction | cnt), false_positive: (.blocks.false_positive | cnt),
        by_guard: [ (.blocks.by_guard // []) | if type == "array" then .[0:20][] else empty end
                    | select(type == "object") | { guard: (.guard | clean(60)), real: (.real | cnt), dev: (.dev | cnt) } ] }
      else null end) }
else empty end
