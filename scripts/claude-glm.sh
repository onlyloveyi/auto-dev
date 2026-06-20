#!/usr/bin/env zsh
# claude-glm — launch Claude Code against Zhipu GLM-5.2 (1M context) in an ISOLATED session.
# Does NOT affect your desktop/CLI default Max-Opus session (env is scoped to this process).
# Your API key is NEVER stored here: export ZHIPU_API_KEY in your own shell/profile first.
set -e
: "${ZHIPU_API_KEY:?Set ZHIPU_API_KEY first (your BigModel / GLM coding-plan key). This launcher never stores it.}"
export ANTHROPIC_BASE_URL="https://open.bigmodel.cn/api/anthropic"
export ANTHROPIC_AUTH_TOKEN="$ZHIPU_API_KEY"
# auto-dev dispatches opus- and sonnet-tier sub-agents; map every tier to GLM (1M context) so they all resolve here.
export ANTHROPIC_DEFAULT_OPUS_MODEL="glm-5.2[1m]"
export ANTHROPIC_DEFAULT_SONNET_MODEL="glm-5.2[1m]"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="glm-5.2[1m]"
# Max thinking: Claude Code effort maps to GLM reasoning_effort. Run "/effort max" in-session,
# or rely on auto-dev agent-frontmatter effort.
exec claude "$@"
