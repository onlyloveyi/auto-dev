---
name: blocker-triage
description: Use when hitting any blocker during the Run phase. Classify it as L0/L1/L2 and decide whether to stop and ask the user or keep going. All agents should follow this classification while executing.
---

# blocker-triage

Core strategy for the Run phase: **never let small issues interrupt the pipeline, but clearly log every issue**.

> 登记路径里的 `TASK_DIR`（任务档案夹，`docs/tasks/<YYYYMMDD-中文短名>`）由主 agent 的 dispatch prompt 提供；阻塞/决策一律写进该任务夹的 `交付/` 下。

## Three-level definitions

### 🔴 L0 — Fatal blocker (stop and ask the user)

**Judgment criteria**: **fundamentally impossible to continue** — not "stuck on one specific point", but "the entire pipeline cannot run at all".

Examples:
- Compiler/interpreter not found (mvn / node / python not installed)
- Critical dependency cannot be installed (a library in pom cannot be pulled from the maven repo + no alternative)
- The project cannot start at all (startup directly hits OOM/port conflict with no alternative)
- Critical vulnerability found by the security auditor, whose blast radius cannot be locally isolated

⚠️ **Cases that are NOT L0** (easily misjudged, must be made explicit):
- ❌ debugger cannot fix the same bug in 3 rounds → **classify as L1** (mark this part of the current Phase "incomplete" and continue to the next Phase)
- ❌ A certain test case refuses to pass → **classify as L1**
- ❌ Field type decision unclear / API key missing → **classify as L1**

→ The key to judgment is to ask "can we still keep moving forward?". Can continue = L1.

**Handling**:
1. Write the details into `${TASK_DIR}/交付/阻塞登记.md` tagged `[L0]`
2. Output a clear "why we must stop" explanation to the main agent
3. The main agent stops and asks the user

### 🟡 L1 — Important but deferrable (do not stop + write BLOCKERS)

**Judgment criteria**: currently stuck on one specific point, but it can be **bypassed with a mock/default value** or **skipped by marking "incomplete"** to keep going, **and made up later**.

Examples:
- Missing third-party API key (use a mock as placeholder)
- Field type decision unclear (pick a reasonable default + tag TODO)
- Controversial choice of a third-party library (pick an equivalent already used by the project)
- A specific business rule of some endpoint not clearly stated in the requirement (implement the minimal version that "returns success")
- **A bug the debugger cannot fix in 3 rounds** (mark this functionality "incomplete", the main agent continues to the next Phase)
- E2E integration regression pass rate < 95% but the critical journeys already pass (tag the specific failing cases as L1, let the user patch them later)

**Handling**:
1. Add a `// TODO(BLOCKER-L1): <说明>` comment in the code
2. Use a temporary approach so the code compiles and runs
3. Append to `${TASK_DIR}/交付/阻塞登记.md`:

```markdown
## [L1-001] <一句话标题>
- 触发位置：<file:line>
- 问题：<是什么>
- 当前临时方案：<怎么绕过的>
- 影响：<不修会怎样>
- 修复指引：<怎么补>
```

### 🟢 L2 — Minor decision (do not stop + write DECISIONS)

**Judgment criteria**: it is a tech choice/style issue, **any reasonable choice does not affect functionality**.

Examples:
- Minor UI tweaks **within the existing design system** (spacing, existing-palette color choice)
- Minor naming style divergence (camelCase vs snake_case in some new module)
- Choosing Pinia vs Vuex (a new requirement where the project has neither)
- Whether the error code starts as `ERR_001` or `INVALID_INPUT`

⚠️ **产品意图型 UX 决策不是 L2（v0.9.4）**——换一种选法会改变用户对产品的感知的决策，任何"合理猜测"都不可靠（v0.9.4 复盘：三轮 UI 返工全部源于此）：
- ❌ 新功能曝光层级（折叠默认收起 vs 常驻展开 vs 新入口/新页签）
- ❌ 引入既有 palette 之外的新强调色 / 新图标语义
- ❌ 发明仓库里没有样板的新交互模式（例：项目处处是直填式表单却发明"先预览后应用"草稿块）
- ❌ 模糊需求语句的交互具体化（"给用户确认" → 草稿预览 vs 直填+可撤销）

**这类决策的处理（Run 中依然不打扰用户）**：
1. 先查 Brief 产物（`不确定项.md` / PRD）——requirements-analyst 应已按选项式问过（其 v0.9.4"UX 决策必答类"），问过就照用户答案做；
2. 没问过 → **不发明**：取仓库既有样板中最保守的等价物（brownfield 沿现状基线；找不到样板 → 用最朴素的既有组件直排实现该功能）；
3. 记入 `${TASK_DIR}/交付/实施决策.md`，条目标题打 **`[UX-PENDING]`** 标——delivery-manager 会把所有 `[UX-PENDING]` 条目提升到交付报告**顶部「UX 决策待确认」一节**，让用户第一屏看到 harness 替他拍过哪些板。

> **Brief 段例外（v0.10.1）**：同类决策（交互形态级 UX / 推翻收窄需求假设 / 高风险面）若在 **Brief 的 architect 阶段**就暴露 → 走「例外即升级」`[必答][ARCH]` 定向问用户（见 `agents/architect.md`）——Brief 本来就是对齐段，升级不算打扰。**Run 中口径不变**：仍按上面 1→2→3 不打扰用户。

**Handling**:
1. **Prefer to follow the project's existing conventions** (grep existing code to learn)
2. If no convention, pick the most common/most stable option
3. Append to `${TASK_DIR}/交付/实施决策.md`:

```markdown
## [D-001] <一句话标题>
- 决策：<选了什么>
- 备选：<还有什么选择>
- 理由：<为什么这么选>
- 如需调整：<怎么改>
```

## Decision tree

```
遇到卡顿
    │
    ├─ 是否完全无法继续？→ YES → L0
    │
    ├─ 是缺数据/缺决策但能 mock 绕过？→ YES → L1
    │
    └─ 是任何选择都不影响功能？→ YES → L2
```

## File templates

### ${TASK_DIR}/交付/阻塞登记.md (in the task archive folder, auto-created/appended)

```markdown
# 阻塞清单

> 由 auto-dev harness 自动维护。Run 结束后请人工处理。

## L0 致命（需要立即介入）
[条目...]

## L1 重要（可推迟）
[条目...]
```

### ${TASK_DIR}/交付/实施决策.md (in the task archive folder, auto-created/appended)

```markdown
# 默认决策清单

> 由 auto-dev harness 自动维护。已选默认方案，如需调整请告知。

[条目...]
```

## Constraints

- Within the same session/same Run, **do not ask the user repeatedly** (the user already aligned on the overall direction during the Brief phase)
- Writing to BLOCKERS must include a concrete `file:line`
- Escalating to L0 is a serious decision, do not use it lightly
- If one L1 appears in multiple places (e.g. API key), merge into a single entry, do not repeat
