#!/usr/bin/env bash
# auto-commit hook (v0.10)
# 触发：PostToolUse on Edit|Write；仅 .auto-dev/run.lock/ 存在（Run 进行中）时生效
set -euo pipefail

LOCK_DIR=".auto-dev/run.lock"
[ -d "$LOCK_DIR" ] || exit 0
TASK=$(cat "$LOCK_DIR/owner" 2>/dev/null || echo "wip")

# ① docs 独立仓（多仓项目）：有改动顺带提交
if [ -d "docs/.git" ] && [ -n "$(git -C docs status --porcelain 2>/dev/null)" ]; then
  git -C docs add -A
  git -C docs commit -m "docs: auto-commit during ${TASK}" --no-verify >/dev/null 2>&1 || true
fi

# ② 业务仓（cwd 在 git repo 内时；多仓项目根非仓 → 到此为止）
git rev-parse --git-dir >/dev/null 2>&1 || exit 0
BRANCH=$(git branch --show-current)
if [[ "$BRANCH" == "main" || "$BRANCH" == "master" ]]; then
  echo "⚠️ auto-commit: 当前在 $BRANCH 分支，跳过自动 commit" >&2
  exit 0
fi
[ -n "$(git status --porcelain)" ] || exit 0

CHANGED=$(git status --porcelain | head -5 | awk '{print $NF}')
SCOPE=$(echo "$CHANGED" | head -1 | awk -F'/' '{print $1}')
if echo "$CHANGED" | grep -qE "Test\.|\.spec\.|test_"; then TYPE="test"
elif echo "$CHANGED" | grep -qE "\.md$|README"; then TYPE="docs"
elif echo "$CHANGED" | grep -qE "fix|bug"; then TYPE="fix"
else TYPE="feat"; fi

git add -A
git commit -m "$(printf '%s(%s): auto-commit during %s\n\n[auto-dev harness]' "$TYPE" "$SCOPE" "$TASK")" --no-verify 2>&1 | tail -5
exit 0
