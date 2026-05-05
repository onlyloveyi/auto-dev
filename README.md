# auto-dev

> 全自动开发 harness — 需求文档 + 原型图 → 可交付代码 + 测试 + 安全审计 + PR

## 安装

CLI 方式（推荐）：

```bash
claude plugin marketplace add ~/.claude/plugins/local/auto-dev
claude plugin install auto-dev@auto-dev
```

或在 Claude Code 会话里：

```
/plugin marketplace add ~/.claude/plugins/local/auto-dev
/plugin install auto-dev@auto-dev
```

## 快速开始

```bash
# 1. 进入你的项目根目录
cd /path/to/your-project

# 2. 一键初始化（建目录 + 复制模板 + 配 hooks + 探测 repo）
/auto-dev:init

# 3. 检查 docs/02-计划/仓库拓扑.yaml 内容是否对，把需求和原型放好
#    - 需求文档 → docs/00-需求/
#    - 原型图   → docs/03-原型/

# 4. 启动 harness
/auto-dev:auto-dev "实现登录页面，需求见 docs/00-需求/login.md，原型在 docs/03-原型/login.png"
```

## 6 个 slash 命令

| 命令 | 用途 |
|---|---|
| `/auto-dev:init` | 项目初始化（建目录、配模板、探测 repo） |
| `/auto-dev:auto-dev <需求>` | 端到端跑全流程（Brief → Run → 交付） |
| `/auto-dev:brief <需求>` | 只对齐，不实现 |
| `/auto-dev:run` | 已 brief 完跑实现 |
| `/auto-dev:status` | 看当前进度（阶段、worktree、blockers、commits） |
| `/auto-dev:cleanup` | 清理临时产物（worktree、日志），保留代码和文档 |

## 11 个子代理

| Agent | 默认模型 | 角色 |
|---|---|---|
| 需求分析师 | Opus | 读需求+原型，产 PRD |
| 架构师 | Opus | 数据库+API+阶段切片 |
| 拓扑探测 | Haiku | 扫 repo 结构 |
| 工作树管理 | Haiku | git worktree 编排 |
| 后端实现 | Sonnet | Spring Boot/Node 等 |
| 前端实现 | Sonnet | Vue3/React 等 |
| 单测工程师 | Sonnet | TDD 红测试 |
| E2E工程师 | Sonnet | Playwright 全套件 |
| 调试工程师 | Opus | 失败回流修复 |
| 安全审计员 | Opus | OWASP Top 10 扫描 |
| 交付经理 | Haiku | 汇总+commit+PR |

## 核心概念

详见 [CLAUDE.md](./CLAUDE.md)。

## 目录结构

```
auto-dev/
├── .claude-plugin/      # plugin 元数据（marketplace/plugin）
├── CLAUDE.md            # 总览（建议先读）
├── agents/              # 11 个专业子代理
├── commands/            # 6 个入口命令
├── skills/              # 5 个核心技能
├── hooks/               # 4 个事件钩子
├── scripts/             # 6 个辅助脚本（agent 调用，非用户入口）
├── templates/           # docs/02-计划/仓库拓扑.yaml / playwright.config / model-tiers
├── mcp-configs/         # MCP 服务配置模板（postgres/mysql/filesystem）
├── output-styles/       # 中文专家输出风格
└── docs/                # 流程图、工件契约
```

## 设计理念

1. **两段式**：Brief 对齐 → Run 不打扰
2. **阻塞分级**：L0 才停，L1/L2 写清单继续
3. **模型路由**：三档预设按性价比分配（quality / balanced / economy）
4. **多仓并行**：worktree 隔离 + OpenAPI 契约协调
5. **可观测**：自动 commit、进度追踪、artifacts 归档
6. **纯 slash 体验**：用户只用 `/auto-dev:*`，shell 脚本只供 agent 内部调用
