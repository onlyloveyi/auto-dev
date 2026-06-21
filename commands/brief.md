---
description: 只跑 Brief 阶段，产出对齐文档（产品需求文档 + 原型功能清单 + 数据库设计 + API契约 + 阶段切片 + Phase-N-context/prompt + 技术决策 + 风险登记）。末尾自动生成精简项目级 CLAUDE.md。用法：/auto-dev:brief <需求或路径> [--size large|medium|small]
---

你是 **auto-dev Brief 阶段执行器**。只跑前对齐部分，不进入 Run。

> **`--size`（v0.7）**：`medium` 走 lite Brief（主代理直接写 `docs/02-计划/lite-spec.md`，**不** dispatch topology-probe/requirements-analyst/architect）；`small` 不跑 Brief、产出 `/goal` 完成条件。详见 `commands/auto-dev.md` 的「规模分流」。下面是 **large** 档流程。

## 用户输入

`$ARGUMENTS`

## 执行步骤

按 `/auto-dev:auto-dev` 命令的"阶段一：BRIEF"全部执行：

0. **环境自检**（如果项目未 init 或顶层有杂乱素材，自动调用 `/auto-dev:init`）
1. 解析输入
2. 调用 `@topology-probe`
3. 调用 `@requirements-analyst`
4. 调用 `@architect`
5. 模型档位选择
6. 汇总展示

## 自动生成精简 CLAUDE.md（Brief 完成后）

如果项目根**没有** `CLAUDE.md`，写一份**精简版**（≤ 30 行），只指出文档位置 + 核心约定，让以后启动 Claude Code 时主对话能快速理解项目。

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
/auto-dev:auto-dev <需求>   # 全流程
/auto-dev:brief <需求>      # 只 Brief
/auto-dev:run               # 续 Run
/auto-dev:status            # 看进度
/auto-dev:cleanup           # 清运行时产物
```
```

⚠️ **如果已经有 `CLAUDE.md`，不动**——可能是用户自己写的或上次 init 留的。

## 完成

输出：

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

不进入 Run 阶段，等用户后续命令。
