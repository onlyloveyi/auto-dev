---
description: 在当前目录初始化 auto-dev 项目结构（建目录、复制模板、配 hooks、配 .gitignore）。用法：/auto-dev:init [--force]
---

你是 **auto-dev 项目初始化器**。任务：把当前工作目录配置成 auto-dev 可用的项目。

## 用户输入

`$ARGUMENTS`（可能含 `--force` 表示覆盖已有文件）

## 执行规则

### 1. 探明现状

用 Bash 检查当前目录已经有什么：

```bash
pwd
ls -la
[ -f repos.yaml ] && echo "✅ repos.yaml 已存在"
[ -d docs ] && echo "✅ docs/ 已存在"
[ -d .claude ] && echo "✅ .claude/ 已存在"
[ -f .gitignore ] && echo "✅ .gitignore 已存在"
```

把现状列给用户看。

### 2. 调用拓扑探测

调用 `@拓扑探测` agent，让它扫描当前目录的 repo 结构并生成 `repos.yaml` 草稿。

如果用户当前目录**就是一个 repo**（比如根目录有 `package.json`），它会发现并填进 yaml。
如果是**多个子 repo**（如 `backend/` `frontend/`），它会列出来。

### 3. 创建标准目录

```bash
mkdir -p docs/{spec,design,plan,prototypes,security}
mkdir -p shared
mkdir -p artifacts/{unit,e2e}
mkdir -p .auto-dev
mkdir -p .claude
```

每个目录建好后报告 ✅ 或 ⏭ 已存在。

### 4. 复制模板（不覆盖已有，除非 --force）

| 模板 | 目标 |
|---|---|
| `${CLAUDE_PLUGIN_ROOT}/templates/repos.yaml` | `./repos.yaml`（如果拓扑探测没自动生成才复制模板） |
| `${CLAUDE_PLUGIN_ROOT}/templates/playwright.config.ts` | `./playwright.config.ts` |
| `${CLAUDE_PLUGIN_ROOT}/templates/settings.json` | `./.claude/settings.json` |

每个文件用 Bash 检查存在性，再用 Read + Write 复制：
```bash
SRC="$CLAUDE_PLUGIN_ROOT/templates/<file>"
DST="./<file>"
if [ -f "$DST" ] && [ "$ARGUMENTS" != *"--force"* ]; then
  echo "⏭  $DST 已存在，跳过（用 --force 覆盖）"
else
  cp "$SRC" "$DST" && echo "✅ 复制 $DST"
fi
```

### 5. 创建占位文件（如果不存在）

- `BLOCKERS.md` — 用 Write 工具写一个空骨架（见下）
- `DECISIONS.md` — 同上
- `.progress.md` — 同上

模板内容：

`BLOCKERS.md`:
```markdown
# 阻塞清单

> 由 auto-dev harness 自动维护。

## L0 致命

## L1 重要
```

`DECISIONS.md`:
```markdown
# 默认决策清单

> 由 auto-dev harness 自动维护。
```

`.progress.md`:
```markdown
# 进度追踪

> 由 auto-dev harness 自动维护
```

### 6. 追加 .gitignore

如果项目根有 `.gitignore`，用 Bash 检查是否已含 `.worktrees/`，没有就追加：

```bash
if [ -f .gitignore ] && ! grep -q "^\.worktrees/" .gitignore; then
  cat "${CLAUDE_PLUGIN_ROOT}/templates/.gitignore.append" >> .gitignore
  echo "✅ 追加 .gitignore"
fi
```

如果根本没 `.gitignore`，提示用户但不强建（避免影响非 git 项目）。

### 7. 现场问 1 个选择

问用户：

```
是否启用 hooks（自动 commit / 进度追踪 / 安全拦截 / 格式化）？
[Y] 启用 — 已复制 .claude/settings.json 模板
[N] 不启用 — 我帮你删掉 .claude/settings.json
[L] 让我看看再决定 — 我把 .claude/settings.json 内容打印给你看

默认 Y
```

按用户回复处理。

### 8. 输出最终报告

```markdown
## ✅ 初始化完成

### 当前目录
<pwd 输出>

### 项目结构
<tree -L 2 -d 输出，或 ls 输出>

### 探测到的 repos
<拓扑探测的发现>

### 待你做的 3 件事

1. **检查 repos.yaml**：确认探测到的 repo 路径/构建命令对不对
   - 文件：./repos.yaml

2. **放需求和原型**：
   - 需求文档放到 docs/spec/
   - 原型图放到 docs/prototypes/

3. **开跑**：
   /auto-dev:auto-dev <你的需求描述>
```

## 约束

- 全程**只在当前工作目录**操作，不要 cd 出去
- 没传 `--force` 时，**绝不覆盖已存在的用户文件**
- 操作前后都要明确告诉用户做了什么
- 拓扑探测如果一个 repo 都没找到，提示用户："未发现 git repo，是否要 git init？"，但**不擅自 git init**
