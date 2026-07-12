---
name: asset-archive
description: Scan the "messy top-level files/directories" in the project root, classify by rules which docs phase subdirectory they should go into, present a suggested checklist, and execute the migration after the user confirms. Dedicated to Step 3.5 of the init command; users can also invoke it standalone to tidy an existing project root. Use when init detects non-standard top-level items outside docs.
---

# asset-archive

> "When users start a new project they have usually already accumulated a pile of materials (requirement drafts, prototype images, guidance manuals, meeting minutes, signed scans...) dumped in the project root. This skill identifies and relocates them so the user does fewer manual mvs."

## When to use

- Step 3.5 of the `init` command (after creating the directory skeleton, before copying templates)
- User invokes it proactively: "help me tidy the root directory"
- Mid-project discovery that the root directory is messy again and a batch tidy is wanted

## Inputs

- The project root working directory
- The existing `docs/` v2 skeleton — 真值层 + `docs/tasks/` 任务档案 (guaranteed by the init command)
- 当前活动任务的 `TASK_DIR`（如有）：优先用调用方传入的 `TASK_DIR`；否则取 `.auto-dev/tasks.yaml` 里最近一条状态非 delivered/aborted 的任务的档案夹 `docs/tasks/<dir>/`；都没有 → 任务类材料一律落系统级参考目录 `docs/00-需求/参考/`

## Workflow

### Step 1: Scan the top level

```bash
# List all top-level items (including hidden)
ls -la
```

**Whitelist of "standard items" to leave untouched** (recognized as non-materials, skipped):

| Category | Names |
|---|---|
| Business code | `backend/` `front/` `frontend/` `ai/` `mobile/` `server/` `client/` `api/` any directory containing `package.json/pom.xml/Cargo.toml` etc. |
| harness standard | `docs/` `.auto-dev/` `.claude/` `.worktrees/` |
| Version/system | `.git/` `.gitignore` `.gitattributes` `.editorconfig` `.DS_Store` `node_modules/` |
| Common metadata | `README.md` `LICENSE` `CLAUDE.md` `CHANGELOG.md` |

**The remaining "unfamiliar items"** are the archiving targets.

### Step 2: Classify by rules (literal match first, then multimodal fallback)

#### 2.1 Filename rule table (match by priority, stop on first hit)

| # | Name trait (Chinese/English, case-insensitive) | Destination |
|---|---|---|
| 1 | Contains `原型` `prototype` `mockup` `线框` `wireframe` `figma` | `docs/03-原型/`（用户长期素材，不变） |
| 2 | Contains `提示词` `prompt` `设计稿` | `docs/03-原型/` |
| 3 | Contains `需求` `requirements` `PRD` `初稿` `规格` `spec` | 当前活动任务 `${TASK_DIR}/需求/`；无活动任务 → `docs/00-需求/参考/` |
| 4 | Contains `指导手册` `开发手册` `manual` `guideline` `规范` `约定` | `docs/00-需求/参考/`（系统级文档） |
| 5 | Contains `数据库设计` `schema` `ERD` `ER图` `DDL` | `docs/00-需求/参考/`（系统级文档） |
| 6 | Contains `API` `接口文档` `openapi` `swagger` | `docs/00-需求/参考/`（系统级文档） |
| 7 | Contains `阶段` `计划` `roadmap` `phases` `plan` `milestone` | 当前活动任务 `${TASK_DIR}/计划/`；无活动任务 → `docs/00-需求/参考/` |
| 8 | Contains `风险` `risk` | 当前活动任务 `${TASK_DIR}/计划/`；无活动任务 → `docs/00-需求/参考/` |
| 9 | Contains `测试` `test` `用例` `case` (and does not contain spec.ts/spec.js) | 当前活动任务 `${TASK_DIR}/测试/`；无活动任务 → `docs/00-需求/参考/` |
| 10 | Contains `阻塞` `blocker` `已知问题` `issue` | 当前活动任务 `${TASK_DIR}/交付/`；无活动任务 → `docs/00-需求/参考/` |
| 11 | Contains `决策` `decision` `选型` | 实施类 → 当前活动任务 `${TASK_DIR}/交付/`；架构类（系统级）→ `docs/00-需求/参考/` |
| 12 | Contains `审计` `安全` `audit` `security` `渗透` | 当前活动任务 `${TASK_DIR}/测试/`；无活动任务 → `docs/00-需求/参考/` |
| 13 | Contains `会议` `纪要` `minutes` | `docs/07-沟通管理/会议纪要/` |
| 14 | Contains `照片` `photo` `screenshot` (not for testing) | `docs/07-沟通管理/现场照片/` |
| 15 | Contains `验收` `签字` `acceptance` `signoff` | `docs/08-验收与上线/` |
| 16 | Contains `上线` `部署` `deploy` `release notes` | `docs/08-验收与上线/` |
| 17 | Contains `合同` `维护` `contract` `SLA` `保修` | `docs/09-项目收尾/` |
| 18 | Contains `收尾` `总结` `复盘` `retro` `lesson` | `docs/09-项目收尾/` |

#### 2.2 Multimodal fallback (when no rule hits)

For files such as .docx/.pdf/.png/.jpg that cannot be judged by name alone:

```
- Documents (.pdf): directly Read (`pages` parameter, built into Claude Code) to skim the first page + table of contents; .docx inferred from filename + the directory it sits in
- Images (.png/.jpg): directly Read for multimodal recognition
  - Looks like a page UI? → docs/03-原型/
  - Looks like a signed scan? → docs/08-验收与上线/
  - Looks like an on-site photo (people/office)? → docs/07-沟通管理/现场照片/
  - Looks like an architecture/flow diagram? → docs/00-需求/参考/（系统级文档）
  - Looks like a requirement screenshot? → 当前活动任务 ${TASK_DIR}/需求/；无活动任务 → docs/00-需求/参考/
- Text .md: Read the first 500 characters to judge
```

#### 2.3 Handling directories

If it is a directory (e.g. `原型图/`):
- Move the whole directory into the corresponding location (preserve substructure)
- Do not expand the files inside for a second-pass classification (unless the user explicitly requests it)

### Step 3: Filename cleanup (suggested items, user may decline)

| Pattern | Handling |
|---|---|
| "Process-number prefixes" like `step1 ` `step2 ` `01-` | Remove (process info goes via docs phase numbers) |
| Version numbers like `v1-0430` `v2.1` `_v3` | Remove (versioning goes via git) |
| Date prefixes like `2024-03-15_` | Keep (common for meeting/minutes type) |
| Mixed Chinese/English with stray spaces, e.g. `step2 采购` → `采购` | Normalize |
| Full-width symbols `（` `）` `，` | Convert to half-width (optional) |

**Note**: Keeping the original name as a copy does not affect content; renaming only affects readability. **Do not force-rename by default**; let the user tick checkboxes in the confirmation table.

### Step 4: Output the suggested checklist

Present a table to the user:

```markdown
## asset-archive建议（共 N 项）

| # | 当前 | 推断归宿 | 推断依据 | 建议改名 |
|---|---|---|---|---|
| 1 | `原型图/` | `docs/03-原型/原型图/` | 名字含"原型" | （保留原名） |
| 2 | `单体项目开发指导手册.docx` | `docs/00-需求/参考/单体项目开发指导手册.docx` | 含"开发指导手册"（系统级） | （保留原名） |
| 3 | `step2 采购方案生成方案初稿 v1-0430.md` | `docs/00-需求/参考/采购方案生成方案初稿.md` | 含"初稿"+"方案"（无活动任务，落参考） | 去 step 前缀 + 去版本号 |
| 4 | `step3 产品原型设计提示词 v1-0430.md` | `docs/03-原型/产品原型设计提示词.md` | 含"原型设计提示词" | 去 step 前缀 + 去版本号 |
| 5 | `mystery.png` | ❓ 无法判断 | （需多模态识别） | — |

🤔 不确定项：1（用 Read 看 mystery.png 后判断）
```

**Ask the user**:

```
请选择处理方式：
[A] 全部接受 — 按建议执行所有迁移和改名
[E] 逐项审视 — 我把每条都过给你确认
[K] 保留原名 — 接受归宿但不改名
[S] 跳过 — 我自己手动整理，不归档
```

### Step 5: Execute the migration

After the user replies A or confirms each item:

```bash
# 创建必要的子目录（如果归宿父目录不存在）
mkdir -p docs/03-原型 docs/00-需求/参考 ...

# 逐条 mv（带改名）
mv "原型图" "docs/03-原型/原型图"
mv "step2 采购方案生成方案初稿 v1-0430.md" "docs/00-需求/参考/采购方案生成方案初稿.md"
# ...
```

**Conflict handling**:
- A file with the same name already exists at the target location → do not overwrite, append a `.imported` suffix (e.g. `产品原型设计提示词.imported.md`), and flag it in the report
- Source is an empty directory → skip (no need to archive)
- No write permission → report the error and skip that item

### Step 6: Output the report

```markdown
## ✅ asset-archive完成

### 已迁移（共 N 项）
- `原型图/` → `docs/03-原型/原型图/`
- `单体项目开发指导手册.docx` → `docs/00-需求/参考/单体项目开发指导手册.docx`
- ...

### 已改名（共 K 项）
- `step2 采购方案生成方案初稿 v1-0430.md` → `采购方案生成方案初稿.md`

### 跳过（共 M 项）
- `mystery.png` — 多模态识别失败，请人工归档

### 冲突（共 L 项）
- `docs/03-原型/login.png` 已存在，新文件存为 `login.imported.png`

### 项目根现状
<ls -la 输出，应该只剩白名单标准项>
```

## Constraints

- **Never move files before the user confirms**: all mvs must wait for the user to reply A/E/K/S
- **Never delete files**: even ones that look junky; at most mv them to `docs/00-需求/参考/` or leave them in place
- **Preserve original mtime**: use `mv -p` or `cp -p` to keep timestamps unchanged (so the user sees when files were created)
- **No recursive second-pass archiving**: if a directory moved into `docs/03-原型/` contains PDFs, do **not** classify them again
- **Whitelist is strict**: business code directories (containing package.json etc.) are never touched
- **Be honest about multimodal recognition failures**: do not guess blindly; prefer marking "unrecognized" for the user to handle

## Completion signal

```
✅ asset-archive完成
- 扫描顶层项：N
- 已归档：M
- 已改名：K
- 跳过：L
- 冲突：J
```
