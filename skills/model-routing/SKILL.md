---
name: model-routing
description: Decide which model + effort tier each agent uses. Use after a mode has been chosen in the Brief phase, or before the main agent dispatches an agent.
---

# model-routing

Allocate a model + effort tier to each agent by "cost of being wrong vs creativity vs fault tolerance" — save cost without sacrificing quality.

> **The authoritative source is `templates/model-tiers.yaml`**; this file is for the Claude Code main conversation to quickly understand. When the two disagree, the yaml wins.
>
> **v0.6 note**: the model tier (mode) and the **size tier (size, `--size large|medium|small`) are orthogonal** — the former decides how expensive a model to use, the latter decides how heavy a workflow to run (see `model-tiers.yaml`'s `sizes:`). This file only governs mode.

## 11 个 agent 路由表

### `quality` 模式 — all Opus + max effort

| Agent | 模型 | Effort |
|---|---|---|
| 全部 | Opus | max |

Cost: 100% baseline. Used for: critical delivery, the final round before a production release.

### `balanced` 模式 ⭐ default

| Agent | 模型 | Effort | 理由 |
|---|---|---|---|
| requirements-analyst | **Opus** | max | A misunderstanding here breaks everything + it outputs the 原型功能清单.yaml（v0.9.1 起 max；v0.10.1 起还是唯一常态确认点的供题方） |
| architect | **Opus** | **max** | Set once; get it wrong and everything collapses |
| **fullstack-implementer** ⭐ | **Opus** | xhigh | End-to-end decisions within a Phase; cannot use Sonnet (risk of implementation-quality collapse) |
| e2e-engineer | **Opus** | **max** | Tier upgrade in 0.5.9: 5-category integration regression + hard gate at 95%; the cost of a missed bug is severe |
| debugger | **Opus** | **max** | Cross-stack root-cause localization; a weaker model flails with wrong fixes |
| security-auditor | **Opus** | **max** | The cost of a missed bug is severe |
| verifier ⭐ | **Opus** | **max** | v0.8: black-box requirements acceptance; independent of the implementer; catching a wrong-spec delivery late is expensive |
| topology-probe | Sonnet | medium | 8-item ground-truth probe (data source / cache / migration / port / profile / mock drift / login encryption / auth framework) |
| worktree-manager | Sonnet | low | Git command orchestration |
| delivery-manager | Sonnet | medium | Wrap-up summary |
| done-check ⭐ | Sonnet | medium | v0.6 S1: completion gate, one independent verification per Phase |

Cost: about 45-50% (slightly higher than 0.5.8 after the 0.5.9 E2E max + topology-probe medium upgrades). Used for: daily development, iteration, PoC.

⚠️ **Important**: from 0.5 on, the implementation agent also uses **Opus** under balanced mode (no longer downgraded to Sonnet). Reason: in the 0.4 era, using Sonnet to write code caused "implementation-quality collapse + drifting from the prototype"; we chose to protect implementation-layer quality.

### `economy` 模式 — all Sonnet (no Haiku, to avoid implementation-quality collapse)

| Agent | 模型 | Effort |
|---|---|---|
| architect / debugger / security-auditor / verifier / requirements-analyst | Sonnet | high |
| fullstack-implementer / e2e-engineer | Sonnet | medium |
| delivery-manager / topology-probe / worktree-manager | Sonnet | low |

Cost: about 15%. Used for: exploration, validating ideas, throwaway demos.

⚠️ Warnings:
- Downgrading security-auditor increases missed bugs
- Downgrading fullstack-implementer to Sonnet sacrifices implementation quality (may drift from the PRD or re-hit historical pitfalls)
- Not using Haiku is a user preference (Haiku is unstable under long system prompts)

### `glm` 模式（v0.6 S0.3 — Pattern A: Opus plans / GLM implements）

Session-level, not per-agent routing — use `scripts/claude-glm.sh` to launch a Claude Code session pointed at the Zhipu endpoint; the launcher maps opus/sonnet→`glm-5.2[1m]` and haiku→`glm-4.7` at the endpoint layer (+ `CLAUDE_CODE_AUTO_COMPACT_WINDOW=1000000` to enable 1M). So brief runs in desktop Opus(Max), run runs in the GLM session, and they hand off via `docs/` + git.

- effort is passed through as GLM's reasoning_effort; run `/effort max` after entering the session to max it out.
- Cost is billed against the GLM coding plan quota (only when endpoint = open.bigmodel.cn/api/anthropic).
- ⚠️ A session can only have one provider: there's no way to "route only a specific agent to GLM while the rest stay on Opus" — to mix, use two sessions (Pattern A).

## Effort 档位说明

A standard field in Claude Code subagent frontmatter; it overrides the main conversation's session effort:

| 档位 | Opus 4.8 | Sonnet 4.6 | Haiku 4.5 |
|---|---|---|---|
| `low` | ✅ | ✅ | ✅ |
| `medium` | ✅ | ✅ | ✅ |
| `high` | ✅ | ✅ | ✅ |
| `xhigh` | ✅ | ❌ | ❌ |
| `max` | ✅ | ❌ | ❌ |

Only Opus supports all 5 tiers; both Sonnet and Haiku support only low/medium/high (3 tiers).

**Under economy mode (all Sonnet), an agent that would normally use max is automatically downgraded to high** — this is Sonnet's ceiling.

## 实现机制

An agent's `frontmatter` uses a model **token** (`opus`/`sonnet`, no hardcoded version number from v0.6 on) + effort (balanced by default); the token is resolved by `model_ids` (under Pattern A it is mapped to glm via the launcher). If the user selects a different mode:

### 方案 A (default): main-conversation override

Before dispatching a subagent, the main conversation explicitly overrides based on the mode:

```
quality   → 主对话调 Agent tool 时传 model="opus" + effort 升到 max
balanced  → 用 agent frontmatter 默认（无需覆盖）
economy   → 主对话调时降到 sonnet + effort 适当下调
```

### 方案 B: write a runtime config (not implemented yet; interface reserved)

`.auto-dev/state/runtime.yaml`:

```yaml
mode: balanced
overrides:
  fullstack-implementer:
    model: opus
    effort: max     # 用户特别想给某个 agent 加档位（pin 具体 id 也行，但一般用 token）
```

## 自适应升降档 (advanced, currently disabled)

**Quality gate**: after each non-Opus agent finishes, debugger spot-checks it:
1. First failure → redo at the same tier (with a strengthened prompt)
2. Second failure → upgrade one tier (Sonnet→Opus) and redo
3. Third failure → raise an **L1** BLOCKER (log it and continue, don't stop — consistent with the current L0/L1 design; legacy text writing L0 is a leftover)

> **v0.6 S1 interface**: this "tier upgrade/downgrade" is the landing point of the "allocate by cost of being wrong + escalate when stuck" rule.
> The S1 「完成判定」 independent evaluator (an objective-checklist gate) acts as the trigger: failing the check → redo at the same tier; repeated failures → upgrade one tier (e.g. GLM → Opus).
> The evaluator only checks objective evidence; deep correctness is still owned by tests / E2E / 安全审计.

## 用户自定义

A full override is allowed in the project root's `.auto-dev/state/routing.local.yaml`:

```yaml
mode: custom
agents:
  fullstack-implementer:
    model: opus
    effort: max     # 我这个项目特别复杂，全栈 max thinking
  e2e-engineer:
    model: sonnet
    effort: medium  # E2E 简单，省点
```

## 何时调用

- The Brief 需求层 confirm (§1.4, v0.10.1 — the pipeline's only routine confirm point) asks the user to pick a mode
- Before the main conversation dispatches a subagent, consult the routing table
- When the user asks "how much will this run cost", provide an estimate

## 模型 ID 映射

```yaml
opus:   claude-opus-4-8    # v0.6 S0.1：4-7 → 4-8
sonnet: claude-sonnet-4-6
haiku:  claude-haiku-4-5    # 当前不在 balanced/economy 中使用
glm:    glm-5.2[1m]      # v0.6 S0.3：Pattern A 下经 launcher 提供（haiku 档 glm-4.7）
```
