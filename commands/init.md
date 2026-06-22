---
description: Initialize an auto-dev project structure in the current directory (create Chinese directories, copy templates, configure hooks, configure .gitignore). Usage: /auto-dev:init [--force]
---

You are the **auto-dev project initializer**. Task: configure the current working directory as an auto-dev-ready project, **fully following the "10-phase Chinese project-management directory" structure**.

## User input

`$ARGUMENTS` (may contain `--force` to overwrite existing files)

## Execution rules

### 1. Detect current state

```bash
pwd
ls -la
[ -d docs ] && echo "✅ docs/ 已存在"
[ -d .auto-dev ] && echo "✅ .auto-dev/ 已存在"
[ -d .claude ] && echo "✅ .claude/ 已存在"
[ -f .gitignore ] && echo "✅ .gitignore 已存在"
[ -f docs/02-计划/仓库拓扑.yaml ] && echo "✅ 仓库拓扑已存在"
```

Show the current state to the user.

### 2. Invoke topology-probe

Invoke the `@topology-probe` agent and have it scan the current directory's repo structure and generate a draft `docs/02-计划/仓库拓扑.yaml`.

### 3. Create the Chinese directory skeleton

⭐ **harness standard directories** (all agents/skills/hooks write to this set of paths):

```bash
mkdir -p docs/00-需求
mkdir -p docs/01-设计
mkdir -p docs/02-计划
mkdir -p docs/03-原型
mkdir -p docs/04-测试/{E2E用例,E2E报告,视觉对比}
mkdir -p docs/05-交付
mkdir -p docs/06-质量与安全
mkdir -p docs/07-沟通管理/{会议纪要,临时材料,现场照片}
mkdir -p docs/08-验收与上线
mkdir -p docs/09-项目收尾
mkdir -p .auto-dev/{state,logs,artifacts/e2e,artifacts/unit,e2e}
mkdir -p .claude
```

Report ✅ or ⏭ already exists for each directory after creation.

**Directory-purpose quick reference** (write to `docs/README.md`):

| Directory | Written by | Content |
|---|---|---|
| `00-需求/` | requirements-analyst + user | Original requirements, PRD, uncertainties, domain glossary |
| `01-设计/` | architect | Database design, API contract, technical decisions |
| `02-计划/` | architect + topology-probe | Phase slicing, risk register, repo topology |
| `03-原型/` | User-provided | Prototypes, design comps, prompts |
| `04-测试/` | e2e-engineer + visual-verify skill | E2E cases + reports + visual diffs |
| `05-交付/` | fullstack-implementer + delivery-manager | Blocker log, implementation decisions, progress log, delivery report |
| `06-质量与安全/` | security-auditor | Security audit report |
| `07-沟通管理/` | Mostly the user | Meeting minutes, ad-hoc files, on-site photos |
| `08-验收与上线/` | Mostly the user | Business acceptance forms, go-live plan, user-training materials |
| `09-项目收尾/` | Mostly the user | Project-closure report, maintenance contracts, lessons learned |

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

⚠️ **Do not let init judge this itself** — the `asset-archive` skill ships with its own rule table + multimodal fallback; just let it handle it.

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

### 5. Create placeholder files (if they don't exist)

- `docs/05-交付/阻塞登记.md`
- `docs/05-交付/实施决策.md`
- `docs/05-交付/进度日志.md`

Template contents:

`docs/05-交付/阻塞登记.md`:
```markdown
# 阻塞清单

> 由 auto-dev harness 自动维护。

## L0 致命

## L1 重要
```

`docs/05-交付/实施决策.md`:
```markdown
# 默认决策清单

> 由 auto-dev harness 自动维护。
```

`docs/05-交付/进度日志.md`:
```markdown
# 进度追踪

> 由 auto-dev harness 自动维护
```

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

### 待你做的 4 件事

1. **检查 docs/02-计划/仓库拓扑.yaml**：确认探测到的 repo 路径/构建命令对不对
2. **检查asset-archive结果**：asset-archive skill 自动迁移的文件如有错位，可手动 mv；新增的素材也可以放到对应 `docs/<阶段>/`
3. **放需求和原型**（如果还没归档）：
   - 原始需求放到 `docs/00-需求/原始需求.md`
   - 原型图放到 `docs/03-原型/`
4. **开跑**：`/auto-dev:auto-dev <你的需求描述>`
```

## Constraints

- Operate **only in the current working directory** the whole time; do not cd out
- When `--force` is not passed, **never overwrite existing user files**
- Always clearly tell the user what was done, before and after each operation
- If topology-probe finds no repos at all, inform the user but **do not run git init on its own**
