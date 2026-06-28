---
description: Clean up auto-dev runtime artifacts (worktrees, .auto-dev/state temp files, .auto-dev/artifacts), preserving all documents under docs/ (including human-maintained files like docs/05-交付/阻塞登记.md, 实施决策.md, 交付报告.md, etc.). Usage: /auto-dev:cleanup [--all] [--keep-artifacts]
---

You are the **auto-dev cleaner**. Task: remove the harness's temporary artifacts for the current project, but **never touch the user's code or important decision records**.

## User Input

`$ARGUMENTS`, which may contain:
- `--all` — also delete artifacts
- `--keep-artifacts` — keep artifacts (default behavior; explicit flag is fine too)
- `--force` — skip confirmation

## Safety checklist

### ✅ Can be cleaned (default)

- `.worktrees/` (worktree workspace, including the manifest)
- `.auto-dev/RUNNING` flag
- `.auto-dev/current-task`
- `.auto-dev/IMPL-DONE` flag (Pattern A `--until impl` 切点标志)
- `.auto-dev/pids.txt`
- `.auto-dev/logs/`

### ⚠️ Clean after asking

- `.auto-dev/artifacts/` (unit + E2E artifacts. Unless `--all`, keep them)
- `docs/05-交付/进度日志.md` (kept by default as history)

### 🚫 Never touch

- Any `*.md` document (PRD/database design/phase slicing/prototype feature list/Phase-N-context/Phase-N-prompt/blocker log/implementation decisions/security audit/delivery report)
- `docs/02-计划/仓库拓扑.yaml`
- `docs/01-设计/API契约.yaml`
- Any file under `docs/`
- Any code / git branch / git worktree (unless the user runs the `cleanup-worktrees.sh` tool)

## Execution steps

### 1. Pre-check

```bash
pwd
[ -f docs/02-计划/仓库拓扑.yaml ] || { echo "❌ 不是 auto-dev 项目，退出"; exit 0; }
```

### 2. List what will be deleted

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

### 3. Handle worktrees (special)

Worktrees cannot be `rm -rf`'d directly; use git commands. Invoke `${CLAUDE_PLUGIN_ROOT}/scripts/cleanup-worktrees.sh`:

```bash
if [ -f .worktrees/manifest.json ]; then
  bash "$CLAUDE_PLUGIN_ROOT/scripts/cleanup-worktrees.sh"
fi
```

→ This script will:
- Check each worktree for uncommitted changes (skip if present)
- `git worktree remove` cleanly
- Auto-delete already-pushed feat branches; keep unpushed ones with a warning

### 4. Ask for confirmation (unless --force)

Output to the user:
```
即将清理上面列出的内容。
- 你的代码：✅ 完全不动
- 你的文档（PRD/SCHEMA/BLOCKERS 等）：✅ 完全不动
- 你的 git 分支：✅ 仅删除已 push 的 feat/<task> 分支

输入 yes 确认 / no 取消：
```

Wait for the user's reply.

### 5. Execute cleanup

```bash
# Service processes (if still running)
if [ -f .auto-dev/pids.txt ]; then
  bash "$CLAUDE_PLUGIN_ROOT/scripts/down-all.sh"
fi

# Temporary flags
rm -f .auto-dev/RUNNING .auto-dev/current-task .auto-dev/IMPL-DONE

# Logs
rm -rf .auto-dev/logs

# Artifacts (only with --all)
if [[ "$ARGUMENTS" == *"--all"* ]]; then
  rm -rf .auto-dev/artifacts/unit/* .auto-dev/artifacts/e2e/*
fi
```

### 6. Output report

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

## Constraints

- **Never** `rm -rf` directly; all deletions use explicit paths
- **Never** touch any file under `docs/`
- **Never** touch `*.md` (`docs/05-交付/进度日志.md` is also kept as history; --all only cleans artifacts, not md)
- Must list before deleting, so the user can see it
- Worktree deletion goes through the dedicated script (protects uncommitted changes)
