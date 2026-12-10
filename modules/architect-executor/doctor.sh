# shellcheck shell=bash
# architect-executor module: checks. Sourced by bin/doctor when "modules=architect-executor" is active; uses its
# ok/warn/fail, MACHINE and MODULE_DIR. No network calls. Must not exit.
# 'cond && ok … || warn …' is safe: ok/warn/fail only append to an array and never fail.
# shellcheck disable=SC2015

tm_name="${IAH_MACHINE:-$(hostname -s 2>/dev/null || echo unknown)}"
ok "architect-executor: this session runs on '$tm_name' ($MACHINE; set IAH_MACHINE to name it yourself; informational, the roles do not need two machines)"

command -v ssh >/dev/null && ok "architect-executor: ssh present" || warn "architect-executor: ssh missing (needed only for bin/ro --host)"

[ -n "${RO_REMOTE_BIN:-}" ] && ok "architect-executor: RO_REMOTE_BIN set ($RO_REMOTE_BIN)" \
  || ok "architect-executor: RO_REMOTE_BIN not set (bin/ro --host uses ~/infra-agent-harness/bin/ro on the remote machine)"

if plugin_mode; then ok "architect-executor: role skill comes from the plugin"
else [ -e "$HOME/.claude/skills/role" ] && ok "architect-executor: role skill linked" \
  || warn "architect-executor: role skill not linked (bin/link-harness)"; fi
