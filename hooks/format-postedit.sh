#!/usr/bin/env bash
# format-postedit hook
# 触发：PostToolUse on Edit|Write
# 作用：根据文件类型自动跑 formatter（不阻塞）

set -euo pipefail

INPUT=$(cat)

# 提取被改的文件路径
FILE=$(echo "$INPUT" | python3 -c "
import sys, json
d = json.load(sys.stdin)
i = d.get('tool_input', {})
print(i.get('file_path', ''))
" 2>/dev/null || echo "")

if [ -z "$FILE" ] || [ ! -f "$FILE" ]; then
  exit 0
fi

# 按扩展名选 formatter（静默失败，不阻塞流程）
case "$FILE" in
  *.ts|*.tsx|*.js|*.jsx|*.json|*.css|*.scss|*.html|*.vue|*.md)
    if command -v prettier &>/dev/null; then
      prettier --write "$FILE" --log-level silent 2>/dev/null || true
    fi
    ;;
  *.py)
    if command -v black &>/dev/null; then
      black "$FILE" --quiet 2>/dev/null || true
    fi
    ;;
  *.go)
    gofmt -w "$FILE" 2>/dev/null || true
    ;;
  *.rs)
    if command -v rustfmt &>/dev/null; then
      rustfmt "$FILE" 2>/dev/null || true
    fi
    ;;
  *.java)
    if command -v google-java-format &>/dev/null; then
      google-java-format -i "$FILE" 2>/dev/null || true
    fi
    ;;
esac

exit 0
