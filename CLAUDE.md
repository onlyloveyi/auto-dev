# auto-dev 全自动开发 harness

> 用于把"需求文档 + 原型图"自动跑成"可交付代码 + 测试 + 安全审计 + PR"的一站式编排工程。

## 核心理念

**两段式执行，前对齐后不打扰：**

```
Brief 阶段（人参与）→ 你确认 → Run 阶段（无打扰一口气跑完）→ 终态汇报
```

- **Brief**：拓扑探测、需求理解、技术方案、阶段切片、模型档位选择 — 一次性对齐
- **Run**：多 agent 并行（worktree 隔离）按计划执行，遇到 L1/L2 问题不停（写 BLOCKERS/DECISIONS 继续），只有 L0 致命才停
- **终态**：交付经理汇总报告，含 commit 列表、测试报告链接、待跟进清单

## 入口命令

| 命令 | 用途 |
|---|---|
| `/auto-dev:init` | 项目初始化（建目录、配模板、探测 repo） |
| `/auto-dev:auto-dev <需求或文档路径>` | 端到端跑完 Brief→Run→交付 |
| `/auto-dev:brief <需求或文档路径>` | 只跑 Brief，产出对齐文档 |
| `/auto-dev:run` | 已 Brief 完，单独执行 Run |
| `/auto-dev:status` | 看当前进度（阶段、worktree、blockers、commits） |
| `/auto-dev:cleanup` | 清理临时产物（worktree、日志），保留代码和文档 |

## 架构总览

```
主代理 (Opus 4.7 1M)
  │
  ├─ Brief 阶段（串行）
  │    ├─ 需求分析师  (Opus)  ← 读 PRD/原型图，输出理解+不确定项
  │    ├─ 拓扑探测    (Haiku) ← 扫描 repo 结构
  │    ├─ 架构师      (Opus)  ← 数据库+API设计+阶段切片
  │    └─ 等用户确认 ✋
  │
  └─ Run 阶段（并行 dispatch）
       │
       ├─ 工作树管理  (Haiku) ← 建 worktree
       │
       ├─ ┌─ 后端实现  (Sonnet) ─┐
       │  ├─ 前端实现  (Sonnet) ─┤  并行
       │  └─ 单测工程师 (Sonnet) ─┘
       │
       ├─ E2E工程师   (Sonnet)  ← 等所有实现完成
       │
       ├─ 调试工程师    (Opus)    ← 测试失败回流
       │
       ├─ 安全审计员  (Opus)    ← 全代码扫一遍
       │
       └─ 交付经理    (Haiku)   ← 汇总+commit+(可选)PR
```

## 项目目录约定

每个使用 harness 的项目根目录应有：

```
<项目根>/
├── docs/02-计划/仓库拓扑.yaml              # 多仓声明（从 templates/ 复制）
├── docs/
│   ├── spec/               # PRD、需求文档
│   └── prototypes/         # 原型图（PNG/Figma 导出 JSON）
├── shared/
│   └── openapi.yaml        # 跨仓 API 契约
├── .worktrees/             # Run 阶段自动建（自动清理）
├── docs/05-交付/进度日志.md            # 进度追踪（hook 自动写）
├── docs/05-交付/阻塞登记.md             # L1 阻塞项（Run 阶段自动写）
├── docs/05-交付/实施决策.md            # L2 默认决策（Run 阶段自动写）
└── .auto-dev/artifacts/
    ├── unit/               # 单测报告+覆盖率
    └── e2e/                # Playwright trace+截图+视频
```

## Agent 调用方式 — 4 种用法

### ① 显式调用单个 agent
```
让 ecc:planner 帮我做规划
```
→ 主代理用 Agent 工具派给 planner，等结果返回。

### ② 自动分派
```
这段代码安全吗？
```
→ 主代理读所有 agent 的 description，自动选 security-reviewer。

### ③ ⭐ 并行 dispatch（关键技术点）
```
请同时让 后端实现 跑 A，前端实现 跑 B，单测工程师 跑 C
```
→ 主代理在**一个 message 里**发 3 个 Agent tool call → 3 个独立 session 同时跑。

**判断标准**：任务之间无依赖才能并行。我们的 Run 阶段后端/前端/单测就是天然并行。

### ④ command 内编排
```
/auto-dev:run
```
→ command 文本里写"调度 @后端实现 @前端实现 并行" → 主代理执行 command 时按指令派。

## 阻塞分级（Run 阶段不打扰你的关键）

| 等级 | 例子 | 处理 |
|---|---|---|
| **L0 致命** | 环境炸了、依赖装不上、编译器找不到 | 必须停下来问用户 |
| **L1 重要** | API key 缺失、字段类型决策、第三方库选型 | **不停** → 用 mock/默认假设继续 → 写 `docs/05-交付/阻塞登记.md` |
| **L2 一般** | UI 库选型、命名风格 | **不停** → 选默认（沿用项目约定）→ 写 `docs/05-交付/实施决策.md` |

## 模型路由（三档预设）

| 模式 | 路由策略 | 估算成本 |
|---|---|---|
| `quality` | 全 Opus | 100% 基线 |
| `balanced` ⭐默认 | 决策点 Opus，实现 Sonnet，杂事 Haiku | ~30% |
| `economy` | 决策点 Sonnet，其他 Haiku | ~10% |

详见 `templates/model-tiers.yaml`。

## 上下文切片阈值

按当前模型动态判断（留 30% 余量给输出）：

| 模型 | 总窗口 | 切片阈值 |
|---|---|---|
| Opus 4.7 (1M) | 1,000,000 | ~700K |
| Opus 4.7 / Sonnet 4.6 | 200,000 | ~140K |
| Haiku 4.5 | 200,000 | ~140K |

详见 `skills/上下文预算/SKILL.md`。

## Git 自动化策略

| 操作 | 默认 | 说明 |
|---|---|---|
| 建分支 `feat/<task>` | ✅ 自动 | Run 阶段开始时 |
| `git add` + `git commit` | ✅ 自动 | 每个子阶段完成后，conventional commit |
| `git push` | ❌ 需授权 | Brief 阶段勾 `--auto-push` 才开 |
| `gh pr create` | ❌ 需授权 | 同上 |
| `gh pr merge` | ❌ **永远不自动** | 必须人工 |

## 多仓 + worktree

`docs/02-计划/仓库拓扑.yaml` 声明所有相关 repo（前端/后端/AI 各自独立 git）。Run 阶段为每个 repo 建 worktree 并行 dispatch，OpenAPI 契约协调跨仓接口对齐。

详见 `skills/多仓协同/SKILL.md`。
