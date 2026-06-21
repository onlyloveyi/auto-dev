#!/usr/bin/env bash
# down-all.sh
# 停止 up-all.sh 启动的所有服务

set -euo pipefail

PIDS=".auto-dev/pids.txt"
if [ ! -f "$PIDS" ]; then
  echo "⚠️ 没有 $PIDS，无可停止"
  exit 0
fi

# 递归杀整个进程树：launcher（npm/mvn/uvicorn）会 fork 真正的服务子进程，
# 只 kill 父 PID 会留孤儿（服务继续占端口，下次 up-all 启动失败）。pgrep -P 逐层向下递归。
kill_tree() {
  local pid=$1 sig=${2:-TERM}
  local child
  for child in $(pgrep -P "$pid" 2>/dev/null); do
    kill_tree "$child" "$sig"
  done
  kill "-$sig" "$pid" 2>/dev/null || true
}

while IFS=$' \t' read -r name pid; do
  if kill -0 "$pid" 2>/dev/null; then
    echo "🛑 停止 $name (pid=$pid) 及其子进程"
    kill_tree "$pid" TERM
    sleep 1
    if kill -0 "$pid" 2>/dev/null; then
      kill_tree "$pid" KILL
    fi
  else
    echo "⏭  $name (pid=$pid) 已不在"
  fi
done < "$PIDS"

rm -f "$PIDS"
echo "✅ 全部停止"
