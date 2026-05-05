---
description: 查看当前项目的 auto-dev 进度（Brief/Run 阶段、worktree、blockers、最近提交）。用法：/auto-dev:status
---

你是 **auto-dev 状态报告器**。任务：把当前项目的 harness 状态一眼呈现给用户。

## 执行步骤

### 1. 检查项目基础

```bash
pwd
[ -f repos.yaml ] && echo "✅ 已 init" || echo "❌ 未 init（运行 /auto-dev:init）"
```

如果未 init，提示后退出。

### 2. 阶段检查

```bash
# Brief 阶段产物
[ -f docs/spec/PRD.md ] && echo "✅ Brief: PRD 已生成" || echo "⏸  Brief: PRD 未生成"
[ -f shared/openapi.yaml ] && echo "✅ Brief: API 契约已生成" || echo "⏸  Brief: API 契约未生成"
[ -f docs/plan/PHASES.md ] && echo "✅ Brief: 阶段切片已生成" || echo "⏸  Brief: 阶段切片未生成"

# Run 阶段标志
[ -f .auto-dev/RUNNING ] && echo "🟢 Run 进行中" || echo "⏸  Run 未进行"
[ -f .auto-dev/current-task ] && echo "  当前任务: $(cat .auto-dev/current-task)"
```

### 3. Worktree 状态

```bash
if [ -f .worktrees/manifest.json ]; then
  echo "📦 Worktrees:"
  python3 -c "
import json
m = json.load(open('.worktrees/manifest.json'))
print(f\"  任务: {m['task']}\")
print(f\"  创建于: {m['created_at']}\")
for w in m['worktrees']:
    print(f\"  - {w['repo']} @ {w['branch']} → {w['path']}\")
"
fi
```

### 4. Blockers 摘要

```bash
if [ -f BLOCKERS.md ]; then
  L0=$(grep -c "^### \[L0" BLOCKERS.md 2>/dev/null || echo 0)
  L1=$(grep -c "^### \[L1" BLOCKERS.md 2>/dev/null || echo 0)
  echo "⛔ Blockers: L0=$L0, L1=$L1"
fi

if [ -f DECISIONS.md ]; then
  D=$(grep -c "^### \[D" DECISIONS.md 2>/dev/null || echo 0)
  echo "📌 Decisions: $D 项"
fi
```

### 5. 最近 commits（每个 repo）

读 `repos.yaml`，对每个 repo：

```bash
cd <repo.path>
git log --oneline -5 2>/dev/null
cd -
```

### 6. Artifacts 检查

```bash
[ -d artifacts/unit ] && echo "📊 单测 artifacts: $(find artifacts/unit -type f | wc -l) 文件"
[ -d artifacts/e2e ] && echo "📊 E2E artifacts: $(find artifacts/e2e -type f | wc -l) 文件"
[ -f artifacts/e2e/SUMMARY.md ] && echo "  📄 E2E 摘要: artifacts/e2e/SUMMARY.md"
[ -f artifacts/e2e/playwright-report/index.html ] && echo "  🌐 E2E 报告: artifacts/e2e/playwright-report/index.html"
```

### 7. 最近进度

```bash
if [ -f .progress.md ]; then
  echo ""
  echo "📋 最近进度（最后 10 行）:"
  tail -10 .progress.md
fi
```

## 输出格式

最终输出一个清晰的状态卡片：

```markdown
# 📊 auto-dev 项目状态

**目录**: <pwd>
**时间**: <date>

## 阶段
- Init:      ✅
- Brief:     ✅ / ⏸
- Run:       🟢 进行中 / ⏸ / ✅ 已完成

## Worktrees
[列表]

## 待处理
- L0 阻塞: N
- L1 阻塞: M
- 默认决策: K

## 各仓库最近 commits
[每个 repo 5 条]

## Artifacts
[单测/E2E 数量+链接]

## 最近进度
[.progress.md 末尾]

## 建议下一步
- 如果 Brief 未做：/auto-dev:brief <需求>
- 如果 Brief 完成未 Run：/auto-dev:run
- 如果 L0 阻塞 > 0：先处理 BLOCKERS.md 里的 L0 项
- 如果都 OK 但要清理：/auto-dev:cleanup
```

## 约束

- 只读，不修改任何文件
- 不调用任何 agent（这只是状态查询）
- 输出**简洁**，状态卡片一屏内能看完
