---
name: 上下文预算
description: 根据当前模型和预估工作量决定是否需要切片。当架构师做阶段切片决策、或 Run 阶段开始前估算时使用。
---

# 上下文预算

避免单段任务超出当前模型的上下文窗口。

## 输入

- 当前模型（从 `$ANTHROPIC_MODEL` 读，或问主代理当前用什么）
- 预估工作量：
  - 涉及代码行数（LOC）
  - 涉及文档总字数
  - 预计要读的文件数

## 阈值表（留 30% 余量给输出+对话）

| 模型 | 总窗口 | 切片阈值 |
|---|---|---|
| `opus`（1M 长上下文模式） | 1,000,000 | **700,000** |
| `opus` / `sonnet` / `haiku`（标准 200k） | 200,000 | 140,000 |
| `glm`（glm-5.2[1m]，1M） | 1,000,000 | 700,000 |

> 模型 id 以 `templates/model-tiers.yaml` 的 `model_ids` 为唯一真源；上表按 token 列窗口，换 Claude/GLM 版本只改 `model_ids`，**勿在本表抄 id**（曾因抄出带日期的 `claude-haiku-4-5-20251001` 孤儿行而漂移）。

## Token 估算公式

粗略估算（中文+英文混合代码）：

```
estimated_tokens =
    LOC * 4                  # 1 行代码 ~ 4 tokens
  + doc_chars / 2            # 1 中文字 ~ 0.5 token；纯英文按 / 4
  + file_count * 200         # 每个文件读+写有 200 tokens 开销
  + 5000                     # 系统 prompt + skill + agent 定义基础开销
```

## 决策

```
if estimated_tokens < threshold:
    → 单段执行（docs/02-计划/阶段切片.md 只有 1 个 Phase）
elif estimated_tokens < threshold * 2:
    → 切 2 个 Phase
elif estimated_tokens < threshold * 3:
    → 切 3 个 Phase
else:
    → 警告用户："工作量过大，建议拆分需求范围或升级模型"
```

## 切片原则

- **每个 Phase 必须独立可交付**（能跑通基本流程，不依赖未做的 Phase）
- **不要按文件类型切**（不要"Phase1=后端 Phase2=前端"，那样测试无法跑）
- **按业务功能切**（Phase1=登录全栈，Phase2=列表全栈，Phase3=编辑全栈）
- **每个 Phase < 阈值的 70%**（留余量给意外的探索）

## 输出 → 写入 `docs/02-计划/阶段切片.md` 的开头

```markdown
## 上下文预算分析

- 当前模型：<model>
- 切片阈值：<threshold>
- 总估算 token：<estimated>
- 决策：切 N 个 Phase

### 估算明细
- 涉及 LOC：<n>
- 涉及文档字数：<n>
- 涉及文件：<n>
```

## 规模建议（--size，v0.7）

没传 `--size` 时，除了估 token，还按信号给一个**规模档建议**（主代理在 Brief 入口用）：

| 信号 | 建议 `--size` |
|---|---|
| 多文件/多层（前后端都动）、多仓、需求模糊建错代价高、动鉴权/数据模型/钱、要交接给人看 —— **命中 ≥2** | **large** |
| 单个清晰功能、单仓、可能带 UI、低歧义 —— 命中 0~1 且不止"一处小改" | **medium**（lite） |
| bug 修复 / 改文案 / 单函数 / 一处小改，且无上述高风险信号 | **small**（passthrough，直接 /goal） |

输出一行：`建议 --size <档>（理由：<命中的信号>）`，交主代理在 confirm 时连同 `--mode` 给用户拍板。

## 何时调用

- 架构师生成 docs/02-计划/阶段切片.md 时
- 用户直接问"这次任务大概要多少 token"
- Run 阶段开始前主代理 sanity check
