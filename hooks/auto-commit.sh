#!/usr/bin/env bash
# auto-commit hook
# 触发：PostToolUse on Edit|Write
# 作用：在 Run 阶段，每次代码改动后自动小步 commit
#
# 启用方式：在 settings.json 的 hooks 里添加：
#   {"PostToolUse": [{"matcher": "Edit|Write", "hooks": [{"type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/hooks/auto-commit.sh"}]}]}
#
# 仅在 .auto-dev/RUNNING 标志位存在时生效（避免污染日常工作）

set -euo pipefail

# 检查是否在 Run 阶段
if [ ! -f ".auto-dev/RUNNING" ]; then
  exit 0
fi

# 检查是否在 git repo
if ! git rev-parse --git-dir > /dev/null 2>&1; then
  exit 0
fi

# 不在 main/master 上才允许自动 commit
BRANCH=$(git branch --show-current)
if [[ "$BRANCH" == "main" || "$BRANCH" == "master" ]]; then
  echo "⚠️ auto-commit: 当前在 $BRANCH 分支，跳过自动 commit" >&2
  exit 0
fi

# 检查是否真的有改动
if [ -z "$(git status --porcelain)" ]; then
  exit 0
fi

# 读取最近改动的文件类型，推断 commit 类型
CHANGED=$(git status --porcelain | head -5 | awk '{print $NF}')
SCOPE=$(echo "$CHANGED" | head -1 | awk -F'/' '{print $1}')
TASK=$(cat .auto-dev/current-task 2>/dev/null || echo "wip")

# 简单分类
if echo "$CHANGED" | grep -qE "Test\.|\.spec\.|test_"; then
  TYPE="test"
elif echo "$CHANGED" | grep -qE "\.md$|README"; then
  TYPE="docs"
elif echo "$CHANGED" | grep -qE "fix|bug"; then
  TYPE="fix"
else
  TYPE="feat"
fi

git add -A
git commit -m "$(cat <<EOF
${TYPE}(${SCOPE}): auto-commit during ${TASK}

[auto-dev harness]
EOF
)" --no-verify 2>&1 | tail -5

exit 0
