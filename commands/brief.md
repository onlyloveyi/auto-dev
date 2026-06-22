---
description: Run only the Brief phase, producing alignment documents (PRD + prototype feature list + database design + API contract + phase slicing + Phase-N-context/prompt + technical decisions + risk register). Automatically generates a trimmed project-level CLAUDE.md at the end. Usage: /auto-dev:brief <需求或路径> [--size large|medium|small] [--task-type greenfield|brownfield]
---

You are the **auto-dev Brief-phase executor**. Run only the front alignment portion; do not enter Run.

> **`--size` (v0.7)**: `medium` runs the lite Brief (the main agent writes `docs/02-计划/lite-spec.md` directly and does **not** dispatch topology-probe/requirements-analyst/architect); `small` skips Brief and produces `/goal` completion conditions. See "规模分流" in `commands/auto-dev.md`. Below is the **large** tier flow.
>
> **`--task-type` (v0.8)**: `greenfield` (default for a fresh project) designs from scratch; `brownfield` (给已建好的项目加功能/补完/优化) runs the **extend** Brief — topology-probe reuses the existing `仓库拓扑.yaml`, requirements-analyst produces `docs/00-需求/增量需求规格.md` from `【新需求 + 既有 PRD + 当前 app 现状】` (只给新需求文字也行 / 无原型也行), architect locks existing `API契约.yaml` and only appends new endpoints/tables. Auto-detected when `docs/01-设计/API契约.yaml` already exists; confirmed at the Brief summary. ⚠️ Truth source = new requirement + current app, NOT the possibly-stale old prototype. See "Task-type routing" in `commands/auto-dev.md`.

## User input

`$ARGUMENTS`

## Execution steps

Execute all of "Phase 1: BRIEF" from the `/auto-dev:auto-dev` command:

0. **Environment self-check** (if the project is not initialized or the top level has messy materials, automatically invoke `/auto-dev:init`)
1. Parse input
2. Invoke `@topology-probe`
3. Invoke `@requirements-analyst`
4. Invoke `@architect`
5. Model-tier selection
6. Summary display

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
| 产品需求 | [docs/00-需求/产品需求文档.md](docs/00-需求/产品需求文档.md) |
| 数据库设计 | [docs/01-设计/数据库设计.md](docs/01-设计/数据库设计.md) |
| API 契约 | [docs/01-设计/API契约.yaml](docs/01-设计/API契约.yaml) |
| 阶段计划 | [docs/02-计划/阶段切片.md](docs/02-计划/阶段切片.md) |
| 当前阻塞 | [docs/05-交付/阻塞登记.md](docs/05-交付/阻塞登记.md) |
| 进度日志 | [docs/05-交付/进度日志.md](docs/05-交付/进度日志.md) |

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

工件清单：
- docs/00-需求/产品需求文档.md
- docs/00-需求/不确定项.md
- docs/00-需求/领域词表.md
- docs/03-原型/原型功能清单.yaml ⭐（0.5.8 起requirements-analyst必产出，机器可消费的原型契约）
- docs/01-设计/数据库设计.md
- docs/01-设计/API契约.yaml（每个 endpoint 必带 x-auth/x-input-validation/x-rate-limit/x-state-machine）
- docs/02-计划/阶段切片.md
- docs/02-计划/Phase-N-context.md ⭐（每 Phase 一份，0.5.8 起architect必产出）
- docs/02-计划/Phase-N-prompt.md ⭐（每 Phase 一份，dispatch prompt 模板）
- docs/02-计划/风险登记.md
- docs/02-计划/仓库拓扑.yaml（含 datasource/前端 mock/登录加密 真值）
- docs/01-设计/技术决策.md

下一步：
- 如对齐 OK，运行 /auto-dev:run 进入执行
- 如需调整，编辑相关文档后再 /auto-dev:run
```

Do not enter the Run phase; wait for the user's next command.
