#!/usr/bin/env bash
# cleanup-worktrees.sh
# 清理 setup-worktrees.sh 建的 worktree
# 注意：未合并未 push 的分支不会被删，会警告

set -euo pipefail

MANIFEST=".worktrees/manifest.json"
if [ ! -f "$MANIFEST" ]; then
  echo "⚠️ 没有 $MANIFEST，无可清理" >&2
  exit 0
fi

TASK=$(python3 -c "import json; print(json.load(open('$MANIFEST'))['task'])")

# 解析所有 worktree
WTS=$(python3 -c "
import json
m = json.load(open('$MANIFEST'))
for w in m['worktrees']:
    print(w['repo'], w['path'], w['branch'])
")

KEPT_BRANCHES=()

while IFS=$' \t' read -r repo path branch; do
  REPO_DIR=$(dirname "$(dirname "$path")")
  echo "🧹 清理 $repo"

  cd "$REPO_DIR"

  # 检查 worktree 是否有未提交改动
  if [ -d "$path" ]; then
    DIRTY=$(cd "$path" && git status --porcelain 2>/dev/null || echo "")
    if [ -n "$DIRTY" ]; then
      echo "  ⚠️ 有未提交改动，保留 worktree 不删"
      KEPT_BRANCHES+=("$branch (有未提交)")
      cd - > /dev/null
      continue
    fi
  fi

  # 移除 worktree
  git worktree remove "$path" --force 2>/dev/null || true

  # 检查分支是否已合并/已 push
  if git branch -r | grep -q "origin/$branch"; then
    PUSHED=true
  else
    PUSHED=false
  fi

  if $PUSHED; then
    git branch -D "$branch" 2>/dev/null || true
    echo "  ✅ 已删本地分支（已 push 到 origin）"
  else
    echo "  ⚠️ 分支 $branch 未 push，保留本地分支"
    KEPT_BRANCHES+=("$repo:$branch")
  fi

  cd - > /dev/null
done <<< "$WTS"

rm -f .auto-dev/RUNNING .auto-dev/current-task
mv "$MANIFEST" "${MANIFEST}.archived-$(date +%s)" 2>/dev/null || true

echo ""
echo "✅ 清理完成"
if [ ${#KEPT_BRANCHES[@]} -gt 0 ]; then
  echo ""
  echo "保留的分支（请人工处理）："
  for b in "${KEPT_BRANCHES[@]}"; do
    echo "  - $b"
  done
fi
