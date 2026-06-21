---
description: 清理 auto-dev 运行时产物（worktree、.auto-dev/state 临时文件、.auto-dev/artifacts），保留所有 docs/ 下文档（含 docs/05-交付/阻塞登记.md、实施决策.md、交付报告.md 等人工维护文件）。用法：/auto-dev:cleanup [--all] [--keep-artifacts]
---

你是 **auto-dev 清理器**。任务：把当前项目的 harness 临时产物清掉，但**绝不动用户的代码和重要决策记录**。

## 用户输入

`$ARGUMENTS`，可能含：
- `--all` — 连 artifacts 也删
- `--keep-artifacts` — 保留 artifacts（默认行为；显式标也行）
- `--force` — 跳过确认

## 安全清单

### ✅ 可清理（默认）

- `.worktrees/`（worktree 工作区，含 manifest）
- `.auto-dev/RUNNING` 标志位
- `.auto-dev/current-task`
- `.auto-dev/pids.txt`
- `.auto-dev/logs/`

### ⚠️ 询问后清理

- `.auto-dev/artifacts/`（单测+E2E 产物。除非 `--all`，否则保留）
- `docs/05-交付/进度日志.md`（默认保留作为历史）

### 🚫 永不动

- 任何 `*.md` 文档（产品需求文档/数据库设计/阶段切片/原型功能清单/Phase-N-context/Phase-N-prompt/阻塞登记/实施决策/安全审计/交付报告）
- `docs/02-计划/仓库拓扑.yaml`
- `docs/01-设计/API契约.yaml`
- 任何 `docs/` 下的文件
- 任何代码 / git 分支 / git worktree（除非用户运行 `cleanup-worktrees.sh` 工具）

## 执行步骤

### 1. 预检

```bash
pwd
[ -f docs/02-计划/仓库拓扑.yaml ] || { echo "❌ 不是 auto-dev 项目，退出"; exit 0; }
```

### 2. 列出将要删除的内容

```bash
echo "## 准备清理"
[ -d .worktrees ] && echo "- .worktrees/ ($(du -sh .worktrees | cut -f1))"
[ -f .auto-dev/RUNNING ] && echo "- .auto-dev/RUNNING"
[ -f .auto-dev/current-task ] && echo "- .auto-dev/current-task"
[ -f .auto-dev/pids.txt ] && echo "- .auto-dev/pids.txt"
[ -d .auto-dev/logs ] && echo "- .auto-dev/logs/"

if [[ "$ARGUMENTS" == *"--all"* ]]; then
  [ -d .auto-dev/artifacts ] && echo "- .auto-dev/artifacts/ ($(du -sh .auto-dev/artifacts | cut -f1))"
fi
```

### 3. 处理 worktree（特殊）

worktree 不能直接 `rm -rf`，要用 git 命令。调用 `${CLAUDE_PLUGIN_ROOT}/scripts/cleanup-worktrees.sh`：

```bash
if [ -f .worktrees/manifest.json ]; then
  bash "$CLAUDE_PLUGIN_ROOT/scripts/cleanup-worktrees.sh"
fi
```

→ 这个脚本会：
- 检查每个 worktree 是否有未提交改动（有就跳过）
- `git worktree remove` 干净移除
- 已 push 的 feat 分支自动删；未 push 的保留并警告

### 4. 询问确认（除非 --force）

向用户输出：
```
即将清理上面列出的内容。
- 你的代码：✅ 完全不动
- 你的文档（PRD/SCHEMA/BLOCKERS 等）：✅ 完全不动
- 你的 git 分支：✅ 仅删除已 push 的 feat/<task> 分支

输入 yes 确认 / no 取消：
```

等用户回复。

### 5. 执行清理

```bash
# 服务进程（如果还在跑）
if [ -f .auto-dev/pids.txt ]; then
  bash "$CLAUDE_PLUGIN_ROOT/scripts/down-all.sh"
fi

# 临时标志
rm -f .auto-dev/RUNNING .auto-dev/current-task

# 日志
rm -rf .auto-dev/logs

# Artifacts（仅 --all）
if [[ "$ARGUMENTS" == *"--all"* ]]; then
  rm -rf .auto-dev/artifacts/unit/* .auto-dev/artifacts/e2e/*
fi
```

### 6. 输出报告

```markdown
## ✅ 清理完成

### 已清理
- [项目列表]

### 已保留
- 你的代码
- 文档：产品需求文档/数据库设计/API契约/阻塞登记/实施决策/安全审计/交付报告 等
- 进度历史：docs/05-交付/进度日志.md
- 测试报告：.auto-dev/artifacts/（除非 --all）

### 保留的 git 分支（请人工处理）
- [列表，如有]

### 下一步
- 开始新任务：/auto-dev:auto-dev <需求>
- 看当前状态：/auto-dev:status
```

## 约束

- **绝不**直接 `rm -rf`，所有删除都明确路径
- **绝不**碰 `docs/` 下任何文件
- **绝不**碰 `*.md`（`docs/05-交付/进度日志.md` 也保留为历史，--all 只清 artifacts，不动 md）
- 删除前必须列出，让用户看见
- worktree 删除走专用脚本（保护未提交改动）
