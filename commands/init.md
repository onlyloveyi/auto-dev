---
description: 在当前目录初始化 auto-dev 项目结构（建中文目录、复制模板、配 hooks、配 .gitignore）。用法：/auto-dev:init [--force]
---

你是 **auto-dev 项目初始化器**。任务：把当前工作目录配置成 auto-dev 可用的项目，**全部按"10 阶段中文项目管理目录"**。

## 用户输入

`$ARGUMENTS`（可能含 `--force` 表示覆盖已有文件）

## 执行规则

### 1. 探明现状

```bash
pwd
ls -la
[ -d docs ] && echo "✅ docs/ 已存在"
[ -d .auto-dev ] && echo "✅ .auto-dev/ 已存在"
[ -d .claude ] && echo "✅ .claude/ 已存在"
[ -f .gitignore ] && echo "✅ .gitignore 已存在"
[ -f docs/02-计划/仓库拓扑.yaml ] && echo "✅ 仓库拓扑已存在"
```

把现状列给用户看。

### 2. 调用topology-probe

调用 `@topology-probe` agent，让它扫描当前目录的 repo 结构并生成 `docs/02-计划/仓库拓扑.yaml` 草稿。

### 3. 创建中文目录骨架

⭐ **harness 标准目录**（所有 agent/skill/hook 都向这套路径写）：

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

每个目录建好后报告 ✅ 或 ⏭ 已存在。

**目录用途速记**（写到 `docs/README.md`）：

| 目录 | 谁写 | 内容 |
|---|---|---|
| `00-需求/` | requirements-analyst + 用户 | 原始需求、PRD、不确定项、领域词表 |
| `01-设计/` | architect | 数据库设计、API 契约、技术决策 |
| `02-计划/` | architect + topology-probe | 阶段切片、风险登记、仓库拓扑 |
| `03-原型/` | 用户提供 | 原型图、设计稿、提示词 |
| `04-测试/` | E2E 工程师 + visual-verify skill | E2E 用例 + 报告 + 视觉对比 |
| `05-交付/` | fullstack-implementer + delivery-manager | 阻塞登记、实施决策、进度日志、交付报告 |
| `06-质量与安全/` | security-auditor | 安全审计报告 |
| `07-沟通管理/` | 用户为主 | 会议纪要、临时文件、现场照片 |
| `08-验收与上线/` | 用户为主 | 业务验收单、上线计划、用户培训材料 |
| `09-项目收尾/` | 用户为主 | 项目收尾报告、维护合同、经验总结 |

### 3.5 智能asset-archive（如果项目根有杂乱顶层项）⭐

刚建好的 docs/ 骨架是空的。如果用户已经在项目根扔了一堆素材（需求初稿、原型图、指导手册、会议纪要……），调用 `auto-dev:asset-archive` skill 把它们扫描+归位。

**何时跳过这一步**：
- 项目根除了 `backend/`、`front/`、`docs/`、`.git`、`.gitignore`、`README.md`、`LICENSE`、`CLAUDE.md` 等标准项之外没有别的东西

**何时执行**：
- 看到顶层有 `*.md`、`*.docx`、`*.pdf`、`*.png` 散落
- 看到顶层有 `原型图/`、`需求/`、`会议纪要/` 等中文目录

**执行方式**：

```
调用 auto-dev:asset-archive skill
→ skill 扫描顶层 + 给出归档建议表 + 等用户回 A/E/K/S
→ 用户确认后执行 mv（带改名清理）
→ skill 输出报告
```

⚠️ **不要让 init 自己做判断**——`asset-archive` skill 自带规则表 + 多模态兜底，让它处理就行。

### 4. 复制模板（不覆盖已有，除非 --force）

| 模板 | 目标 |
|---|---|
| `${CLAUDE_PLUGIN_ROOT}/templates/playwright.config.ts` | `./.auto-dev/e2e/playwright.config.ts` |
| `${CLAUDE_PLUGIN_ROOT}/templates/playwright-login.mjs` | `./.auto-dev/e2e/playwright-login.mjs` |
| `${CLAUDE_PLUGIN_ROOT}/templates/baseline-screenshots.mjs` ⭐ | `./.auto-dev/e2e/baseline-screenshots.mjs` |
| `${CLAUDE_PLUGIN_ROOT}/templates/visual-check.mjs` ⭐ | `./.auto-dev/e2e/visual-check.mjs` |
| `${CLAUDE_PLUGIN_ROOT}/templates/login.config.example.json` | `./.auto-dev/state/login.config.example.json` |
| `${CLAUDE_PLUGIN_ROOT}/templates/MOCK_CONTRACT.example.md` ⭐ | `./<frontend>/mock/MOCK_CONTRACT.md`（**只在前端目录有 mock/ 子目录时复制**）|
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

### 5. 创建占位文件（如果不存在）

- `docs/05-交付/阻塞登记.md`
- `docs/05-交付/实施决策.md`
- `docs/05-交付/进度日志.md`

模板内容：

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

### 6. 追加 .gitignore

```bash
if [ -f .gitignore ] && ! grep -q "^\.auto-dev/$" .gitignore; then
  cat "${CLAUDE_PLUGIN_ROOT}/templates/.gitignore.append" >> .gitignore
  echo "✅ 追加 .gitignore（含 .auto-dev/、.worktrees/、node_modules/ 等）"
fi
```

如果根本没 `.gitignore`，提示用户但不强建。

### 7. 现场问 1 个选择

```
是否启用 hooks（自动 commit / 进度追踪 / 安全拦截 / 格式化）？
[Y] 启用 — 已复制 .claude/settings.json 模板
[N] 不启用 — 我帮你删掉 .claude/settings.json
[L] 让我看看再决定 — 我把 .claude/settings.json 内容打印给你看

默认 Y
```

### 8. 输出最终报告

```markdown
## ✅ 初始化完成

### 当前目录
<pwd 输出>

### 项目结构
<tree -L 2 -d 输出>

### 探测到的 repos
<topology-probe的发现>

### 待你做的 4 件事

1. **检查 docs/02-计划/仓库拓扑.yaml**：确认探测到的 repo 路径/构建命令对不对
2. **检查asset-archive结果**：asset-archive skill 自动迁移的文件如有错位，可手动 mv；新增的素材也可以放到对应 `docs/<阶段>/`
3. **放需求和原型**（如果还没归档）：
   - 原始需求放到 `docs/00-需求/原始需求.md`
   - 原型图放到 `docs/03-原型/`
4. **开跑**：`/auto-dev:auto-dev <你的需求描述>`
```

## 约束

- 全程**只在当前工作目录**操作，不要 cd 出去
- 没传 `--force` 时，**绝不覆盖已存在的用户文件**
- 操作前后都要明确告诉用户做了什么
- topology-probe如果一个 repo 都没找到，提示用户但**不擅自 git init**
