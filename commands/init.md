---
description: Initialize an auto-dev project structure in the current directory (create the v2 Chinese directory skeleton — 真值层 + docs/tasks/ 任务档案, copy templates, configure hooks, configure .gitignore; set up the standalone docs git repo for multi-repo projects). Usage: /auto-dev:init [--force]
---

You are the **auto-dev project initializer**. Task: configure the current working directory as an auto-dev-ready project, **fully following the v2 "真值层 + 任务档案 + 英文机房" directory structure**（v0.10）.

## User input

`$ARGUMENTS` (may contain `--force` to overwrite existing files)

## Execution rules

### 1. Detect current state

```bash
pwd
ls -la
[ -d docs ] && echo "✅ docs/ 已存在"
grep -q "auto-dev-layout: v2" docs/README.md 2>/dev/null && echo "✅ docs 布局已是 v2" || echo "ℹ️ docs 无 v2 标记（老项目建议 /auto-dev:migrate-docs，全新项目继续 init）"
[ -d .auto-dev ] && echo "✅ .auto-dev/ 已存在"
[ -d .claude ] && echo "✅ .claude/ 已存在"
[ -f .gitignore ] && echo "✅ .gitignore 已存在"
[ -f docs/02-计划/仓库拓扑.yaml ] && echo "✅ 仓库拓扑已存在"
```

Show the current state to the user. 若 docs/ 已有内容但**没有** v2 标记（≤v0.9 老布局项目），提示用户先跑 `/auto-dev:migrate-docs` 做一次性迁移，不要用 init 硬叠 v2 骨架。

### 2. Invoke topology-probe

Invoke the `@topology-probe` agent and have it scan the current directory's repo structure and generate a draft `docs/02-计划/仓库拓扑.yaml`.

### 3. Create the v2 Chinese directory skeleton

⭐ **harness standard directories** (all agents/skills/hooks write to this set of paths)。不再预建 04/05/06 三个目录——它们的内容已迁入任务档案夹的 `测试/` 与 `交付/`（任务夹随 Brief 建档出生，init 不预建）：

```bash
mkdir -p docs/00-需求/参考
mkdir -p docs/01-设计
mkdir -p docs/02-计划
mkdir -p docs/03-原型
mkdir -p docs/tasks
mkdir -p docs/07-沟通管理/{会议纪要,临时材料,现场照片}
mkdir -p docs/08-验收与上线
mkdir -p docs/09-项目收尾
mkdir -p .auto-dev/{state,logs,queue,tasks,artifacts/e2e,artifacts/unit,e2e}
mkdir -p .claude
```

Report ✅ or ⏭ already exists for each directory after creation.

**docs/README.md v2 导航模板**（write to `docs/README.md`；文件已存在且无 `--force` 则跳过）：

````markdown
<!-- auto-dev-layout: v2 -->
# docs 导航（auto-dev v2：真值层 + 任务档案）

| 目录 | 层 | 谁写 | 内容 |
|---|---|---|---|
| `00-需求/` | 真值层 | requirements-analyst + delivery 回写 | 产品需求现状.md（/auto-dev:docs-consolidate 按需整编）、领域词表.md（每轮 delivery 追加）、参考/（收编的系统级文档） |
| `01-设计/` | 真值层 | architect + delivery 回写 | API契约.yaml（锁存量+追加）、数据库全貌.md（每轮机械合并）、技术决策.md（条目带 [TASK_ID]） |
| `02-计划/` | 真值层 | topology-probe | 仓库拓扑.yaml |
| `03-原型/` | 用户目录 | 用户 | 长期原型素材、设计稿 |
| `tasks/<YYYYMMDD-中文短名>/` | 任务档案 | 各 agent（一轮任务 = 一夹） | 任务卡.md + 需求/ 计划/ 测试/ 交付/ |
| `07-沟通管理/` | 用户目录 | 用户 | 会议纪要、临时材料、现场照片 |
| `08-验收与上线/` | 用户目录 | 用户 | 业务验收单、上线计划、培训材料 |
| `09-项目收尾/` | 用户目录 | 用户 | 收尾报告、维护合同、经验教训 |

任务索引见 [tasks/README.md](tasks/README.md)。
````

**docs/tasks/README.md 任务索引模板**（文件已存在则跳过）：

```markdown
# 任务索引

| 档案夹 | 英文id | 状态 | 日期 | 一句话 | 交付报告 |
|---|---|---|---|---|---|
```

### 3.5 Smart asset-archive (if the project root has messy top-level items) ⭐

The freshly created docs/ skeleton is empty. If the user has already dropped a pile of materials into the project root (requirement drafts, prototypes, guidance manuals, meeting minutes...), invoke the `auto-dev:asset-archive` skill to scan and place them.

**When to skip this step**:
- The project root has nothing besides standard items like `backend/`, `front/`, `docs/`, `.git`, `.gitignore`, `README.md`, `LICENSE`, `CLAUDE.md`

**When to run it**:
- Top-level has scattered `*.md`, `*.docx`, `*.pdf`, `*.png`
- Top-level has Chinese directories like `原型图/`, `需求/`, `会议纪要/`

**How to run it**:

```
Invoke the auto-dev:asset-archive skill
→ the skill scans the top level + gives an archiving-suggestion table + waits for user to reply A/E/K/S
→ after the user confirms, perform mv (with rename cleanup)
→ the skill outputs a report
```

⚠️ **Do not let init judge this itself** — the `asset-archive` skill ships with its own rule table + multimodal fallback; just let it handle it. 目标路径已按 v2 同步：原型/设计稿 → `docs/03-原型/`（不变）；需求文档/截图 → 当前活动任务的 `${TASK_DIR}/需求/`（init 时通常无活动任务 → `docs/00-需求/参考/`）；系统级文档（接口文档/说明书）→ `docs/00-需求/参考/`；会议/照片 → 07/08/09 不变。

### 4. Copy templates (do not overwrite existing, unless --force)

| Template | Target |
|---|---|
| `${CLAUDE_PLUGIN_ROOT}/templates/playwright.config.ts` | `./.auto-dev/e2e/playwright.config.ts` |
| `${CLAUDE_PLUGIN_ROOT}/templates/playwright-login.mjs` | `./.auto-dev/e2e/playwright-login.mjs` |
| `${CLAUDE_PLUGIN_ROOT}/templates/baseline-screenshots.mjs` ⭐ | `./.auto-dev/e2e/baseline-screenshots.mjs` |
| `${CLAUDE_PLUGIN_ROOT}/templates/visual-check.mjs` ⭐ | `./.auto-dev/e2e/visual-check.mjs` |
| `${CLAUDE_PLUGIN_ROOT}/templates/login.config.example.json` | `./.auto-dev/state/login.config.example.json` |
| `${CLAUDE_PLUGIN_ROOT}/templates/MOCK_CONTRACT.example.md` ⭐ | `./<frontend>/mock/MOCK_CONTRACT.md` (**only copy when the frontend directory has a mock/ subdirectory**)|
| `${CLAUDE_PLUGIN_ROOT}/templates/settings.json` | `./.claude/settings.json` |

```bash
SRC="$CLAUDE_PLUGIN_ROOT/templates/<file>"
DST="./<file>"
if [ -f "$DST" ] && [[ "$ARGUMENTS" != *"--force"* ]]; then
  echo "⏭  $DST 已存在，跳过（用 --force 覆盖）"
else
  cp "$SRC" "$DST" && echo "✅ 复制 $DST"
fi
```

### 5. docs 独立仓（多仓项目）⭐ v0.10

任务级文件（阻塞登记/实施决策/进度日志等）**不再由 init 预建**——它们随 Brief 建档出生在 `docs/tasks/<夹>/交付/`。init 在这一步只负责给 docs 上版本控制：

```bash
# 条件（spec §3.5）：多仓（≥2 个子目录各自是 git 仓）且项目根非 git 仓 → docs 独立成仓
SUBREPOS=$(find . -maxdepth 2 -name .git -not -path "./.worktrees/*" -not -path "./docs/*" | wc -l | tr -d ' ')
if ! git rev-parse --git-dir >/dev/null 2>&1 && [ "$SUBREPOS" -ge 2 ]; then
  if [ ! -d docs/.git ]; then
    git -C docs init -q
    git -C docs add -A
    git -C docs commit -qm "chore: docs 独立仓首次提交（auto-dev init v2）"
    echo "✅ docs/ 已独立成 git 仓（真值层/任务档案写坏可回滚）"
  else
    echo "⏭  docs/.git 已存在，跳过"
  fi
else
  echo "⏭  非「多仓且根非 git 仓」场景（单仓项目 docs 由业务仓追踪；或子仓不足 2 个），跳过 docs 独立仓"
fi
```

后续 commit 时机由各 spec 显式规定：Brief 建档完、每轮 delivery 回写完、consolidate 完各提交一次；auto-commit hook 在 Run 期间顺带提交。

### 6. Append to .gitignore

```bash
if [ -f .gitignore ] && ! grep -q "^\.auto-dev/$" .gitignore; then
  cat "${CLAUDE_PLUGIN_ROOT}/templates/.gitignore.append" >> .gitignore
  echo "✅ 追加 .gitignore（含 .auto-dev/、.worktrees/、node_modules/ 等）"
fi
```

If there's no `.gitignore` at all, tell the user but do not force-create one.

### 7. Ask one on-the-spot choice

```
Enable hooks (auto-commit / progress-tracking / security-blocking / formatting)?
[Y] Enable — .claude/settings.json template already copied
[N] Don't enable — I'll delete .claude/settings.json for you
[L] Let me see before deciding — I'll print the .claude/settings.json content for you

Default Y
```

### 8. Output the final report

```markdown
## ✅ 初始化完成

### 当前目录
<pwd output>

### 项目结构
<tree -L 2 -d output>

### 探测到的 repos
<topology-probe's findings>

### docs 版本控制
<独立仓已建 / 由业务仓追踪>

### 待你做的 4 件事

1. **检查 docs/02-计划/仓库拓扑.yaml**：确认探测到的 repo 路径/构建命令对不对
2. **检查asset-archive结果**：asset-archive skill 自动迁移的文件如有错位，可手动 mv；新增素材也可以放到对应目录（系统级参考 → `docs/00-需求/参考/`，原型 → `docs/03-原型/`）
3. **放需求和原型**（如果还没归档）：
   - 原始需求文档可先放 `docs/00-需求/参考/`，或直接把路径传给 `/auto-dev:brief`——Brief 起手建档后会归入任务夹 `需求/` 下
   - 原型图放到 `docs/03-原型/`
4. **开跑**：`/auto-dev:auto-dev <你的需求描述>`
```

## Constraints

- Operate **only in the current working directory** the whole time; do not cd out
- When `--force` is not passed, **never overwrite existing user files**（docs/README.md、docs/tasks/README.md 同样遵守）
- Always clearly tell the user what was done, before and after each operation
- If topology-probe finds no repos at all, inform the user but **do not run git init on the business code on its own**（docs 独立仓是唯一例外，且仅在多仓且根非 git 仓时）
- 老布局项目（docs 有内容但无 v2 标记）：先建议 `/auto-dev:migrate-docs`，不要硬叠骨架
