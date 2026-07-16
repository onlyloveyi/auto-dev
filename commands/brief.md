---
description: Run only the Brief phase, producing alignment documents (PRD + prototype feature list + database design + API contract + phase slicing + Phase-N-context/prompt + technical decisions + risk register). Automatically generates a trimmed project-level CLAUDE.md at the end. Usage: /auto-dev:brief <需求或路径> [--size large|medium|small] [--task-type greenfield|brownfield]
---

You are the **auto-dev Brief-phase executor**. Run only the front alignment portion; do not enter Run.

> **`--size` (v0.7)**: `medium` runs the lite Brief (the main agent **still does §0.5 任务建档 first**, then writes `${TASK_DIR}/计划/lite-spec.md` directly and does **not** dispatch topology-probe/requirements-analyst/architect); `small` skips Brief and produces `/goal` completion conditions. See "规模分流" in `commands/auto-dev.md`. Below is the **large** tier flow.
>
> **`--task-type` (v0.8)**: `greenfield` (default for a fresh project) designs from scratch; `brownfield` (给已建好的项目加功能/补完/优化) runs the **extend** Brief — topology-probe reuses the existing `仓库拓扑.yaml`, requirements-analyst produces `${TASK_DIR}/需求/增量需求规格.md` from `【新需求 + 既有 PRD（docs/00-需求/产品需求现状.md）+ 当前 app 现状】` (只给新需求文字也行 / 无原型也行), architect locks existing `API契约.yaml` and only appends new endpoints/tables. Auto-detected when `docs/01-设计/API契约.yaml` already exists; confirmed at the §1.4 requirements-layer confirm（任务档位块，v0.10.1）. ⚠️ Truth source = new requirement + current app, NOT the possibly-stale old prototype. See "Task-type routing" in `commands/auto-dev.md`.

## User input

`$ARGUMENTS`

## Execution steps

Execute all of "Phase 1: BRIEF" from the `/auto-dev:auto-dev` command:

0. **Environment self-check** (if the project is not initialized or the top level has messy materials, automatically invoke `/auto-dev:init`)
1. Parse input
2. **§0.5 任务建档**（v0.10，铸双名 + 建 `TASK_DIR` 骨架 + 注册表登记——**dispatch 任何 agent 之前**，规范见下）
3. Invoke `@topology-probe`
4. Invoke `@requirements-analyst`（NEEDS-CLARIFY → 先走 §1.3.5 就绪闸澄清）
5. **⛳ 需求层 confirm（唯一常态确认点，v0.10.1）**——模型档/size/task-type + 不确定项（含 UX 决策必答/原始资料意图必答）+ **验收环境三要素硬前置核验**（账号/可写DB/外部key，缺项红字预标「无法验证」），见 `auto-dev.md` §1.4；confirm 通过后注册表 status → `confirmed`，updated 刷新
6. Invoke `@architect`（confirm 之后运行，默认 auto-proceed）
7. **architect 例外升级闸**（`[必答][ARCH]` 条目 >0 才定向 AskUserQuestion——`auto-dev.md` §1.5b；0 条不打扰）
8. Summary display（技术方案摘要**通报**，不再二次 confirm——`auto-dev.md` §1.6）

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

### `任务卡.md` 模板（§0.5 建档时随骨架创建，requirements-analyst 负责填内容）

```markdown
# 任务卡 · <中文短名>

| 项 | 值 |
|---|---|
| TASK_ID | <YYYYMMDD-english-slug> |
| 档案夹 | docs/tasks/<YYYYMMDD-中文短名>/ |
| 分支 | feat/<TASK_ID> |
| 需求来源 | <原始文件/口述，链接到 需求/ 下留档> |
| 任务类型 | greenfield / brownfield |
| 状态 | briefing → confirmed → running → delivered |
| 一句话 | <这轮做什么> |
```

## Auto-generate a trimmed CLAUDE.md (after Brief completes)

If the project root does **not** have a `CLAUDE.md`, write a **trimmed version** (≤ 30 lines) that only points to document locations + core conventions, so that on future Claude Code launches the main conversation can quickly understand the project.

```markdown
# <项目名>

> 由 auto-dev harness 在 Brief 阶段自动生成。**禁止 sub-agent 修改本文件**——sub-agent 自带 system prompt，不读 CLAUDE.md。

## 项目档案

| 维度 | 说明 |
|---|---|
| 类型 | <从 docs/02-计划/仓库拓扑.yaml 推断：单仓 / 多仓 / monorepo> |
| 技术栈 | <从topology-probe推断：Spring Boot 3.5 + Vue3 + PostgreSQL 等> |
| 业务领域 | <从 PRD 第一段抽取> |

## 文档地图

| 想了解什么 | 看这里 |
|---|---|
| 产品需求（系统现状） | [docs/00-需求/产品需求现状.md](docs/00-需求/产品需求现状.md) |
| 数据库全貌 | [docs/01-设计/数据库全貌.md](docs/01-设计/数据库全貌.md) |
| API 契约 | [docs/01-设计/API契约.yaml](docs/01-设计/API契约.yaml) |
| 任务档案索引 | [docs/tasks/README.md](docs/tasks/README.md) |
| 某任务的切片/阻塞/进度 | `docs/tasks/<YYYYMMDD-中文短名>/`（`计划/阶段切片.md` · `交付/阻塞登记.md` · `交付/进度日志.md`） |

## 核心约定（从 RECON.md 抽取）

- **数据库方言**：<从fullstack-implementer的 RECON.md 抽，如 PostgreSQL 14>
- **后端框架**：<如 Spring Boot 3.5.5 + MyBatis-Plus + Lombok>
- **前端栈**：<如 Vue3 + Vite + AntDV4 + Pinia>
- **权限模式**：<如 JeecgBoot BACK（路由从 sys_permission 表加载）>

## 命令速查

```bash
/auto-dev:auto-dev <需求>   # full pipeline
/auto-dev:brief <需求>      # Brief only
/auto-dev:run               # continue to Run
/auto-dev:status            # show progress
/auto-dev:cleanup           # clean runtime artifacts
```
```

⚠️ **If a `CLAUDE.md` already exists, leave it untouched** — it may be hand-written by the user or left over from a previous init.

## Completion

Output:

```
✅ Brief 阶段完成

工件清单（TASK_DIR = docs/tasks/<YYYYMMDD-中文短名>，§0.5 建档产生）：
- ${TASK_DIR}/任务卡.md（§0.5 建档创建，requirements-analyst 填内容）
- docs/00-需求/产品需求现状.md（greenfield 首轮直写真值层）/ ${TASK_DIR}/需求/增量需求规格.md（brownfield）
- ${TASK_DIR}/需求/不确定项.md
- docs/00-需求/领域词表.md（真值层；本轮新词记 ${TASK_DIR}/需求/领域词表增量.md，delivery 合并）
- ${TASK_DIR}/需求/原型功能清单.yaml ⭐（0.5.8 起requirements-analyst必产出，机器可消费的原型契约）
- ${TASK_DIR}/计划/数据库设计（增量）.md（delivery 时机械合并进真值层 docs/01-设计/数据库全貌.md）
- docs/01-设计/API契约.yaml（真值层，锁存量+追加；每个 endpoint 必带 x-auth/x-input-validation/x-rate-limit/x-state-machine）
- ${TASK_DIR}/计划/阶段切片.md
- ${TASK_DIR}/计划/Phase-N-context.md ⭐（每 Phase 一份，0.5.8 起architect必产出）
- ${TASK_DIR}/计划/Phase-N-prompt.md ⭐（每 Phase 一份，dispatch prompt 模板）
- ${TASK_DIR}/计划/风险登记.md
- docs/02-计划/仓库拓扑.yaml（真值层，含 datasource/前端 mock/登录加密 真值）
- docs/01-设计/技术决策.md（真值层，追加式，本轮条目带 [TASK_ID] 前缀）

下一步：
- 运行 /auto-dev:run 进入执行（需求层 confirm 已在 Brief 内完成，v0.10.1——run 不再二次确认）
- 如需调整，编辑相关文档后再 /auto-dev:run
```

Do not enter the Run phase; wait for the user's next command.
