#!/usr/bin/env bash
# progress-tracker hook (v0.10)
# 触发：SessionStart（start）/ Stop（stop）；无活动 Run（无锁）则不动作
set -euo pipefail

EVENT="${1:-unknown}"
TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
LOCK_DIR=".auto-dev/run.lock"
[ -d "$LOCK_DIR" ] || exit 0
TASK_DIR=$(cat "$LOCK_DIR/taskdir" 2>/dev/null || true)
[ -n "$TASK_DIR" ] && [ -d "$TASK_DIR" ] || exit 0

PROGRESS_FILE="$TASK_DIR/交付/进度日志.md"
mkdir -p "$(dirname "$PROGRESS_FILE")"
[ -f "$PROGRESS_FILE" ] || printf '# 进度日志\n\n> 由 auto-dev harness 自动维护\n\n' > "$PROGRESS_FILE"

case "$EVENT" in
  start)       { echo ""; echo "## $(date +%Y-%m-%d) Session"; echo "- ${TIMESTAMP} 🟢 Session 开始"; } >> "$PROGRESS_FILE" ;;
  end|stop)    echo "- ${TIMESTAMP} 🔴 Session 结束" >> "$PROGRESS_FILE" ;;
  phase-start) echo "- ${TIMESTAMP} ▶️  Phase ${2:-?} 开始" >> "$PROGRESS_FILE" ;;
  phase-end)   echo "- ${TIMESTAMP} ✅ Phase ${2:-?} 完成" >> "$PROGRESS_FILE" ;;
  blocker)     echo "- ${TIMESTAMP} ⛔ ${2:-?}: ${3:-?}" >> "$PROGRESS_FILE" ;;
  *)           echo "- ${TIMESTAMP} ℹ️  ${EVENT}" >> "$PROGRESS_FILE" ;;
esac
exit 0
