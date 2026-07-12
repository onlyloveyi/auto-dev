---
name: context-budget
description: Decide whether slicing is needed based on the current model and estimated workload. Used when the architect makes the Phase slicing decision, or when estimating before the Run stage begins.
---

# context-budget

Avoid a single-segment task exceeding the current model's context window.

> **Scope**：本 skill 只估"上下文窗口够不够、要不要切 Phase"——它**不裁决 `--size` small/medium/large 边界**。那条硬边界（small 判定清单 + 默认上推 medium）在 `commands/auto-dev.md` 的 Size determination，由主代理执行、用户 Brief confirm 拍板。

## Inputs

- Current model (read from `$ANTHROPIC_MODEL`, or ask the main agent what it is currently using)
- Estimated workload:
  - Lines of code involved (LOC)
  - Total word count of documents involved
  - Number of files expected to be read

## Threshold table (reserve 30% headroom for output + conversation)

| Model | Total window | Slicing threshold |
|---|---|---|
| `opus` (1M long-context mode) | 1,000,000 | **700,000** |
| `opus` / `sonnet` / `haiku` (standard 200k) | 200,000 | 140,000 |
| `glm` (glm-5.2[1m], 1M) | 1,000,000 | 700,000 |

> Model ids use `templates/model-tiers.yaml`'s `model_ids` as the single source of truth; the table above lists windows by token — when switching Claude/GLM versions only modify `model_ids`, **do not copy ids into this table** (this previously drifted due to an orphan row copied as a dated `claude-haiku-4-5-20251001`).

## Token estimation formula

Rough estimate (mixed Chinese + English code):

```
estimated_tokens =
    LOC * 4                  # 1 行代码 ~ 4 tokens
  + doc_chars / 2            # 1 中文字 ~ 0.5 token；纯英文按 / 4
  + file_count * 200         # 每个文件读+写有 200 tokens 开销
  + 5000                     # 系统 prompt + skill + agent 定义基础开销
```

## Decision

```
if estimated_tokens < threshold:
    → 单段执行（${TASK_DIR}/计划/阶段切片.md 只有 1 个 Phase）
elif estimated_tokens < threshold * 2:
    → 切 2 个 Phase
elif estimated_tokens < threshold * 3:
    → 切 3 个 Phase
else:
    → 警告用户："工作量过大，建议拆分需求范围或升级模型"
```

## Slicing principles

- **Each Phase must be independently deliverable** (it can run through a basic flow, without depending on Phases not yet done)
- **Do not slice by file type** (do not do "Phase1=backend Phase2=frontend" — tests cannot run that way)
- **Slice by business feature** (Phase1=login full stack, Phase2=list full stack, Phase3=edit full stack)
- **Each Phase < 70% of the threshold** (leave headroom for unexpected exploration)

## Output → write to the top of `${TASK_DIR}/计划/阶段切片.md`（TASK_DIR = 任务档案夹，由 dispatch prompt 提供）

```markdown
## context-budget分析

- 当前模型：<model>
- 切片阈值：<threshold>
- 总估算 token：<estimated>
- 决策：切 N 个 Phase

### 估算明细
- 涉及 LOC：<n>
- 涉及文档字数：<n>
- 涉及文件：<n>
```

## Size recommendation (--size, v0.7)

When `--size` is not passed, in addition to estimating tokens, also give a **size recommendation** based on signals (the main agent uses this at the Brief entry point):

| Signal | Recommended `--size` |
|---|---|
| Multiple files/layers (both front and back touched), multiple repos, vague requirements with high cost-of-error, touches auth/data model/money, needs to be handed off for humans to read —— **hits ≥2** | **large** |
| A single clear feature, single repo, possibly with UI, low ambiguity —— hits 0~1 and not just "a one-line tweak" | **medium** (lite) |
| Bug fix / copy change / single function / a one-line tweak, with none of the above high-risk signals | **small** (passthrough, go straight to /goal) |

Output one line: `建议 --size <档>（理由：<命中的信号>）`, and hand it to the main agent to present to the user alongside `--mode` for a decision at confirm time.

## When to invoke

- When the architect generates ${TASK_DIR}/计划/阶段切片.md
- When the user directly asks "roughly how many tokens will this task take"
- Main agent sanity check before the Run stage begins
