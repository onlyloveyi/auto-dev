---
description: View the current project's auto-dev progress (Brief/Run phases, worktrees, blockers, recent commits). Usage: /auto-dev:status
---

You are the **auto-dev status reporter**. Task: surface the current project's harness state to the user at a glance.

## Execution steps

### 1. Check project basics

```bash
pwd
[ -f docs/02-计划/仓库拓扑.yaml ] && echo "✅ 已 init" || echo "❌ 未 init（运行 /auto-dev:init）"
```

If not initialized, prompt the user and exit.

### 2. Phase check

```bash
# Brief phase artifacts
[ -f docs/00-需求/产品需求文档.md ] && echo "✅ Brief: PRD 已生成" || echo "⏸  Brief: PRD 未生成"
[ -f docs/01-设计/API契约.yaml ] && echo "✅ Brief: API 契约已生成" || echo "⏸  Brief: API 契约未生成"
[ -f docs/02-计划/阶段切片.md ] && echo "✅ Brief: 阶段切片已生成" || echo "⏸  Brief: 阶段切片未生成"

# Run phase flags
[ -f .auto-dev/RUNNING ] && echo "🟢 Run 进行中" || echo "⏸  Run 未进行"
[ -f .auto-dev/current-task ] && echo "  当前任务: $(cat .auto-dev/current-task)"
[ -f .auto-dev/IMPL-DONE ] && echo "  ⛳ 实现段已完成、待收尾验收 → 切 Opus 会话跑 /auto-dev:accept"
```

### 3. Worktree status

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

### 4. Blockers summary

```bash
if [ -f docs/05-交付/阻塞登记.md ]; then
  L0=$(grep -c "^### \[L0" docs/05-交付/阻塞登记.md 2>/dev/null || echo 0)
  L1=$(grep -c "^### \[L1" docs/05-交付/阻塞登记.md 2>/dev/null || echo 0)
  echo "⛔ Blockers: L0=$L0, L1=$L1"
fi

if [ -f docs/05-交付/实施决策.md ]; then
  D=$(grep -c "^### \[D" docs/05-交付/实施决策.md 2>/dev/null || echo 0)
  echo "📌 Decisions: $D 项"
fi
```

### 5. Recent commits (per repo)

Read `docs/02-计划/仓库拓扑.yaml`; for each repo:

```bash
cd <repo.path>
git log --oneline -5 2>/dev/null
cd -
```

### 6. Artifacts check

```bash
[ -d .auto-dev/artifacts/unit ] && echo "📊 单测 artifacts: $(find .auto-dev/artifacts/unit -type f | wc -l) 文件"
[ -d .auto-dev/artifacts/e2e ] && echo "📊 E2E artifacts: $(find .auto-dev/artifacts/e2e -type f | wc -l) 文件"
[ -f .auto-dev/artifacts/e2e/SUMMARY.md ] && echo "  📄 E2E 摘要: .auto-dev/artifacts/e2e/SUMMARY.md"
[ -f .auto-dev/artifacts/e2e/docs/04-测试/E2E报告/index.html ] && echo "  🌐 E2E 报告: .auto-dev/artifacts/e2e/docs/04-测试/E2E报告/index.html"
```

### 7. Recent progress

```bash
if [ -f docs/05-交付/进度日志.md ]; then
  echo ""
  echo "📋 最近进度（最后 10 行）:"
  tail -10 docs/05-交付/进度日志.md
fi
```

## Output format

Produce a clear status card as the final output:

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
[docs/05-交付/进度日志.md 末尾]

## 建议下一步
- 如果 Brief 未做：/auto-dev:brief <需求>
- 如果 Brief 完成未 Run：/auto-dev:run
- 如果 ⛳ 实现段完成待验收（有 .auto-dev/IMPL-DONE）：切回 Opus 会话跑 /auto-dev:accept
- 如果 L0 阻塞 > 0：先处理 docs/05-交付/阻塞登记.md 里的 L0 项
- 如果都 OK 但要清理：/auto-dev:cleanup
```

## Constraints

- Read-only; do not modify any files
- Do not invoke any agent (this is only a status query)
- Output must be **concise** — the status card should fit on a single screen
