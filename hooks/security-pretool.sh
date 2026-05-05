#!/usr/bin/env bash
# security-pretool hook
# 触发：PreToolUse on Bash|Write|Edit
# 作用：拦截危险操作和明显的硬编码 secret
#
# 启用方式：在 settings.json hooks 里添加：
#   {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/hooks/security-pretool.sh"}]}]}
#
# 退出码：0 = 允许；非 0 = 阻止

set -euo pipefail

# stdin 是 hook event JSON
INPUT=$(cat)

TOOL_NAME=$(echo "$INPUT" | python3 -c "import sys, json; print(json.load(sys.stdin).get('tool_name', ''))" 2>/dev/null || echo "")

case "$TOOL_NAME" in
  Bash)
    COMMAND=$(echo "$INPUT" | python3 -c "import sys, json; print(json.load(sys.stdin).get('tool_input', {}).get('command', ''))" 2>/dev/null || echo "")

    # 拦截危险命令
    if echo "$COMMAND" | grep -qE 'rm[[:space:]]+-rf?[[:space:]]+(/|~|\$HOME)'; then
      echo "⛔ 阻止：rm -rf 根目录/家目录" >&2
      exit 1
    fi
    if echo "$COMMAND" | grep -qE 'git[[:space:]]+(push.*--force|reset[[:space:]]+--hard|checkout[[:space:]]+\.|clean[[:space:]]+-fd?)'; then
      echo "⛔ 阻止：git 破坏性命令（push --force / reset --hard / checkout . / clean -fd）" >&2
      echo "如确需执行，请手动操作。" >&2
      exit 1
    fi
    if echo "$COMMAND" | grep -qE 'curl.*\|.*sh|wget.*\|.*sh'; then
      echo "⛔ 阻止：curl|sh 模式（远程脚本直接执行）" >&2
      exit 1
    fi
    if echo "$COMMAND" | grep -qE '(sudo[[:space:]])(rm|dd|mkfs)'; then
      echo "⛔ 阻止：sudo 危险操作" >&2
      exit 1
    fi
    ;;

  Write|Edit)
    CONTENT=$(echo "$INPUT" | python3 -c "
import sys, json
data = json.load(sys.stdin)
i = data.get('tool_input', {})
print(i.get('content', '') or i.get('new_string', ''))
" 2>/dev/null || echo "")

    # 拦截硬编码 secret 模式
    if echo "$CONTENT" | grep -qE '(password|api_?key|secret|token)["'"'"'`[:space:]]*[:=][:space:]*["'"'"'`][A-Za-z0-9_\-]{16,}'; then
      echo "⚠️ 检测到疑似硬编码 secret，请使用环境变量。如确认是 mock/示例，加注释 // mock 后重试。" >&2
      exit 1
    fi
    if echo "$CONTENT" | grep -qE 'sk-[A-Za-z0-9]{20,}|ghp_[A-Za-z0-9]{20,}|AKIA[A-Z0-9]{16}'; then
      echo "⛔ 阻止：写入疑似 OpenAI/GitHub/AWS 凭据" >&2
      exit 1
    fi
    ;;
esac

exit 0
