#!/usr/bin/env bash
# down-all.sh
# 停止 up-all.sh 启动的所有服务

set -euo pipefail

PIDS=".auto-dev/pids.txt"
if [ ! -f "$PIDS" ]; then
  echo "⚠️ 没有 $PIDS，无可停止"
  exit 0
fi

while IFS=$' \t' read -r name pid; do
  if kill -0 "$pid" 2>/dev/null; then
    echo "🛑 停止 $name (pid=$pid)"
    kill "$pid" 2>/dev/null || true
    sleep 1
    if kill -0 "$pid" 2>/dev/null; then
      kill -9 "$pid" 2>/dev/null || true
    fi
  else
    echo "⏭  $name (pid=$pid) 已不在"
  fi
done < "$PIDS"

rm -f "$PIDS"
echo "✅ 全部停止"
