---
name: 模型路由
description: 决定每个 agent 用哪个模型 + effort 档位。当 Brief 阶段选完 mode 后、或主代理派发 agent 前使用。
---

# 模型路由

按"决策成本 vs 创造性 vs 容错性"给每个 agent 分配模型 + effort 档位，省钱不省质量。

> **权威源是 `templates/model-tiers.yaml`**，本文件是给 Claude Code 主对话快速理解用。两者不一致以 yaml 为准。

## 9 个 agent 路由表

### `quality` 模式 — 全 Opus + max effort

| Agent | 模型 | Effort |
|---|---|---|
| 全部 | Opus | max |

成本：基线 100%。用于：关键交付、正式上线前最后一轮。

### `balanced` 模式 ⭐ 默认

| Agent | 模型 | Effort | 理由 |
|---|---|---|---|
| 需求分析师 | **Opus** | xhigh | 理解错全盘错 + 输出原型功能清单 yaml |
| 架构师 | **Opus** | **max** | 一次定型，错了全盘崩 |
| **全栈实现** ⭐ | **Opus** | xhigh | Phase 内端到端决策；不能用 Sonnet（实现质量崩盘风险） |
| E2E工程师 | **Opus** | **max** | 0.5.9 升档：5 类集成回归 + 硬卡点 95%，漏报后果严重 |
| 调试工程师 | **Opus** | **max** | 跨栈根因定位，弱模型乱修 |
| 安全审计员 | **Opus** | **max** | 漏报后果严重 |
| 拓扑探测 | Sonnet | medium | 0.5.9 升档：4 项真值探测（mock/密码/端口/profile） |
| 工作树管理 | Sonnet | low | git 命令编排 |
| 交付经理 | Sonnet | medium | 收尾汇总 |

成本：约 45-50%（0.5.9 起 E2E max + 拓扑探测 medium 升档后比 0.5.8 略增）。用于：日常开发、迭代、PoC。

⚠️ **重要**：0.5 起 balanced 模式下**实现 agent 也用 Opus**（不再降到 Sonnet）。原因：之前 0.4 时代用 Sonnet 写代码出现"实现质量崩盘 + 跑偏原型"问题，决定保住实现层质量。

### `economy` 模式 — 全 Sonnet（不用 Haiku，避免实现质量崩盘）

| Agent | 模型 | Effort |
|---|---|---|
| 架构师 / 调试工程师 / 安全审计员 / 需求分析师 | Sonnet | high |
| 全栈实现 / E2E工程师 | Sonnet | medium |
| 交付经理 / 拓扑探测 / 工作树管理 | Sonnet | low |

成本：约 15%。用于：探索、验证想法、可丢弃 demo。

⚠️ 警告：
- 安全审计员降级会增加漏报
- 全栈实现降级 Sonnet 会损失实现质量（可能跑偏 PRD 或踩历史坑）
- 不用 Haiku 是用户偏好（Haiku 在长 system prompt 下表现不稳定）

## Effort 档位说明

Claude Code subagent frontmatter 标准字段，覆盖主对话的 session effort：

| 档位 | Opus 4.7 | Sonnet 4.6 | Haiku 4.5 |
|---|---|---|---|
| `low` | ✅ | ✅ | ✅ |
| `medium` | ✅ | ✅ | ✅ |
| `high` | ✅ | ✅ | ✅ |
| `xhigh` | ✅ | ❌ | ❌ |
| `max` | ✅ | ❌ | ❌ |

只有 Opus 支持 5 档；Sonnet/Haiku 都只支持 low/medium/high 3 档。

**在 economy 模式（全 Sonnet）下原本想用 max 的 agent 自动降到 high**——这是 Sonnet 上限。

## 实现机制

agent `frontmatter` 已写死 balanced 模式的默认模型 + effort。如果用户选了别的模式：

### 方案 A（默认）：主对话覆盖

主对话在 dispatch 子代理前，根据 mode 显式覆盖：

```
quality   → 主对话调 Agent tool 时传 model="opus" + effort 升到 max
balanced  → 用 agent frontmatter 默认（无需覆盖）
economy   → 主对话调时降到 sonnet + effort 适当下调
```

### 方案 B：写入运行时配置（暂不实现，留接口）

`.auto-dev/state/runtime.yaml`：

```yaml
mode: balanced
overrides:
  全栈实现:
    model: claude-opus-4-7
    effort: max     # 用户特别想给某个 agent 加档位
```

## 自适应升降档（高级，目前未启用）

**质量门**：每个非-Opus agent 完成后由调试工程师抽检：
1. 第一次失败 → 同档重做（提示词加强）
2. 第二次失败 → 升一档（Sonnet→Opus）重做
3. 第三次失败 → 升 L0 BLOCKER 写报告

## 用户自定义

允许在项目根 `.auto-dev/state/routing.local.yaml` 完全覆盖：

```yaml
mode: custom
agents:
  全栈实现:
    model: opus
    effort: max     # 我这个项目特别复杂，全栈 max thinking
  E2E工程师:
    model: sonnet
    effort: medium  # E2E 简单，省点
```

## 何时调用

- Brief 阶段最后一步（1.5）问用户选 mode
- 主对话 dispatch 子代理前查路由表
- 用户问"这次会花多少钱"时给估算

## 模型 ID 映射

```yaml
opus:   claude-opus-4-7
sonnet: claude-sonnet-4-6
haiku:  claude-haiku-4-5    # 当前不在 balanced/economy 中使用
```
