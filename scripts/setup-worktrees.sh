#!/usr/bin/env bash
# setup-worktrees.sh
# 用法：./setup-worktrees.sh <task-name>
# 为 docs/02-计划/仓库拓扑.yaml 里每个 independent repo 建一个 worktree

set -euo pipefail

if [ -z "${1:-}" ]; then
  echo "用法：$0 <task-name>" >&2
  exit 1
fi

TASK="$1"

if [ ! -f docs/02-计划/仓库拓扑.yaml ]; then
  echo "❌ 当前目录没有 docs/02-计划/仓库拓扑.yaml" >&2
  exit 1
fi

# 用 python 解析 yaml（系统自带）
REPOS=$(python3 -c "
import yaml
with open('docs/02-计划/仓库拓扑.yaml') as f:
    cfg = yaml.safe_load(f)
for r in cfg.get('repos', []):
    if r.get('git') == 'independent':
        print(r['name'], r['path'])
")

mkdir -p .worktrees

MANIFEST=".worktrees/manifest.json"
echo "{" > "$MANIFEST"
echo "  \"task\": \"$TASK\"," >> "$MANIFEST"
echo "  \"created_at\": \"$(date -u +%Y-%m-%dT%H:%M:%SZ)\"," >> "$MANIFEST"
echo "  \"worktrees\": [" >> "$MANIFEST"

FIRST=1
while IFS=$' \t' read -r name path; do
  WT_PATH="${path}/.worktrees/${TASK}"
  BRANCH="feat/${TASK}"

  echo "📦 处理 $name ($path)"
  cd "$path"

  if git worktree list | grep -q "$(pwd)/.worktrees/${TASK}"; then
    echo "  ⏭  已存在，跳过"
  else
    git worktree add ".worktrees/${TASK}" -b "${BRANCH}" 2>&1 | tail -2
    echo "  ✅ 已创建分支 ${BRANCH}"
  fi

  cd - > /dev/null

  if [ $FIRST -eq 0 ]; then
    echo "    ," >> "$MANIFEST"
  fi
  FIRST=0
  cat >> "$MANIFEST" <<EOF
    {"repo": "${name}", "path": "${WT_PATH}", "branch": "${BRANCH}"}
EOF
done <<< "$REPOS"

echo "  ]" >> "$MANIFEST"
echo "}" >> "$MANIFEST"

mkdir -p .auto-dev
echo "$TASK" > .auto-dev/current-task
touch .auto-dev/RUNNING

echo ""
echo "✅ 工作树就绪。manifest: $MANIFEST"
