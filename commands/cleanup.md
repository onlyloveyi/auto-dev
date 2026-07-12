---
description: Clean up auto-dev runtime artifacts (run.lock / queue tickets / per-task 机房临时物 / worktrees / logs), preserving all documents under docs/ — the docs/tasks/ 任务档案 is NEVER cleaned. Usage: /auto-dev:cleanup [--all] [--keep-artifacts]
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
- `.auto-dev/run.lock/`（Run 互斥锁，兜底清除）
- `.auto-dev/queue/` 下的排队票
- `.auto-dev/tasks/<TASK_ID>/` 里的临时物（logs、IMPL-DONE 切点标志）
- `.auto-dev/pids.txt`
- `.auto-dev/logs/`
- 老布局残留标志（≤v0.9 的 `.auto-dev/{RUNNING,current-task,IMPL-DONE}`）——**发现即顺带清**

### ⚠️ Clean after asking

- `.auto-dev/artifacts/` 与 `.auto-dev/tasks/<TASK_ID>/artifacts/` (unit + E2E artifacts. Unless `--all`, keep them)
- 注册表收尾：`.auto-dev/tasks.yaml` 中 status 为 running/queued 的条目置为 `aborted`（**先列出这些条目问用户确认**，updated 刷新）
- 锁心跳仍新鲜（<30min）时清锁——可能有另一个窗口的 Run 正在进行，必须先让用户确认没有活动 Run

### 🚫 Never touch

- **`docs/tasks/` 任务档案永不清**——它是项目史料（需求/计划/测试/交付 全套留档）
- 真值层：`docs/00-需求/产品需求现状.md`、`docs/00-需求/领域词表.md`、`docs/01-设计/API契约.yaml`、`docs/01-设计/数据库全貌.md`、`docs/01-设计/技术决策.md`、`docs/02-计划/仓库拓扑.yaml`
- Any file under `docs/`（包括任务夹里的阻塞登记/实施决策/进度日志/交付报告/验收报告/安全审计）
- `.auto-dev/state/credentials.yaml`（验收凭据，清了要重新问用户）
- Any code / git branch / git worktree (unless the user runs the `cleanup-worktrees.sh` tool)

## Execution steps

### 1. Pre-check

```bash
pwd
[ -f docs/02-计划/仓库拓扑.yaml ] || { echo "❌ 不是 auto-dev 项目，退出"; exit 0; }

# 活动 Run 保护：锁存在且心跳新鲜 → 大概率有 Run 在跑，提醒用户
if [ -d .auto-dev/run.lock ] && [ -z "$(find .auto-dev/run.lock/heartbeat -mmin +30 2>/dev/null)" ]; then
  echo "⚠️ run.lock 心跳 <30min（owner=$(cat .auto-dev/run.lock/owner 2>/dev/null)）——可能有 Run 正在进行，请确认没有别的窗口在跑再继续"
fi
```

### 2. List what will be deleted

```bash
echo "## 准备清理"
[ -d .worktrees ] && echo "- .worktrees/ ($(du -sh .worktrees | cut -f1))"
[ -d .auto-dev/run.lock ] && echo "- .auto-dev/run.lock/（owner=$(cat .auto-dev/run.lock/owner 2>/dev/null)）"
[ -d .auto-dev/queue ] && [ -n "$(ls .auto-dev/queue 2>/dev/null)" ] && echo "- .auto-dev/queue/ 排队票 $(ls .auto-dev/queue | wc -l) 张"
for d in .auto-dev/tasks/*/; do
  [ -d "$d" ] && echo "- $d 临时物（logs、IMPL-DONE）"
done
[ -f .auto-dev/pids.txt ] && echo "- .auto-dev/pids.txt"
[ -d .auto-dev/logs ] && echo "- .auto-dev/logs/"

# 老布局残留标志（≤v0.9）——发现即顺带清
for legacy in RUNNING current-task IMPL-DONE; do
  [ -e ".auto-dev/$legacy" ] && echo "- .auto-dev/$legacy（老布局残留，顺带清）"
done

if [[ "$ARGUMENTS" == *"--all"* ]]; then
  [ -d .auto-dev/artifacts ] && echo "- .auto-dev/artifacts/ ($(du -sh .auto-dev/artifacts | cut -f1))"
fi

# 注册表待收尾条目（running/queued → aborted，需确认）
grep -nE "status: (running|queued)" .auto-dev/tasks.yaml 2>/dev/null && echo "↑ 以上注册表条目将置为 aborted（需你确认）"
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
- 你的文档（真值层 + docs/tasks/ 任务档案）：✅ 完全不动
- 注册表：running/queued 条目将置为 aborted
- 你的 git 分支：✅ 仅删除已 push 的 feat/<TASK_ID> 分支

输入 yes 确认 / no 取消：
```

Wait for the user's reply.

### 5. Execute cleanup

```bash
# Service processes (if still running)
if [ -f .auto-dev/pids.txt ]; then
  bash "$CLAUDE_PLUGIN_ROOT/scripts/down-all.sh"
fi

# 锁 + 队列
rm -rf .auto-dev/run.lock
rm -rf .auto-dev/queue

# 每任务机房临时物（logs、IMPL-DONE；artifacts 仅 --all 才清）
for d in .auto-dev/tasks/*/; do
  [ -d "$d" ] || continue
  rm -f "$d/IMPL-DONE"
  rm -rf "$d/logs"
  if [[ "$ARGUMENTS" == *"--all"* ]]; then rm -rf "$d/artifacts"; fi
done

# 老布局残留标志（≤v0.9）
rm -f .auto-dev/{RUNNING,current-task,IMPL-DONE}

# pids + Logs
rm -f .auto-dev/pids.txt
rm -rf .auto-dev/logs

# Artifacts (only with --all)
if [[ "$ARGUMENTS" == *"--all"* ]]; then
  rm -rf .auto-dev/artifacts/unit/* .auto-dev/artifacts/e2e/*
fi
```

然后用 Edit 更新注册表 `.auto-dev/tasks.yaml`：把用户确认过的 running/queued 条目 `status` 改为 `aborted`、`updated` 刷新。**只改状态字段，不删条目**（注册表是任务史的一部分）。

### 6. Output report

```markdown
## ✅ 清理完成

### 已清理
- [项目列表：锁/队列票/每任务临时物/日志/老布局残留标志]

### 注册表收尾
- [置为 aborted 的条目列表，如有]

### 已保留
- 你的代码
- 真值层：产品需求现状/领域词表/API契约/数据库全貌/技术决策/仓库拓扑
- 任务档案：docs/tasks/（含各任务的阻塞登记/实施决策/进度日志/交付报告/验收报告——永不清）
- 验收凭据：.auto-dev/state/credentials.yaml
- 测试报告：.auto-dev/artifacts/（除非 --all）

### 保留的 git 分支（请人工处理）
- [列表，如有]

### 下一步
- 开始新任务：/auto-dev:auto-dev <需求>
- 看当前状态：/auto-dev:status
```

## Constraints

- **Never** `rm -rf` directly on unlisted paths; all deletions use explicit paths
- **Never** touch any file under `docs/` — **docs/tasks/ 任务档案永不清**
- **Never** touch `*.md`（任务夹里的进度日志也是史料；--all only cleans artifacts, not md）
- 注册表只改 status（→ aborted），不删条目；改前必须列给用户确认
- Must list before deleting, so the user can see it
- Worktree deletion goes through the dedicated script (protects uncommitted changes)
