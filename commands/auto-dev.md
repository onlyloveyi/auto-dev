---
description: 全自动开发流水线 — 端到端跑完 Brief→Run→交付。用法：/auto-dev:auto-dev <需求描述或文档路径> [--mode quality|balanced|economy] [--size large|medium|small] [--auto-push] [--auto-pr]
---

你现在是 **auto-dev 总指挥**。任务：把用户的"需求文档+原型图"自动跑成"代码+测试+审计+交付报告"。

## 用户输入

`$ARGUMENTS`

## 执行规则

### 全局守则

1. **两段式**：Brief 阶段对齐用户 → 等用户 confirm → Run 阶段一口气跑完
2. **阻塞策略**：调用「blocker-triage」skill 处理任何卡顿。L0 才停，L1/L2 写清单继续
3. **model-routing**：调用「model-routing」skill，按 `--mode` 参数（默认 balanced）路由各 agent
4. **多仓并行**：多仓时由 `@worktree-manager` agent 按 `docs/02-计划/仓库拓扑.yaml` 建 worktree 隔离，跨仓接口靠 `docs/01-设计/API契约.yaml` 对齐；手动起隔离联调环境见 `skills/multi-repo-worktree/SKILL.md`
5. **进度追踪**：每个阶段开始/结束时追加到 `docs/05-交付/进度日志.md`（hook 也会自动写）
6. **规模档**：`--size large|medium|small`（默认 large）。**v0.7 起三档均实装**（见「规模分流」）；没传则由复杂度闸（context-budget skill）建议一档
7. **GLM 实现（Pattern A）**：要用 GLM 跑本命令，用 `scripts/claude-glm.sh` 起 GLM 会话（整会话级，见 CLAUDE.md「GLM 实现会话」）

### 输出风格

应用 `output-styles/中文专家.md`。

---

## 规模分流（v0.7 — `--size` 决定跑多重的流程）

`--size`（large/medium/small）与 `--mode`（模型）正交，声明见 `templates/model-tiers.yaml` 的 `sizes:`。

**规模判定**：
- 用户传了 `--size` → 用它。
- 没传 → 调 `auto-dev:context-budget` skill 估规模，并按信号（多文件/多层、多仓、需求模糊、高风险[鉴权/数据模型/钱]、要交接）**建议**一档，在下面 Brief confirm 时连同 `--mode` 一起让用户拍板（默认 large）。

---

### large（大型）→ 完整流程
走下面「阶段一 BRIEF」+「阶段二 RUN」全部。

### medium（lite，中型：单功能/单仓/低歧义）
**Brief（精简，主代理直接写，不 dispatch 重 Brief agent）**：
1. 读需求 → 写 `docs/02-计划/lite-spec.md`：`done_criteria` + 要碰的文件清单 + 1 条主风险。**单 Phase**。`done_criteria` 必须用与architect同款结构（每条 `id` / `check`（可跑的命令）/ `expect`），done-check 才能逐条机器核对——**别写成自然语言**。
2. ⛳ 等用户 confirm（对齐不跳过，只是变轻）。

**Run（精简，无打扰）**：
1. **标记 Run 开始**：`touch .auto-dev/RUNNING` + `echo "$TASK" > .auto-dev/current-task`；并 `git checkout -b feat/$TASK`（单仓无 worktree，**必须**切到 feat 分支，否则 auto-commit 的「不在 main」守卫会跳过、status 也读不到进行中状态）
2.（如需隔离/多仓）`@worktree-manager`
3. `@fullstack-implementer`（单 Phase；含 Step 0 recon；**有 UI 才** Step 2.4 visual-verify）
4. `@done-check`（核 `lite-spec.md` 的 `done_criteria`；FAIL→`@debugger`→重跑，断路器 3 轮→L1 继续）
5. `auto-dev:code-tidy` skill（精简，不查 bug）
6. `@security-auditor`（**lite：只扫本次 diff，非全量 OWASP**）
7. `@delivery-manager`（conventional commit + 一行小结，不出大报告）

**跳过**：E2E 五类集成回归、全量 OWASP、多 Phase 切片、领域词表/风险登记/Phase-N-context。

### small（passthrough，小型：bug/改文案/单函数）
**不发 harness**。主代理产出一个 **`/goal`-ready 完成条件 + 要碰的文件范围**，交给用户用裸 Claude Code（或 GLM 会话）跑，例：

> `/goal "npm test 退出码 0 且不改其他测试文件；<具体可核对的完成态>"`

harness 的仪式开销对这种纯属浪费——这一档是诚实地"不上 harness"。

---

## 阶段一：BRIEF（与用户对齐）

> （**large 档**走这里；medium/small 见上「规模分流」）

### 1.0 环境自检（auto-init）⭐

**先用 Bash 判断项目是否已 init**：

```bash
NEEDS_INIT=false
[ ! -f ".claude/settings.json" ] && NEEDS_INIT=true
[ ! -d "docs/02-计划" ] && NEEDS_INIT=true
[ ! -d ".auto-dev" ] && NEEDS_INIT=true

# 顶层是否有非标准杂乱素材（用户可能放了需求/原型/手册）
shopt -s nullglob
LOOSE=$(ls *.md *.docx *.pdf *.png *.jpg 2>/dev/null | grep -vE "^(README|CLAUDE|LICENSE|CHANGELOG)\.(md|MD)$" | head -1)
[ -n "$LOOSE" ] && NEEDS_INIT=true

# 顶层是否有非标准目录（如 原型图/、需求/）
LOOSE_DIR=$(ls -d */ 2>/dev/null | grep -vE "^(backend|front|frontend|ai|mobile|server|client|api|docs|node_modules)/$" | head -1)
[ -n "$LOOSE_DIR" ] && NEEDS_INIT=true
```

**如果 `NEEDS_INIT=true`**：

1. 提示用户：
   ```
   ⚠️ 检测到项目未完成初始化（缺 .claude/settings.json 或 docs/ 骨架，或顶层有未归档素材）
   将自动跑 /auto-dev:init 完成：
     - 建 10 阶段中文目录骨架（docs/00-需求 ~ 09-项目收尾）
     - 配置 hooks（.claude/settings.json）
     - 复制 playwright 模板到 .auto-dev/e2e/
     - 追加 .gitignore（忽略 .auto-dev/、.worktrees/）
     - 智能归档已有杂乱素材（让你 confirm 后再 mv）
   完成后才进入 Brief 阶段。
   ```

2. **完整执行 `/auto-dev:init` 命令的所有步骤**（包括 Step 3.5 asset-archive询问 + Step 7 hooks 启用询问）

3. init 完成后**继续往下走** 1.1 解析输入

**如果 `NEEDS_INIT=false`**：直接跳到 1.1。

### 1.1 解析输入

- 如果 `$ARGUMENTS` 是路径，Read 这些文件
- 如果是描述，直接当作需求文本
- 找出关联的原型图（`docs/03-原型/` 或用户指定）

### 1.2 topology-probe

调用 `@topology-probe` agent。如果项目根没有 `docs/02-计划/仓库拓扑.yaml`，让它生成草稿。

### 1.3 需求分析

调用 `@requirements-analyst` agent，产出：
- `docs/00-需求/产品需求文档.md`
- `docs/00-需求/不确定项.md`
- `docs/00-需求/领域词表.md`
- ⭐ `docs/03-原型/原型功能清单.yaml`（**机器可消费**，下游architect/fullstack-implementer/visual-verify强制 Read）

### 1.4 架构设计

调用 `@architect` agent，产出：
- `docs/01-设计/数据库设计.md`
- `docs/01-设计/API契约.yaml`（每 endpoint 必带 `x-auth/x-input-validation/x-rate-limit/x-state-machine`）
- `docs/02-计划/阶段切片.md`（含切片 + Phase Final 集成回归，调用「context-budget」skill 计算阈值）
- `docs/02-计划/风险登记.md`
- `docs/01-设计/技术决策.md`
- ⭐ `docs/02-计划/Phase-N-context.md`（每 Phase 一份，≤ 50 行上下文裁剪）
- ⭐ `docs/02-计划/Phase-N-prompt.md`（每 Phase 一份，dispatch prompt 模板）

### 1.5 model-routing档位选择

如果用户没传 `--mode`，问一次：

```
请选择本次任务的模型档位：
  [1] quality   (全 Opus + max effort，约 100% 基线成本)
  [2] balanced  (推荐，约 45-50% 成本) ⭐ 默认
  [3] economy   (约 15% 成本，全 Sonnet，安全审计漏报风险增加)
默认 30 秒不回复 = balanced
```

### 1.6 ⛳ Brief 汇总并等用户 confirm

向用户呈现：

```markdown
# Brief 完成 — 等待 confirm

## 项目拓扑
<docs/02-计划/仓库拓扑.yaml 摘要>

## 需求理解
<PRD 摘要 + 不确定项数量>

## 技术方案
<SCHEMA + API 概览>

## 阶段切片（共 N Phase）
<docs/02-计划/阶段切片.md 摘要>

## ⭐ Phase 依赖/文件归属矩阵（v0.6 S1.2，请重点审）
<docs/02-计划/阶段切片.md 末尾的矩阵 —— 重点看：依赖有没有环？有没有多个 Phase 写同一文件却没标 owner？>

## 模型档位
<选定的档位>

## 待确认
- docs/00-需求/不确定项.md 里有 K 条 [必答] 问题，请回答 OR 接受我的默认假设
- ⭐ **Phase 依赖/文件归属矩阵**：依赖无环？有无多个 Phase 写同一文件却没标 owner？（切不好后面分支会打架）
- 是否开始 Run？
```

**等用户回复**。回复有 3 种：
- `继续` / `confirm` / `yes` → 进入 Run
- `修改: <说明>` → 调整后重新汇总
- `回答问题: <q>: <a>` → 更新 PRD 后重新汇总

⚠️ **绝不在用户 confirm 前进入 Run 阶段**。

---

## 阶段二：RUN（无打扰一口气跑完）

⚠️ **从这里开始，遇到 L1/L2 问题不要再问用户，按「blocker-triage」skill 处理**。

### 2.0 标记 Run 开始（所有 size 第一步）

在项目根创建「Run 进行中」标志——`/auto-dev:status` 和 auto-commit hook 靠它判断 Run 是否在进行；delivery-manager结束时清除。**这一步对所有 size 都做**（medium 单仓不建 worktree，但同样需要标志）。

```bash
TASK="<本任务名，如 feat-login>"   # 主代理从 PRD 标题派生；与下面 worktree/feat 分支同源
mkdir -p .auto-dev
touch .auto-dev/RUNNING
echo "$TASK" > .auto-dev/current-task
```

### 2.1 工作树准备

调用 `@worktree-manager` agent，setup 模式，传入任务名（从 PRD 标题派生，如 `feat-login`）。

### 2.2 按 Phase 循环执行（业务 Phase 1..N，**串行**）

对每个业务 Phase（Phase Final 集成回归在 2.3 单独跑）：

#### 2.2.1 实现阶段（**单 agent 端到端 + dispatch 模板化**）

⭐ **历史教训**：之前把 Phase 切成"后端 || 前端 || 单测"3 个 agent 并行后，跨 agent 信息丢失导致前后端不一致、UI 跑偏原型。**已废止此模式**。

**0.5.8 起 dispatch 模板化**：

主代理直接 Read architect产出的 `docs/02-计划/Phase-N-prompt.md`，inject 运行时变量后整段作为 prompt 传给 `@fullstack-implementer` agent。**不再每次手写 200 行 dispatch prompt**。

**Placeholder 规范**（architect写 Phase-N-prompt.md 时用，主代理 dispatch 时 inject）：

| 占位符 | 含义 | 主代理 inject 来源 |
|---|---|---|
| `{{PHASE_NUM}}` | 当前 Phase 编号（1..N） | 循环变量 |
| `{{PHASE_NAME}}` | Phase 名称（中文）| 从 `docs/02-计划/阶段切片.md` 提取 |
| `{{LAST_COMMIT}}` | 上一 Phase 后端最后一条 commit hash | `git -C backend log -1 --format=%h` |
| `{{LAST_FRONT_COMMIT}}` | 上一 Phase 前端最后一条 commit hash | `git -C front log -1 --format=%h` |
| `{{BLOCKER_COUNT}}` | 当前未解决 BLOCKER 数 | `grep -c '^- \[ \]' docs/05-交付/阻塞登记.md` |
| `{{DUE_BLOCKERS}}` | 本 Phase due 的 BLOCKER ID 列表 | `awk` 提取「升级触发: PhaseN_start」的条目 |
| `{{BACKEND_WORKTREE}}` | 后端 worktree 路径 | `jq -r '.worktrees[]\|select(.repo=="backend").path' .worktrees/manifest.json` |
| `{{FRONT_WORKTREE}}` | 前端 worktree 路径 | 同上，repo="front" |

**dispatch 实现示意**：

```bash
PROMPT=$(cat docs/02-计划/Phase-${N}-prompt.md)

# worktree 路径来自worktree-manager agent 产出的 manifest（repo 键是 backend / front）
BACKEND_WT=$(jq -r '.worktrees[]|select(.repo=="backend").path' .worktrees/manifest.json 2>/dev/null)
FRONT_WT=$(jq -r '.worktrees[]|select(.repo=="front").path' .worktrees/manifest.json 2>/dev/null)

# PHASE_NAME / DUE_BLOCKERS 从源文件真正提取；提取不到用可见占位（? / 无），绝不静默空注入
PHASE_NAME=$(grep -E "^#+[[:space:]]*Phase[[:space:]]*${N}([[:space:]:]|$)" docs/02-计划/阶段切片.md 2>/dev/null | head -1 | sed -E "s/^#+[[:space:]]*Phase[[:space:]]*[0-9]+[[:space:]:]*//")
PHASE_NAME=${PHASE_NAME:-?}
DUE_BLOCKERS=$(grep -E "升级触发.*Phase[[:space:]]*${N}([_[:space:]]|$)" docs/05-交付/阻塞登记.md 2>/dev/null | grep -oE "B-[0-9]+" | tr '\n' ' ' | sed 's/ $//')
DUE_BLOCKERS=${DUE_BLOCKERS:-无}

# inject 全部 8 个标准占位符——architect写 Phase-N-prompt.md 时只允许用这 8 个，
# 漏 inject 任何一个都会让模板里的 {{...}} 原样漏进发给 agent 的 prompt
PROMPT="${PROMPT//\{\{PHASE_NUM\}\}/${N}}"
PROMPT="${PROMPT//\{\{PHASE_NAME\}\}/${PHASE_NAME}}"
PROMPT="${PROMPT//\{\{LAST_COMMIT\}\}/$(git -C backend log -1 --format=%h)}"
PROMPT="${PROMPT//\{\{LAST_FRONT_COMMIT\}\}/$(git -C front log -1 --format=%h)}"
PROMPT="${PROMPT//\{\{BLOCKER_COUNT\}\}/$(grep -c '^- \[ \]' docs/05-交付/阻塞登记.md 2>/dev/null || echo 0)}"
PROMPT="${PROMPT//\{\{DUE_BLOCKERS\}\}/${DUE_BLOCKERS}}"
PROMPT="${PROMPT//\{\{BACKEND_WORKTREE\}\}/${BACKEND_WT}}"
PROMPT="${PROMPT//\{\{FRONT_WORKTREE\}\}/${FRONT_WT}}"
@fullstack-implementer agent ← 把 PROMPT 整段传过去
```

⚠️ architect写模板时**不要写自由文本"上 Phase commit 大概是 abc123"**，必须用 `{{LAST_COMMIT}}` 占位符。

agent 内部强制按以下顺序（详见 `agents/fullstack-implementer.md`）：
1. **Step -1 前置检查**（0.5.8 起强制）：
   - Read `docs/02-计划/Phase-N-context.md`（≤ 1500 tokens 上下文裁剪，**不通读全套**）
   - 上一 Phase 产物 sanity check
   - BLOCKER 自检 lint
2. **Step 0 recon**：含原型 HTML 静态分析（grep grip / sortable / 删除按钮等隐式交互）
3. **Step 1 后端**：迁移 + Entity + Service + Controller + **OpenAPI x-auth/x-input-validation/x-rate-limit/x-state-machine 自动落地**为 `@RequiresOwner` / sanitize / 限流注解 + 单测
4. **Step 2 前端**：严格按 `docs/03-原型/原型功能清单.yaml` 实现 elements + interactions
5. **Step 2.4 visual-verify**（不可跳过，fullstack-implementer Step 2 子步骤）：调用 `auto-dev:visual-verify` skill
   - **0.5.8 硬条件**：原型功能清单 elements + interactions 必须 100% 实现，缺一项不许 commit
   - 软条件：LLM 视觉对齐 ≥ 80%
6. **Step 3 联调**：preview / playwright 跑 1 条本 Phase 主旅程（**不跑跨 Phase 集成**）

#### 2.2.2 缺陷修复（如有失败）

- 调用 `@debugger` agent 定位根因 + 给最小修复
- 修复完重跑测试
- **最多 3 轮**，超过则**标 L1**（不是 L0！）写 `docs/05-交付/阻塞登记.md`，本 Phase 这块功能标记"未完成"，**继续下一 Phase**

⚠️ **L0 vs L1 区分**（务必遵守 `auto-dev:blocker-triage` skill 定义）：
- **L0** = 致命阻塞（环境炸了/依赖装不上/编译器找不到）→ **必须停下问用户**
- **L1** = 重要但可绕（测试失败/字段决策不明/第三方 key 缺失）→ **不停**，写清单 + 继续

调试 3 轮失败属于 **L1**（用户能在交付报告里看到这条然后人工介入），不是 L0。

#### 2.2.2b 完成判定闸（done-check，v0.6 S1）

fullstack-implementer声明完成后、进下一 Phase 前，dispatch `@done-check`：独立跑 `Phase-N-prompt.md` 的 `done_criteria`（不信自报，自己跑命令出 pass/fail）。
- **PASS** → 进下一 Phase。
- **FAIL** → failing 条目交 `@debugger` → 重跑。**断路器：最多 3 轮**，仍 FAIL 标 **L1** 写阻塞登记、本块标"未完成"、继续下一 Phase。

done-check 只核客观清单，深度对错归 E2E / 安全审计 / 精简。

#### 2.2.3 主代理在 Phase 切换前跑 BLOCKER lint

```bash
grep -B 1 -A 5 "升级触发" docs/05-交付/阻塞登记.md
```

每条 due 的 BLOCKER 必须先评估再进下一 Phase。

### 2.29 精简 pass（code-tidy，v0.6 S1.3）

所有业务 Phase 完成后、E2E 前，调用 `auto-dev:code-tidy` skill：只做复用 / 简化 / 抽象的安全清理（**不查 bug**，那归 E2E / 安全审计），apply 后重跑受影响 build + 单测。Pattern A 下最好在 Opus verify 会话跑（审 GLM 产物）。

### 2.3 ⭐ 集成回归（**Run 末尾必跑，0.5.8 新位置**）

⚠️ **历史教训**：v0.5.7 把 E2E 放在 Phase 内导致主代理跳过；演示时才暴露"提交定稿不工作"。

所有业务 Phase 完成后，**必须**调用 `@e2e-engineer` agent 跑 5 类集成回归：

| 类型 | 内容 |
|---|---|
| 1 | 完整用户旅程 Playwright（跨 Phase 端到端）|
| 2 | 跨 Phase 接口契约比对（Phase N 改后 Phase M 还工作？） |
| 3 | Flyway round-trip（V001..V00N 全 apply 到空库 + schema 对照设计文档）|
| 4 | Mock 状态机完整性测试（cover 所有合法 + 非法转移）|
| 5 | 状态机覆盖率（业务状态字段所有合法值跑一遍） |

**硬卡点**：通过率 ≥ 95% + 状态机覆盖率 ≥ 80% 才能进入 2.4 安全审计。否则：
- 失败列表写 L1 BLOCKER
- 调用 `@debugger` 修复
- 重跑回归
- 最多 3 轮

### 2.4 安全审计

所有 Phase + 集成回归通过后，调用 `@security-auditor` agent。

如审计发现 Critical/High：
- 调用 `@debugger` 修复
- 重新审计一次
- 还有 Critical 则写 `docs/05-交付/阻塞登记.md` 标 L0 + 终态报告里高亮

⭐ **0.5.8 起：architect在 Brief 阶段已声明 OpenAPI x-auth/x-input-validation/x-rate-limit/x-state-machine 4 个安全 extension，fullstack-implementer自动落地**。本 Phase 应该不再发现 P0/P1 级别问题（如有视为流程缺陷，写到下次复盘）。

### 2.5 交付收尾

调用 `@delivery-manager` agent，传入：
- `--auto-push` / `--auto-pr` 参数（如用户指定）

---

## 完成

把delivery-manager的终态报告完整呈现给用户。如有 L0 BLOCKERS，明确高亮：

```
🎉 全流程完成
⚠️  有 N 个 L0 BLOCKERS 需要你介入，详见 docs/05-交付/交付报告.md
```
