#!/usr/bin/env bash
# up-all.sh
# 启动 docs/02-计划/仓库拓扑.yaml 里所有 repo 的服务（用于 E2E 测试）
# 后台运行，PID 写到 .auto-dev/pids.txt

set -euo pipefail

if [ ! -f docs/02-计划/仓库拓扑.yaml ]; then
  echo "❌ 没有 docs/02-计划/仓库拓扑.yaml" >&2
  exit 1
fi

mkdir -p .auto-dev
PIDS=".auto-dev/pids.txt"
LOGS=".auto-dev/logs"
mkdir -p "$LOGS"
> "$PIDS"

REPOS=$(python3 -c "
import yaml
with open('docs/02-计划/仓库拓扑.yaml') as f:
    cfg = yaml.safe_load(f)
for r in cfg.get('repos', []):
    health = r.get('health', '')
    print(r['name'], r['path'], r.get('run', ''), health)
")

while IFS=$' \t' read -r name path run health; do
  if [ -z "$run" ]; then
    echo "⏭  $name 没配置 run 命令，跳过"
    continue
  fi

  LOG="$LOGS/${name}.log"
  echo "🚀 启动 $name → $LOG"

  (cd "$path" && eval "$run" > "$LOG" 2>&1 &)
  PID=$!
  echo "$name $PID" >> "$PIDS"
  echo "  pid=$PID"

  # 等 health（最多 60s）
  if [ -n "$health" ]; then
    echo "  ⏳ 等待 health: $health"
    for i in {1..30}; do
      if curl -fsS "$health" > /dev/null 2>&1; then
        echo "  ✅ ready (${i}*2s)"
        break
      fi
      sleep 2
      if [ $i -eq 30 ]; then
        echo "  ⚠️ health 检查超时（60s）"
      fi
    done
  fi
done <<< "$REPOS"

echo ""
echo "✅ 全部启动完成。日志: $LOGS"
echo "   停止：scripts/down-all.sh"
