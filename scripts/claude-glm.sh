#!/usr/bin/env zsh
# claude-glm — launch Claude Code against Zhipu GLM (1M context) in an ISOLATED session.
# Config per official BigModel doc: https://docs.bigmodel.cn/cn/coding-plan/tool/claude
# Does NOT affect your desktop/CLI default Max-Opus session (env scoped to this process).
# Your API key is NEVER stored here: export ZHIPU_API_KEY in your own shell/profile first.
set -e
: "${ZHIPU_API_KEY:?Set ZHIPU_API_KEY first (your BigModel / GLM coding-plan key). This launcher never stores it.}"
export ANTHROPIC_BASE_URL="https://open.bigmodel.cn/api/anthropic"
export ANTHROPIC_AUTH_TOKEN="$ZHIPU_API_KEY"
# 1M-context config (official): [1m] suffix REQUIRES the auto-compact window below.
# opus/sonnet → glm-5.2[1m]; haiku tier → glm-4.7 (per doc's recommended mapping).
export ANTHROPIC_DEFAULT_OPUS_MODEL="glm-5.2[1m]"
export ANTHROPIC_DEFAULT_SONNET_MODEL="glm-5.2[1m]"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="glm-4.7"
export CLAUDE_CODE_AUTO_COMPACT_WINDOW="1000000"
export API_TIMEOUT_MS="3000000"
export CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC="1"
# Optional 1st arg = project directory to drop into (so handoff via docs/ + git "just works").
if [ -n "$1" ] && [ -d "$1" ]; then
  cd "$1"
  shift
fi
# Next-step banner (printed before exec; you can't echo after exec).
print -P "%F{cyan}━━ claude-glm (Pattern A) ━━%f"
print -P "  endpoint : $ANTHROPIC_BASE_URL  (model → glm-5.2[1m], counts against your GLM coding-plan quota)"
print -P "  cwd      : $(pwd)"
print -P "  next     : 1) %F{yellow}/effort max%f   2) %F{yellow}/auto-dev:run%f   (Brief was already done in your Opus session)"
print -P "%F{cyan}━━━━━━━━━━━━━━━━━━━━━━━━━━━%f"
# Max thinking: run "/effort max" in-session (maps to GLM reasoning_effort).
exec claude "$@"
