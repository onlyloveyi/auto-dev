---
name: 模型路由
description: 决定每个 agent 用哪个模型档位。当 Brief 阶段选完 mode 后、或主代理派发 agent 前使用。
---

# 模型路由

按"决策成本 vs 创造性 vs 容错性"给每个 agent 分配模型档位，省钱不省质量。

## 三档预设

### `quality` 模式 — 全 Opus

| Agent | 模型 |
|---|---|
| 全部 | Opus |

成本：基线 100%。用于：关键交付、正式上线前最后一轮。

### `balanced` 模式 ⭐ 默认

| Agent | 模型 | 理由 |
|---|---|---|
| 需求分析师 | Opus | 理解错全盘错 |
| 架构师 | Opus | 影响全局 |
| 拓扑探测 | Haiku | 纯文件扫描 |
| 工作树管理 | Haiku | git 命令编排 |
| 后端实现 | Sonnet | 主流量代码生成 |
| 前端实现 | Sonnet | 同上 |
| 单测工程师 | Sonnet | 测试模板化程度高 |
| E2E工程师 | Sonnet | Playwright 模板化 |
| 调试工程师 | **Opus** | 找 bug 需深度推理，弱模型乱修 |
| 安全审计员 | **Opus** | 漏报后果严重 |
| 交付经理 | Haiku | 模板化汇总 |

成本：约 30%。用于：日常开发、迭代、PoC。

### `economy` 模式 — 极致省钱

| Agent | 模型 |
|---|---|
| 需求分析师 / 架构师 | Sonnet |
| 调试工程师 / 安全审计员 | Sonnet |
| 其他 | Haiku |

成本：约 10%。用于：探索、验证想法、可丢弃 demo。
⚠️ 警告：安全审计员降级会增加漏报。

## 实现机制

agent frontmatter 已写死默认模型（balanced 模式）。如果用户选了别的模式：

### 方案 A（推荐）：通过环境变量覆盖

主代理在 dispatch 子代理前，根据 mode 设置模型：

```
mode=quality   → 主代理调 Agent tool 时显式传 model="opus"
mode=balanced  → 用 agent frontmatter 默认（无需覆盖）
mode=economy   → 主代理调时显式降档
```

### 方案 B：写入运行时配置

`.auto-dev/runtime.yaml`（每次 Brief 写一次）：

```yaml
mode: balanced
overrides:
  调试工程师: opus
  安全审计员: opus
```

每个 agent 启动时 Read 这个文件，决定自己的运行模型（如 Claude Code 支持 runtime model override；不支持则忽略）。

## 自适应升降档（高级）

**质量门**：每个 Sonnet/Haiku agent 完成后，由 Opus 主代理或 Opus 调试工程师抽检。

抽检失败的处理：
1. 第一次失败 → 用同档位重做（提示词加强）
2. 第二次失败 → 升一档（Sonnet→Opus 或 Haiku→Sonnet）重做
3. 第三次失败 → 升 L0 BLOCKER 写报告

## 用户自定义

允许用户在项目根 `.auto-dev/routing.local.yaml` 完全覆盖：

```yaml
mode: custom
agents:
  后端实现: opus       # 我项目特别复杂，后端要 opus
  前端实现: sonnet
  单测工程师: haiku    # 测试就那点东西，haiku 够
```

## 何时调用

- Brief 阶段最后一步问用户选 mode
- 主代理 dispatch 子代理前查路由表
- 用户问"这次会花多少钱"时给估算
