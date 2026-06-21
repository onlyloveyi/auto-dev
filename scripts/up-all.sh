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
# topology-probe agent 输出 repositories:（run 是 {command,port,...} map）；旧式示例用 repos:（run 是字符串）——两种都兼容
repos = cfg.get('repositories') or cfg.get('repos') or []
for r in repos:
    run_field = r.get('run', '')
    if isinstance(run_field, dict):
        run_cmd = run_field.get('command', '')
        health = run_field.get('health', '') or r.get('health', '')
    else:
        run_cmd = run_field if isinstance(run_field, str) else ''
        health = r.get('health', '')
    # tab 分隔：run 命令里有空格（如 'mvn spring-boot:run'），用空格分隔会被 read 拆成多列
    print('\t'.join([str(r.get('name', '')), str(r.get('path', '')), run_cmd, health]))
")

while IFS=$'\t' read -r name path run health; do
  if [ -z "$run" ]; then
    echo "⏭  $name 没配置 run 命令，跳过"
    continue
  fi

  LOG="$LOGS/${name}.log"
  echo "🚀 启动 $name → $LOG"

  # 注意：& 必须在子括号「外」。写成 ( ... & ) 会让后台 job 留在子 shell，
  # 外层 $! 未设置，配合 set -u 会 unbound variable 直接退出 → pids.txt 永远空。
  (cd "$path" && eval "$run") > "$LOG" 2>&1 &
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
