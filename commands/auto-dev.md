---
description: Fully automated development pipeline — runs Brief→Run→Delivery end to end. Usage: /auto-dev:auto-dev <需求描述或文档路径> [--mode quality|balanced|economy] [--size large|medium|small] [--task-type greenfield|brownfield] [--auto-push] [--auto-pr]
---

You are now the **auto-dev commander**. Task: automatically turn the user's "requirements doc + prototype" into "code + tests + audit + delivery report".

## User input

`$ARGUMENTS`

## Execution rules

### Global rules

1. **Two-phase**: align with the user in the Brief phase → wait for the user to confirm（v0.10.1：唯一常态确认点在**需求层** §1.4，architect 之后默认直进 Run、仅 `[ARCH]` 例外定向升级 §1.5b）→ run the Run phase to completion in one go
2. **Blocker strategy**: invoke the `blocker-triage` skill to handle any stall. Only stop for L0; for L1/L2 write to the list and continue
3. **model-routing**: invoke the `model-routing` skill to route each agent per the `--mode` argument (default balanced)
4. **Multi-repo parallel**: in multi-repo cases the `@worktree-manager` agent builds isolated worktrees per `docs/02-计划/仓库拓扑.yaml`, and cross-repo interfaces are aligned via `docs/01-设计/API契约.yaml`; for manually spinning up an isolated integration env see `skills/multi-repo-worktree/SKILL.md`
5. **Progress tracking**: append to `${TASK_DIR}/交付/进度日志.md` at the start/end of each phase（TASK_DIR 来自 §0.5 任务建档；the hook also writes automatically, 从 `.auto-dev/run.lock/taskdir` 定位）
6. **Size tier**: `--size large|medium|small` (default large). **As of v0.7 all three tiers are implemented** (see "Size routing"); if not passed, the complexity gate (context-budget skill) suggests a tier
7. **GLM implementation (Pattern A)**: to run this command with GLM, use `scripts/claude-glm.sh` to start a GLM session (whole-session level, see CLAUDE.md "GLM implementation session")

### Output style

Apply `output-styles/中文专家.md`.

---

## Size routing (v0.7 — `--size` decides how heavy the flow runs)

`--size` (large/medium/small) is orthogonal to `--mode` (model); the declaration is under `templates/model-tiers.yaml` `sizes:`.

**Size determination** (⚠️ harness 提议、用户在 Brief confirm 拍板 —— **绝不让用户裸判 size**；用户往往不知道自己的需求算大算小)：
- User passed `--size` → use it.
- Not passed → invoke the `auto-dev:context-budget` skill to estimate, then **apply the hard boundary below** (不要只凭感觉), **suggest** a tier for the user to confirm, and **有疑问一律上推（就高不就低）**。

  **`small`（passthrough — 踢出 harness、只剩一句 `/goal` 兜底）只在以下条件全部成立时才建议** —— 任一不满足 → 上推 `medium`：
  - 单文件改动（或极少数同模块文件），**且**
  - 无跨仓（单 repo），**且**
  - 无新表 / 新迁移 / 新 API 端点，**且**
  - 不碰鉴权 / 钱 / 数据模型 / 状态机 等高风险面，**且**
  - 需求无歧义（一眼能判完成条件）。

  **`medium` vs `large`**：多 Phase / 多仓 / 需求有歧义 / 高风险面 → `large`；否则 `medium`（lite Brief，但 **E2E + 需求验收照跑**）。
  > 为什么默认上推：判成 `small` 就把 done-check 机器逐条验 / verifier 闭环 / 波次全丢了，只剩裸 Claude Code 自觉——**降级漏验的代价远大于多跑一点**。边界模糊时宁可 `medium`。

---

### large → full flow

Run all of "Phase 1: BRIEF" + "Phase 2: RUN" below.

### medium (lite: single feature / single repo / low ambiguity)
**Brief (streamlined, main agent writes directly, does not dispatch the heavy Brief agents)**:
0. **先执行 §0.5 任务建档**（medium 也铸双名 + 建 `TASK_DIR` 骨架 + 注册表登记——lite-spec 要落任务夹）。
1. Read requirements → write `${TASK_DIR}/计划/lite-spec.md`: `done_criteria` + list of files to touch + 1 main risk. **Single Phase**. `done_criteria` must use the same structure as architect (each entry has `id` / `check` (a runnable command) / `expect`), so done-check can verify each entry mechanically — **do not write it as natural language**.
2. ⛳ Wait for the user to confirm (alignment is not skipped, just lighter; confirm 后注册表 status → `confirmed`). Confirm 时同样核验**验收环境三要素**（可登录账号/可写验收DB/外部key——medium 也跑 E2E+verifier；缺项红字预标「无法验证」，v0.10.1）.

**Run (streamlined planning, FULL verification — v0.8: E2E + 验收 不按 size 跳)**:
1. **Run 锁与排队（§0）**: 按 `commands/run.md`「§0 Run 互斥锁与排队」抢锁/排队（注册表 status → running）; and `git checkout -b feat/$TASK_ID` (single repo, no worktree, **must** switch to the feat branch, otherwise auto-commit's "not on main" guard will skip)
2. (If isolation/multi-repo needed) `@worktree-manager`
3. `@fullstack-implementer` (single Phase; includes Step 0 recon; **only if there is UI** Step 2.4 visual-verify)
4. `@done-check` (verify `done_criteria` in `lite-spec.md`; FAIL→`@debugger`→rerun, circuit breaker 3 rounds→L1 continue)
5. `auto-dev:code-tidy` skill (streamlined, does not hunt bugs)
6. `@e2e-engineer` (**v0.8: integration regression — same ≥95% hard gate as large**; reads scenarios from `lite-spec.md` + the running app; single-Phase means the cross-Phase contract class may be N/A, run the applicable classes)
7. `@security-auditor` (**lite: scan only this diff, not full OWASP**)
8. `@verifier` (**v0.8: black-box requirements acceptance — same as large**; acceptance criteria from `lite-spec.md` + the running app; 未达标→debugger→re-verify, 疑问→不确定项)
9. `@delivery-manager` (conventional commit + one-line summary, no big report；收尾成功后释放 `.auto-dev/run.lock` + 注册表 status → delivered)

**Skipped**: full OWASP (security stays diff-scoped), multi-Phase slicing, glossary/risk register/Phase-N-context. ⭐ **E2E 五类回归 + 需求验收 NOT skipped (v0.8 — 功能不管大小都验)**.

### small (passthrough: bug / copy change / single function)
**Does not dispatch the harness**. The main agent produces a **`/goal`-ready completion condition + the file scope to touch**, and hands it to the user to run with bare Claude Code (or a GLM session). ⭐ **v0.8 — even passthrough does not skip verification**: the `/goal` condition **must embed "相关 E2E 用例 green + 对照原始需求黑盒验收通过"** (功能不管大小都验), e.g.:

> `/goal "相关单测+E2E 用例全绿；对照原始需求黑盒验收通过（行为/输出符合预期，对着跑一遍）；no other test files changed; <concrete verifiable completion state>"`

The harness's 6-agent ceremony is overkill for a one-liner, so small doesn't dispatch it — but the two verification gates live in the goal condition instead of being dropped.

---

## Task-type routing (v0.8 — `--task-type` decides greenfield 0→1 vs brownfield 1→N)

`--task-type` (greenfield/brownfield) is a **third axis, orthogonal to `--mode` (model) and `--size` (flow weight)**; declared under `templates/model-tiers.yaml` `task_types:`. This is what makes the harness usable for **adding/completing/optimizing features on an already-built, possibly long-running project**, not only 0→1.

**Task-type determination**:
- User passed `--task-type` → use it.
- Not passed (`auto`) → **auto-detect**: if `docs/01-设计/API契约.yaml` **and** `docs/02-计划/仓库拓扑.yaml` already exist (left by a prior Brief — the project has a locked contract), **suggest `brownfield`**; otherwise `greenfield`. Let the user finalize at the Brief confirm below (together with `--mode` / `--size`).

### greenfield (0→1, default for a fresh project)
Brief runs `full` — topology-probe + requirements-analyst + architect all design from scratch. This is the current behavior; **fully backward-compatible**.

### brownfield (1→N — add a feature / complete / optimize an existing project)

**Brief runs `extend` (still aligns + waits for confirm, just doesn't re-create from zero)**:

1. **Input is flexible** — the user MAY give only the new-requirement text (a paragraph / a short doc). No new prototype is required. Parse it as "本次增量需求".
2. **topology-probe → reuse**: if `docs/02-计划/仓库拓扑.yaml` exists, **reuse it** (do not re-run the full 8-item probe) unless the user passes `--reprobe`; only probe the slice being touched if needed.
3. **requirements-analyst → extend mode**: feed it `【新需求 + 既有 PRD（docs/00-需求/产品需求现状.md）+ 当前 app 现状(recon)】` → it produces a focused **`${TASK_DIR}/需求/增量需求规格.md`** (the delta), not a rewritten PRD. ⭐ If there is **no prototype**, it derives the feature checklist from the requirement itself (`原型功能清单.yaml` → `prototypes: []`), see § "无原型 / 原型已过时" below.
4. **architect → extend mode**: `Read` the existing `docs/01-设计/API契约.yaml` + 真值层 `docs/01-设计/数据库全貌.md`, **lock existing endpoints/tables, only append the new ones** the increment needs (new migrations only; 本轮 DB 增量写 `${TASK_DIR}/计划/数据库设计（增量）.md`) — do NOT restructure or remove existing contracts. Slice only the new work into Phase(s).
5. **Run is unchanged** — still runs per the chosen `--size` (a feature-add to a large app defaults to `--size large`, keeping multi-Phase + E2E 五类 + 全量安全 + **需求验收**). Brownfield does NOT mean "skip the pipeline"; for a genuinely tiny change combine with `--size medium`.

#### ⭐ 无原型 / 原型已过时（brownfield 真值原则）

A long-running project may have **drifted from its original prototype — the old prototype may itself be wrong**. So in brownfield the **source of truth is the new requirement + the currently-running app, NOT the old prototype**:

```
裁决顺序：  新需求 / 验收标准   >   当前 app 的实际行为（现状基线）   >   老原型
```

- **现状基线**: before changing a UI area, fullstack-implementer captures the **current running app** for the touched pages → `${TASK_DIR}/需求/现状基线/<page>.png`. visual-verify / verifier use it as the regression reference ("don't break the parts not asked to change"), instead of diffing against the stale full prototype.
- **冲突**: old prototype contradicts current app AND the new requirement doesn't change that area → do **not** treat the prototype as truth; write it to `${TASK_DIR}/需求/不确定项.md` ([必答], with a "原型 vs 现状" comparison) for the user to decide.
- The **verifier** agent (Run end) validates against the **requirement** + the live app — so "the prototype was wrong" surfaces here rather than shipping.

---

## Phase 1: BRIEF (align with the user)

> (**large** tier runs here; medium/small see "Size routing" above)

### 1.0 Environment self-check (auto-init) ⭐

**First use Bash to determine whether the project is already init'd**:

```bash
NEEDS_INIT=false
[ ! -f ".claude/settings.json" ] && NEEDS_INIT=true
[ ! -d "docs/02-计划" ] && NEEDS_INIT=true
[ ! -d ".auto-dev" ] && NEEDS_INIT=true

# Whether loose, non-standard material exists at top level (user may have dropped requirements/prototype/manuals)
shopt -s nullglob
LOOSE=$(ls *.md *.docx *.pdf *.png *.jpg 2>/dev/null | grep -vE "^(README|CLAUDE|LICENSE|CHANGELOG)\.(md|MD)$" | head -1)
[ -n "$LOOSE" ] && NEEDS_INIT=true

# Whether non-standard directories exist at top level (e.g. 原型图/, 需求/)
LOOSE_DIR=$(ls -d */ 2>/dev/null | grep -vE "^(backend|front|frontend|ai|mobile|server|client|api|docs|node_modules)/$" | head -1)
[ -n "$LOOSE_DIR" ] && NEEDS_INIT=true
```

**If `NEEDS_INIT=true`**:

1. Prompt the user:
   ```
   ⚠️ Detected the project is not initialized (missing .claude/settings.json or docs/ skeleton, or unarchived material at top level)
   Will automatically run /auto-dev:init to complete:
     - Build the docs v2 skeleton（真值层目录 + docs/tasks/ 任务档案层 + README 布局标记）
     - Configure hooks (.claude/settings.json)
     - Copy playwright template to .auto-dev/e2e/
     - Append .gitignore (ignore .auto-dev/, .worktrees/)
     - Intelligently archive existing loose material (let you confirm before mv)
   Only then enter the Brief phase.
   ```

2. **Fully execute all steps of the `/auto-dev:init` command** (including Step 3.5 asset-archive prompt + Step 7 hooks enablement prompt)

3. After init completes, **continue below** to 1.1 parse input

**If `NEEDS_INIT=false`**: jump directly to 1.1.

### 1.1 Parse input

- If `$ARGUMENTS` is a path, Read those files. **If the path is an Office doc (.docx/.xlsx/.pptx) or PDF that may hold screenshots + 文字标注, you do NOT pre-convert it — `@requirements-analyst` normalizes it (extracts text + embedded images with order/association preserved; mechanism left to that agent, not a hardcoded pipeline — see its Workflow Step 1).**
- If it is a description, treat it directly as the requirements text
- **Determine task-type** (see "Task-type routing" above): detect greenfield vs brownfield (auto unless `--task-type` passed). In **brownfield**, treat the input as the **incremental requirement** (即便只给一段新需求文字也可以) and run steps 1.2–1.3 and 1.5 (architect) in their **extend** variants（§1.4 confirm 本身无 extend 之分）.
- Locate the associated prototype (`docs/03-原型/` or user-specified). **If no prototype is found**: that is OK — do not block. Tell requirements-analyst the prototype is absent; it will produce a spec-driven feature checklist (`原型功能清单.yaml` with `prototypes: []`) and add a `[必答]` open question "是否有 UI 原型？没有则按需求/现状驱动实现"。In brownfield this is the normal case (现状基线 replaces the prototype as the visual reference).

### §0.5 任务建档（v0.10，dispatch 任何 agent 之前）

1. 铸双名：`TASK_ID=YYYYMMDD-<english-slug>`（分支名安全）；档案夹名 `YYYYMMDD-<中文短名>`（≤12 字）。同日重名则加 `-2` 后缀。
2. 建骨架：`mkdir -p docs/tasks/<夹名>/{需求,计划,测试,交付}` + `mkdir -p .auto-dev/tasks/<TASK_ID>`；`TASK_DIR=docs/tasks/<夹名>`。
3. 注册表 `.auto-dev/tasks.yaml` 追加条目（无则创建，首行 `tasks:`）：
   ```yaml
     - id: <TASK_ID>
       dir: <夹名>
       title: <一句话>
       status: briefing
       created: <ISO 时间>
       updated: <ISO 时间>
   ```
4. 老布局检测：`docs/README.md` 缺 `<!-- auto-dev-layout: v2 -->` 且 docs/ 下存在老工作集文件（如老布局 `docs/02-计划/` 下的 `阶段切片.md`）→ 提示用户先跑 `/auto-dev:migrate-docs`（不强制；用户拒绝则本轮仍按 v2 建档，老文件不动）。
5. docs 独立仓存在（`docs/.git`）→ `git -C docs add -A && git -C docs commit -m "chore(<TASK_ID>): 建档"`。
6. 任务索引 `docs/tasks/README.md` 追加一行（无则按下述表头创建）：
   `| <夹名> | <TASK_ID> | briefing | <日期> | <一句话> | — |`
   表头：`| 档案夹 | 英文id | 状态 | 日期 | 一句话 | 交付报告 |`
7. confirm 通过后：注册表 status → `confirmed`，updated 刷新。

**TASK_DIR 注入句式**（此后每次 dispatch 子 agent，prompt 开头必带）：
`本任务：TASK_ID=<...>；TASK_DIR=<...>；任务级文档一律读写 TASK_DIR 下（需求/计划/测试/交付），真值层（API契约/仓库拓扑/领域词表/技术决策/数据库全貌/产品需求现状）按绝对路径。`

任务卡模板见 `commands/brief.md`「`任务卡.md` 模板」（§0.5 建档时随骨架创建，requirements-analyst 填内容）。

### 1.2 topology-probe

Invoke the `@topology-probe` agent. If the project root has no `docs/02-计划/仓库拓扑.yaml`, have it generate a draft.

### 1.3 Requirements analysis

Invoke the `@requirements-analyst` agent（dispatch prompt 带 TASK_DIR 注入句式，§0.5）, producing:
- `docs/00-需求/产品需求现状.md`（greenfield 首轮直写真值层；brownfield 产 `${TASK_DIR}/需求/增量需求规格.md`，见 Task-type routing）
- `${TASK_DIR}/需求/不确定项.md`
- `docs/00-需求/领域词表.md`（真值层；本轮新词记 `${TASK_DIR}/需求/领域词表增量.md`，delivery 合并）
- `${TASK_DIR}/任务卡.md`（§0.5 建档创建的骨架，requirements-analyst 填内容）
- ⭐ `${TASK_DIR}/需求/原型功能清单.yaml` (**machine-consumable**; downstream architect/fullstack-implementer/visual-verify must Read it)

### 1.3.5 ⭐ 需求就绪闸（vague → 切片前先澄清，v0.9.2）

Read the `## 需求就绪度` verdict at the top of `${TASK_DIR}/需求/不确定项.md`:

- **READY** → 直接进 §1.4 confirm（需求够清楚、关键项有安全默认，留到 §1.4 confirm 一起拍即可）。
- **NEEDS-CLARIFY** → **在 architect 切片之前，先就关键 `[必答]` 项主动澄清**（否则 architect 在猜测上切架构，Run 做出精致但跑偏的东西，verifier 末尾还对着"猜出来的解释"验收，抓不到方向错）：
  1. 用 **`AskUserQuestion`** 把 requirements-analyst 已写成"问题+具体选项+默认"的关键 `[必答]` 项问用户（一次最多 4 题，多则分批；每题带推荐默认）。这是 Brief 的**主动澄清轮**，不是被动等用户在摘要里抓错假设。
  2. 把回答**折回** `产品需求现状.md` / `增量需求规格.md`（含补全的**验收标准**），并更新/清除 `不确定项.md` 对应项。
  3. 用户答"按你默认"或仍不定的 → 记 `[可推迟]` + 默认假设，继续（**不无限追问**）。
  4. 澄清后再进 §1.4 confirm —— **architect 在已定事实上切片，不在猜测上切**。

> 只在 NEEDS-CLARIFY 触发；清楚的需求不打扰、走 §1.4 单 confirm。与 `--size`（跑多重流程）**正交**——就绪闸只管"开跑前把需求问清楚"。用户往往不知道自己需求算不算清楚，所以由 requirements-analyst(opus/max) 判、主 agent 主动问，**不甩给用户裸判**。

### 1.4 ⛳ Brief confirm — 唯一常态确认点（v0.10.1：从 architect 后前移到需求层）

⚠️ **为什么前移（v0.10.1 复盘 #2）**：architect 完成后的整案 confirm，用户其实判不动——"后端是否校验"是深层技术假设、"抄文字 vs 做计算器"被写成惯例内 UI 落法，扫一眼看不出问题；闸没兜住还每轮打扰。所以常态确认只在**需求层**做这一次（此时用户判的是"需求理解对不对"，判得动）；architect 之后默认 auto-proceed，仅例外升级（§1.5b）。配套两闸：requirements-analyst 的「原始资料意图必答」（配闸 A）+ architect「例外即升级」（配闸 B）。

If the user did not pass `--mode`, fold the tier question into this confirm (默认 30 秒不回复 = balanced)。Present to the user:

```markdown
# 需求对齐 — 等待 confirm（唯一常态确认点）

## 项目拓扑
<docs/02-计划/仓库拓扑.yaml 摘要>

## 需求理解
<PRD/增量需求规格 摘要 + 需求就绪度（NEEDS-CLARIFY 的关键项已在 §1.3.5 主动澄清并折回 spec）>

## 待确认不确定项
<`${TASK_DIR}/需求/不确定项.md` 余 K 条 [必答]，请回答 OR 接受默认假设——含 UX 决策必答类（v0.9.4）与 ⭐原始资料意图必答类（v0.10.1：给了 excel/公式/样本的需求，"照抄产物 vs 实现其逻辑"必须在这里拍板）>

## ⭐ 验收环境三要素核验（硬前置，v0.10.1 复盘 #6——逐项核验存在性，不是口头问问）
| 要素 | 核验方式 | 状态 |
|---|---|---|
| 可登录测试账号 | `.auto-dev/state/credentials.yaml` 有本环境条目（或 auth.json 已备）；密码非默认务必写明 | ✅/❌ |
| 可写验收 DB | 拓扑 datasource 可达可写；brownfield 真库克隆可行（对照 migration_watermark） | ✅/❌ |
| 外部依赖 key/网关 | 本次功能依赖的检索 key/网关/开关（env_gating）在验收环境非空 | ✅/❌ |
<任一 ❌ → 红字预标：「⛔ 需求 X、Y 届时只能判『无法验证』——请现在补齐，或明知接受再继续」；
 接受则把预标写进 不确定项.md + 风险登记.md，末尾 verifier 按「无法验证」处理——别等验收闸口才发现白跑一轮。
 账号/密码答案一律落 `.auto-dev/state/credentials.yaml`，禁止写进任何 docs 文件（v0.10 凭据红线）>

## 任务档位
- 模型档：<--mode 或上面的询问结果：quality / balanced⭐ / economy>
- 规模档：<--size 或复杂度闸建议>；任务类型：<greenfield / brownfield 探测结果>

## 是否继续？
- `继续`/`confirm`/`yes` → 注册表 status → `confirmed`（§0.5.7）→ §1.5 architect 切片（完成后**默认直接进 Run**，仅 [ARCH] 例外升级）
- `修改: <说明>` / `回答问题: <q>: <a>` → 折回 spec 后重新摘要
```

⚠️ **Never dispatch `@architect` or enter the Run phase before this confirm**（原"architect 完成后再 confirm 一次"已取消——例外走 §1.5b）。

### 1.5 Architecture design（confirm 之后运行；默认 auto-proceed）

Invoke the `@architect` agent（dispatch prompt 带 TASK_DIR 注入句式，§0.5）, producing:
- `${TASK_DIR}/计划/数据库设计（增量）.md`（delivery 时机械合并进真值层 `docs/01-设计/数据库全貌.md`）
- `docs/01-设计/API契约.yaml`（真值层，锁存量+追加；every endpoint must carry `x-auth/x-input-validation/x-rate-limit/x-state-machine`）
- `${TASK_DIR}/计划/阶段切片.md` (includes slicing + Phase Final integration regression; invoke the `context-budget` skill to compute the threshold)
- `${TASK_DIR}/计划/风险登记.md`
- `docs/01-设计/技术决策.md`（真值层，追加式；本轮新增条目带 `[TASK_ID]` 前缀）
- ⭐ `${TASK_DIR}/计划/Phase-N-context.md` (one per Phase, ≤ 50 lines of trimmed context; 对既有系统行为的技术假设标 `[RECON-VERIFY]`——实现段 recon 维度 11 用代码证据裁决，v0.10.1)
- ⭐ `${TASK_DIR}/计划/Phase-N-prompt.md` (one per Phase, dispatch prompt template)

### 1.5b ⭐ architect 例外升级闸（例外才升级，v0.10.1）

architect 返回后，检查其 completion marker 与 `${TASK_DIR}/需求/不确定项.md` 的 **`[必答][ARCH]`** 条目（三类例外：①交互形态/信息架构级 UX 决策 ②推翻/收窄需求假设 ③高风险面——钱/权限/数据模型/状态机；定义与"禁止自判惯例内"红线见 `agents/architect.md`「例外即升级」）：

- **0 条（常态）** → 不打扰用户，直接 §1.6 摘要通报 + 进 Run。
- **>0 条** → 用 `AskUserQuestion` **定向**问这几条（选项式，每题带推荐默认；一次最多 4 题）→ 答案折回 spec/契约/切片（只修受影响 Phase，必要时让 architect 修订）→ 清除对应 `[ARCH]` 条目 → 再进 Run。这是 escalation-on-exception，不是二次整案 confirm。
- （architect 对既有系统的技术假设——"后端是否校验"之类——**不在升级之列**：用户判不了；它标 `[RECON-VERIFY]` 交实现段 recon 维度 11 用代码证据裁决。）

### 1.6 Brief 摘要通报（告知，不再等待 confirm，v0.10.1）

architect 完成（且 §1.5b 无待决项）后，向用户**通报**技术方案摘要——这是告知不是闸，通报完直接进 Run（用户任何时候可打断）：

```markdown
# Brief 完成 — 进入 Run（需求层 confirm 已通过，无需再确认）

## 技术方案
<SCHEMA + API 概览>

## 阶段切片（共 N Phase / K waves）
<${TASK_DIR}/计划/阶段切片.md 摘要 + 依赖/文件归属矩阵（已自检：依赖无环、重叠均标 owner；漏标会在波次合并冲突时以 L1 现形）>

## [ARCH] 例外升级
<本轮 0 条 / 已定向澄清 M 条并折回>
```

（`/auto-dev:brief` 单独跑时到此为止不进 Run，等 `/auto-dev:run`。）

---

## Phase 2: RUN (run to completion without interruption)

⚠️ **From here on, when you hit an L1/L2 issue do not ask the user again; handle it per the `blocker-triage` skill**.

### 2.0 Run 互斥锁与排队（§0，v0.10 — first step for every size）

执行 `commands/run.md`「§0 Run 互斥锁与排队」（该节以 run.md 为单一真源）：`mkdir .auto-dev/run.lock` **原子抢锁**（写 `owner`=TASK_ID / `taskdir`=TASK_DIR / `heartbeat`，注册表 `.auto-dev/tasks.yaml` 该任务 status → running）；锁被占则写 `.auto-dev/queue/` 队列票轮询等待，锁释放且为队头时**自动接棒开跑，不再询问用户**；owner 心跳超 30 min 判僵死 → 提示用户 `/auto-dev:run --force` 接管。

- `/auto-dev:status` and the auto-commit hook rely on `run.lock` to judge whether a Run is in progress; delivery-manager releases it at the end（§D.8）。
- **Do this step for every size**（medium single-repo builds no worktree, but still takes the lock）。
- `TASK_ID` / `TASK_DIR` 来自 Brief §0.5 建档（注册表条目），**不再从 PRD 标题临时派生**；分支/worktree 一律用 `feat/<TASK_ID>`。

### 2.1 Worktree preparation (wave-aware)

Read the `waves:` block at the end of `${TASK_DIR}/计划/阶段切片.md` (architect §3.2) — it is the execution plan. `TASK_ID` comes from Brief §0.5 建档 (same identity as the §2.0 lock owner).

- **Multi-Phase plan** (some wave has ≥2 Phases) → **wave mode**: do **not** pre-create worktrees here; Run calls `@worktree-manager wave-setup` at the start of *each* wave (§2.2.0), because each wave branches off the integration tip the previous wave produced. The integration branch `feat/<TASK_ID>` is created by the first wave-setup.
- **Single-Phase / fully-linear plan** (every wave has 1 Phase) → still flows through the §2.2 wave loop as width-1 waves (serial); per-Phase worktrees still isolate each Phase. (Legacy single `setup` mode remains available for `--size medium`.)

### 2.2 Execute by waves (parallel within a wave, dependency-ordered merge) ⭐ v0.9

⚠️ **Lesson (v0.8 retro)**: Run used to loop Phases **serially** (`for … await agent()`) even though the architect's matrix proved most were independent — a 6-Phase brownfield batch then took ~2h wall-clock with hours of silence and a "one subagent grinding to the end" feel. Run now executes the architect's `waves:` plan: **independent Phases in a wave run concurrently in isolated worktrees**, then merge into the integration branch in dependency order before the next wave.

Iterate the `waves:` list. For each wave (skip the final `[PFinal]` wave — that is the §2.3 integration regression):

#### 2.2.0 Wave setup
Dispatch `@worktree-manager` in **wave-setup** mode with this wave's Phase IDs → one worktree per (Phase × repo) off the current integration tip; updates `.worktrees/manifest.json`. `touch .auto-dev/run.lock/heartbeat`（§0 心跳义务：每个波次开始时）。
Emit a progress line to the user (P1): `▶ Wave k/W 开始：并发 [P2, P3, P6]（n 个 worktree，off feat/<TASK_ID>）`.

#### 2.2.1 Dispatch the wave's Phases **concurrently** (single agent per Phase, end-to-end)

⭐ **Two orthogonal rules — do not confuse them**:
- **Within one Phase**: a *single* `@fullstack-implementer` does backend + frontend + unit tests end-to-end. The old "backend ‖ frontend ‖ unit-test = 3 parallel agents" split is **abolished** (cross-agent info loss → frontend/backend mismatch, UI drift). One feature, one agent.
- **Across the wave's Phases**: dispatch **all** of them **in a single message** so they run **in parallel** — they are *different* features, file-disjoint by construction (architect §3.2), so they cannot collide. A width-1 wave = one dispatch = serial (the correct fallback). **Never** serialize a width-N wave.

**As of 0.5.8 dispatch is templated**:

The main agent directly Reads the architect-produced `${TASK_DIR}/计划/Phase-N-prompt.md`, injects runtime variables, then passes the whole thing as the prompt to the `@fullstack-implementer` agent. **No more hand-writing a 200-line dispatch prompt each time**.

**Placeholder spec** (used by architect when writing Phase-N-prompt.md; injected by the main agent at dispatch):

| Placeholder | Meaning | Main agent inject source |
|---|---|---|
| `{{PHASE_NUM}}` | Current Phase number (1..N) | loop variable |
| `{{PHASE_NAME}}` | Phase name (Chinese) | extracted from `${TASK_DIR}/计划/阶段切片.md` |
| `{{LAST_COMMIT}}` | Last commit hash of the previous Phase backend | `git -C backend log -1 --format=%h` |
| `{{LAST_FRONT_COMMIT}}` | Last commit hash of the previous Phase frontend | `git -C front log -1 --format=%h` |
| `{{BLOCKER_COUNT}}` | Current unresolved BLOCKER count | `grep -c '^- \[ \]' ${TASK_DIR}/交付/阻塞登记.md` |
| `{{DUE_BLOCKERS}}` | List of BLOCKER IDs due this Phase | `awk` to extract entries marked "升级触发: PhaseN_start" |
| `{{BACKEND_WORKTREE}}` | Backend worktree path | `jq -r '.worktrees[]\|select(.repo=="backend").path' .worktrees/manifest.json` |
| `{{FRONT_WORKTREE}}` | Frontend worktree path | same as above, repo="front" |

**Dispatch implementation sketch**:

```bash
PROMPT=$(cat "${TASK_DIR}/计划/Phase-${N}-prompt.md")

# worktree 路径来自 worktree-manager 产出的 manifest。
# wave 模式：按 *本 Phase* 选 (phase×repo) worktree；single 模式回退到 repo 级（无 phase 键）。
BACKEND_WT=$(jq -r --arg ph "P${N}" '.worktrees[]|select((.phase==$ph or .phase==null) and .repo=="backend").path' .worktrees/manifest.json 2>/dev/null | head -1)
FRONT_WT=$(jq -r --arg ph "P${N}" '.worktrees[]|select((.phase==$ph or .phase==null) and .repo=="front").path' .worktrees/manifest.json 2>/dev/null | head -1)

# PHASE_NAME / DUE_BLOCKERS 从源文件真正提取；提取不到用可见占位（? / 无），绝不静默空注入
PHASE_NAME=$(grep -E "^#+[[:space:]]*Phase[[:space:]]*${N}([[:space:]:]|$)" "${TASK_DIR}/计划/阶段切片.md" 2>/dev/null | head -1 | sed -E "s/^#+[[:space:]]*Phase[[:space:]]*[0-9]+[[:space:]:]*//")
PHASE_NAME=${PHASE_NAME:-?}
DUE_BLOCKERS=$(grep -E "升级触发.*Phase[[:space:]]*${N}([_[:space:]]|$)" "${TASK_DIR}/交付/阻塞登记.md" 2>/dev/null | grep -oE "B-[0-9]+" | tr '\n' ' ' | sed 's/ $//')
DUE_BLOCKERS=${DUE_BLOCKERS:-无}

# inject 全部 8 个标准占位符——architect写 Phase-N-prompt.md 时只允许用这 8 个，
# 漏 inject 任何一个都会让模板里的 {{...}} 原样漏进发给 agent 的 prompt
PROMPT="${PROMPT//\{\{PHASE_NUM\}\}/${N}}"
PROMPT="${PROMPT//\{\{PHASE_NAME\}\}/${PHASE_NAME}}"
PROMPT="${PROMPT//\{\{LAST_COMMIT\}\}/$(git -C backend log -1 --format=%h)}"
PROMPT="${PROMPT//\{\{LAST_FRONT_COMMIT\}\}/$(git -C front log -1 --format=%h)}"
PROMPT="${PROMPT//\{\{BLOCKER_COUNT\}\}/$(grep -c '^- \[ \]' "${TASK_DIR}/交付/阻塞登记.md" 2>/dev/null || echo 0)}"
PROMPT="${PROMPT//\{\{DUE_BLOCKERS\}\}/${DUE_BLOCKERS}}"
PROMPT="${PROMPT//\{\{BACKEND_WORKTREE\}\}/${BACKEND_WT}}"
PROMPT="${PROMPT//\{\{FRONT_WORKTREE\}\}/${FRONT_WT}}"
@fullstack-implementer agent ← 把 PROMPT 整段传过去
```

⚠️ When architect writes the template, **do not write free text like "the previous Phase commit is roughly abc123"**; must use the `{{LAST_COMMIT}}` placeholder.

Inside the agent the following order is mandatory (see `agents/fullstack-implementer.md`):
1. **Step -1 pre-check** (mandatory as of 0.5.8):
   - Read `${TASK_DIR}/计划/Phase-N-context.md` (≤ 1500 tokens of trimmed context, **do not read the whole set**)
   - Sanity check of the previous Phase's output
   - BLOCKER self-check lint
2. **Step 0 recon**: includes static analysis of the prototype HTML (grep grip / sortable / delete buttons and other implicit interactions)
3. **Step 1 backend**: migration + Entity + Service + Controller + **OpenAPI x-auth/x-input-validation/x-rate-limit/x-state-machine auto-landed** as `@RequiresOwner` / sanitize / rate-limit annotations + unit tests
4. **Step 2 frontend**: strictly implement elements + interactions per `${TASK_DIR}/需求/原型功能清单.yaml`
5. **Step 2.4 visual-verify** (not skippable, a sub-step of fullstack-implementer Step 2): invoke the `auto-dev:visual-verify` skill
   - **0.5.8 hard condition**: prototype feature list elements + interactions must be 100% implemented; missing one forbids commit
   - Soft condition: LLM visual alignment ≥ 80%
6. **Step 3 integration**: preview / playwright runs 1 main journey of this Phase (**does not run cross-Phase integration**)

#### 2.2.2 Defect fix (if there are failures)

- Invoke the `@debugger` agent to locate the root cause + give the minimal fix
- After fixing, rerun tests
- **At most 3 rounds**; exceeding that **mark L1** (not L0!), write to `${TASK_DIR}/交付/阻塞登记.md`, mark this Phase's feature block as "incomplete", **continue to the next Phase**

⚠️ **L0 vs L1 distinction** (must follow the `auto-dev:blocker-triage` skill definition):
- **L0** = fatal blocker (environment blown up / dependency won't install / compiler not found) → **must stop and ask the user**
- **L1** = important but bypassable (test failure / field decision unclear / third-party key missing) → **do not stop**, write to the list + continue

Debugging failing 3 rounds counts as **L1** (the user can see this entry in the delivery report and intervene manually), not L0.

#### 2.2.2b Completion gate (done-check, v0.6 S1 — runs per Phase)

As each Phase's fullstack-implementer returns, dispatch `@done-check` for **that Phase** (do not trust self-report; run its `done_criteria` commands to produce pass/fail). It runs **inside that Phase's worktree** and uses the in-worktree self-test (`mvn -o test` / `pnpm build` / `vue-tsc`) — **not** `mvn install`, which is deferred to the wave merge (§2.2.4). ⭐ **File-scope baseline (v0.9.3 #5)**: done-check diffs the Phase against its **off-vertex** (merge-base of the integration branch and the Phase branch, both from `.worktrees/manifest.json`), **never `develop`/`main`** — in wave mode a later-wave Phase branches off a tip that already contains earlier waves' files, so a `develop` baseline would flag those as false out-of-scope hits.
- **PASS** → the Phase is **mergeable** (§2.2.4)，且 `touch .auto-dev/run.lock/heartbeat`（§0 心跳义务：每个 Phase done-check 通过后）. Emit P1 progress: `  ✓ P3 done-check PASS · 2 files · feat/<TASK_ID>-P3 abc123`.
- **FAIL** → hand failing entries to `@debugger` → rerun. **Circuit breaker: 3 rounds**; still FAIL → mark **L1**, write to the blocker register (`${TASK_DIR}/交付/阻塞登记.md`), mark this block "incomplete", **do not merge this Phase** (its branch stays for manual handling), continue.

done-check only verifies the objective checklist; depth correctness belongs to E2E / security audit / tidy / verifier.

#### 2.2.4 Merge the wave into the integration branch (dependency order)

Once the wave's Phases have each passed done-check, merge each **PASSed** Phase (in the owner/dependency order from the §3.1 matrix) into `feat/<TASK_ID>`, per repo it touched:

```bash
git -C <repo> checkout "feat/${TASK_ID}"
git -C <repo> merge --no-ff "feat/${TASK_ID}-P${N}" -m "merge(P${N}): <phase name>"
```

- **Conflict** → same-wave Phases were supposed to be file-disjoint, so a conflict means the architect's matrix missed an overlap: `git merge --abort`, write an **L1 BLOCKER** ("matrix overlap missed: P{a}/P{b} on <file>"), keep the Phase branch for manual handling, continue. (Free validation of the matrix.)
- A Phase still **FAIL** after 3 debug rounds → do **not** merge it; mark its feature "incomplete" in 阻塞登记.md.
- **Deferred shared build**: after the wave's merges, on the integration branch run the shared backend build once — `mvn -q clean install -pl <module> -am` — and restart the app if a later wave / the regression needs it. This is the `install` the per-Phase agents deliberately skipped (avoids parallel `~/.m2` corruption).

Emit P1 progress: `◀ Wave k 合并完成：p/q Phases → feat/<TASK_ID>（install ✅）`.

#### 2.2.5 BLOCKER lint before the next wave

```bash
grep -B 1 -A 5 "升级触发" "${TASK_DIR}/交付/阻塞登记.md"
```

Each due BLOCKER must be evaluated before starting the next wave.

#### 2.2.6 ⛳ Pattern A 切点（`--until impl`）

This is the seam for glm-run's「实现 GLM / 收尾 Opus」. If Run was invoked with `--until impl` (mainly for Pattern A glm-run), **stop here — after all waves merged into `feat/<TASK_ID>`**: `echo "feat/$TASK_ID" > .auto-dev/tasks/$TASK_ID/IMPL-DONE`, **keep the lock `.auto-dev/run.lock`（不释放——accept 是同一任务的续段）**, **skip §2.29–§2.5**, and tell the user to switch to an **Opus session** and run `/auto-dev:accept` — which runs §2.29–§2.5 (tidy + e2e + security + 验收闭环 + delivery) on the integration branch. Without `--until impl`, continue to §2.29 in the same session. （收尾要回 Opus 是因为 verifier/e2e/security 最吃判断+多模态，GLM 弱——见「GLM 实现会话」。）

### 2.29 Tidy pass (code-tidy, v0.6 S1.3)

After all business Phases complete and before E2E, invoke the `auto-dev:code-tidy` skill: only safe cleanups of reuse / simplification / abstraction (**does not hunt bugs** — that belongs to E2E / security audit); after applying, rerun the affected build + unit tests. Under Pattern A best run in the Opus verify session (reviewing GLM output).

### 2.3 ⭐ Integration regression (**must run at end of Run, new position as of 0.5.8**)

⚠️ **Historical lesson**: v0.5.7 put E2E inside a Phase and the main agent skipped it; "submit-finalize doesn't work" only surfaced during the demo.

After all waves are merged into the integration branch `feat/<TASK_ID>`, **must** invoke the `@e2e-engineer` agent (running against that integration branch) to run the 5-category integration regression:

| Category | Content |
|---|---|
| 1 | Full user-journey Playwright (cross-Phase end to end) |
| 2 | Cross-Phase interface contract comparison (after Phase N changes, does Phase M still work?) |
| 3 | Flyway round-trip (V001..V00N fully applied to an empty DB + schema compared against the design doc) |
| 4 | Mock state-machine integrity test (cover all legal + illegal transitions) |
| 5 | State-machine coverage (run all legal values of business state fields) |

**Hard gate**: pass rate ≥ 95% + state-machine coverage ≥ 80% to enter 2.4 security audit. Otherwise:
- Write the failure list as an L1 BLOCKER
- Invoke `@debugger` to fix
- Rerun the regression
- At most 3 rounds

### 2.4 Security audit

After all Phases + integration regression pass, invoke the `@security-auditor` agent.

If the audit finds Critical/High:
- Invoke `@debugger` to fix
- Re-audit once
- If Critical remains, write to `${TASK_DIR}/交付/阻塞登记.md` marking L0 + highlight in the final report

⭐ **As of 0.5.8: architect declared the 4 OpenAPI security extensions x-auth/x-input-validation/x-rate-limit/x-state-machine in the Brief phase, and fullstack-implementer auto-lands them**. This Phase should no longer find P0/P1 level issues (if any, treat it as a process defect and write it into the next retrospective).

### 2.45 Acceptance gate — main-agent-judged closed loop (验收闭环, v0.9) ⭐

This is the **terminal gate**: the main agent does not declare the task done until acceptance passes. It closes the loop across the three acceptance lenses that already exist — **the main agent is the judge**, the sub-agents only produce evidence:

| Lens (你说的"验收") | Agent | Pass bar |
|---|---|---|
| 测试用例 / 流程验收 | `@e2e-engineer` (§2.3) | pass rate ≥ 95% + state-machine coverage ≥ 80%（Type3 brownfield 须打**真库克隆**、报告须标**真实行为 vs 仅结构**）|
| 安全 | `@security-auditor` (§2.4) | no remaining Critical |
| 需求验收 · 产品经理/用户视角（黑盒）| `@verifier` | **0 未达标 且 0 无法验证**（对着需求把产品跑起来，核验**真实行为**：持久化类回真库查行、抽取/LLM 类喂真实输入断言产出——不接受"接口通/元素在"当通过）|

> ⭐ **算法/公式/数值类需求（v0.10.1 可选手法）**：数值正确性是硬需求时，主 agent 可**并行派多路独立复核**（各自从需求重推预期值 + 真跑边界用例，互为对抗）——v0.10.1 复盘：6 路并行独立复核 6 种价格算法 0 漏，还识别出截零边界的设计一致性。

⚠️ verifier truth source = requirement + running app, NOT the (possibly stale) prototype (brownfield 裁决顺序：新需求 > 当前 app 现状 > 老原型). It does NOT re-review code; it catches what write+review structurally can't (需求理解偏差 / UI 还原 / 连带回归). Verdicts per criterion → `${TASK_DIR}/交付/验收报告.md`. ⭐ **v0.9.3 假绿教训**：结构性通过（接口 200/元素在/空库迁移过）**不算验收通过**；跑不出真实行为的（环境受限/仅结构）判「无法验证」，与「未达标」一样**挡交付**——绝不把"跑不出错"当通过发车。(`--size small` passthrough doesn't dispatch these — it bakes the same bars into the `/goal` condition instead.)

#### The loop (the main agent runs this — it is what "做好测试和验收，没问题才能结束，不行就得继续" means)

1. Collect the three lenses' verdicts.
2. **All pass** (e2e ≥95% · 0 Critical · **0 未达标 · 0 无法验证**) → proceed to delivery (§2.5).
3. **Any fail (未达标)** → for *each* failing item dispatch `@debugger` / `@fullstack-implementer` to fix (on the integration branch) → **re-run only the failed lens** → re-judge. This loops **autonomously — it does NOT ask the user** (consistent with "Run never disturbs the user mid-flow").
4. **无法验证 (环境受限 / 仅结构核验)** → **not a pass**: if it's verifiable in another env (gateway/creds elsewhere) arrange the补验 / switch env; if truly not testable locally, escalate to the user (缺 X 无法验证 Y) — never treat "跑不出错" as green (this is exactly the v0.9.3 假绿 root cause).
5. **存在疑问** (acceptance standard missing/ambiguous, or 原型 vs 现状 conflict) → not a code bug: write to `${TASK_DIR}/需求/不确定项.md` ([必答]) and surface it — a genuine question only the user can answer.
6. **Circuit-breaker — escalate, do NOT silently ship**: if an item is still 未达标/无法验证 after **3 fix→re-verify rounds**, it is genuinely stuck → **stop and surface it to the user** (what's 未达标/无法验证 + 复现 + what was tried), and do **not** auto-declare success.

> ⭐ **Why this is a hard gate, unlike per-Phase L1s**: during Phase execution an L1 logs-and-continues (don't stall the whole run for one field decision). The *terminal* acceptance is different — the product is judged against the requirement as a whole; the main agent must reach 0 未达标 (by looping) or escalate. **It never ships a known 未达标 labelled "完成".** (This replaces v0.8's "keep L1, continue to delivery".)
>
> verifier / e2e / security are to acceptance what done-check is to the per-Phase checklist: independent **evidence producers**. The **main agent** is the judge that closes the loop.

### 2.5 Delivery wrap-up

Invoke the `@delivery-manager` agent, passing in:
- `--auto-push` / `--auto-pr` arguments (if user-specified)

收尾成功后由 delivery-manager 释放锁（`rm -rf .auto-dev/run.lock`，其 §D.8）+ 注册表 status → delivered。

---

## Done

The task is "done" only when the §2.45 acceptance loop **passed** (e2e ≥95% · 0 Critical · **0 未达标 · 0 无法验证**). Then present the delivery-manager's final report in full:

```
🎉 全流程完成 — 验收通过（e2e ≥95% · 0 Critical · 0 未达标 · 0 无法验证，均为真实行为核验）
```

If acceptance **escalated** (an item stuck after 3 rounds, 无法验证 locally, or 存在疑问), do **NOT** report success — surface what needs the user instead:

```
⛔ 验收未通过 / 待你拍板 — 未交付
   未达标(卡住): <列表>  ｜  无法验证(环境受限): <列表>  ｜  存在疑问: <列表>
   详见 ${TASK_DIR}/交付/验收报告.md + ${TASK_DIR}/需求/不确定项.md
```

If there are L0 BLOCKERS, also highlight them explicitly (详见 `${TASK_DIR}/交付/交付报告.md`).
