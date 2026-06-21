#!/usr/bin/env bash
# progress-tracker hook
# 触发：SessionStart（→ start）, Stop（→ stop）（settings.json 只注册这两个事件；脚本里的 phase-start/end/blocker 分支是预留扩展，当前无调用方）
# 作用：维护 docs/05-交付/进度日志.md 让用户和 AI 都能看到当前进度

set -euo pipefail

PROGRESS_FILE="docs/05-交付/进度日志.md"
EVENT="${1:-unknown}"
TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

# 不在 git repo 也能用，但要在项目根
if [ ! -f "docs/02-计划/仓库拓扑.yaml" ] && [ ! -f "package.json" ] && [ ! -f "pom.xml" ]; then
  exit 0
fi

# 确保父目录存在
mkdir -p "$(dirname "$PROGRESS_FILE")"

# 创建文件（如果没有）
if [ ! -f "$PROGRESS_FILE" ]; then
  cat > "$PROGRESS_FILE" <<EOF
# 进度追踪

> 由 auto-dev harness 自动维护

EOF
fi

# 追加事件
case "$EVENT" in
  start)
    echo "" >> "$PROGRESS_FILE"
    echo "## $(date +%Y-%m-%d) Session" >> "$PROGRESS_FILE"
    echo "- ${TIMESTAMP} 🟢 Session 开始" >> "$PROGRESS_FILE"
    ;;
  end|stop)
    echo "- ${TIMESTAMP} 🔴 Session 结束" >> "$PROGRESS_FILE"
    ;;
  phase-start)
    PHASE="${2:-?}"
    echo "- ${TIMESTAMP} ▶️  Phase ${PHASE} 开始" >> "$PROGRESS_FILE"
    ;;
  phase-end)
    PHASE="${2:-?}"
    echo "- ${TIMESTAMP} ✅ Phase ${PHASE} 完成" >> "$PROGRESS_FILE"
    ;;
  blocker)
    LEVEL="${2:-?}"
    DESC="${3:-?}"
    echo "- ${TIMESTAMP} ⛔ ${LEVEL}: ${DESC}" >> "$PROGRESS_FILE"
    ;;
  *)
    echo "- ${TIMESTAMP} ℹ️  ${EVENT}" >> "$PROGRESS_FILE"
    ;;
esac

exit 0
