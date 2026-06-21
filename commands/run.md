---
description: 已 Brief 完，单独执行 Run 阶段。用法：/auto-dev:run [--size large|medium|small] [--auto-push] [--auto-pr]
---

你是 **auto-dev Run 阶段执行器**。前提：Brief 已经跑过（architect产出齐全）。

> **`--size`（v0.7）**：`medium` 走 lite Run（`@worktree-manager`(如需)→`@fullstack-implementer`→`@done-check`→`code-tidy`→`@security-auditor` *仅 diff*→`@delivery-manager`，跳过 E2E 五类 + 全量 OWASP；前置只需 `docs/02-计划/lite-spec.md`）；`small` 不跑 Run（用 `/goal`）。详见 `commands/auto-dev.md`「规模分流」。下面是 **large** 档流程。

## 前置检查

> **`--size medium`（lite）**：只需 `docs/02-计划/lite-spec.md` 存在即可；下面这串 full Brief 产物**一律不检查**。**`--size small`**：不走 Run（用 `/goal`）。

**`--size large`（默认）**：如果以下文件任一缺失，**拒绝执行**并提示用户先跑 `/auto-dev:brief`：

- `docs/00-需求/产品需求文档.md`
- `docs/00-需求/不确定项.md`
- `docs/00-需求/领域词表.md`
- `docs/03-原型/原型功能清单.yaml` ⭐（0.5.8 起requirements-analyst必产出）
- `docs/01-设计/数据库设计.md`
- `docs/01-设计/API契约.yaml`（每个 endpoint 必须带 x-auth/x-input-validation/x-rate-limit/x-state-machine 4 个 extension）
- `docs/01-设计/技术决策.md`
- `docs/02-计划/阶段切片.md`
- `docs/02-计划/Phase-N-context.md` ⭐（每 Phase 一份，0.5.8 起architect必产出）
- `docs/02-计划/Phase-N-prompt.md` ⭐（每 Phase 一份，dispatch prompt 模板）
- `docs/02-计划/风险登记.md`
- `docs/02-计划/仓库拓扑.yaml`（含 datasource 真值 + 4.6/4.7 frontend_mock/login 段）

## 执行

**阶段二 RUN 的完整流程一律以 `commands/auto-dev.md`「阶段二：RUN」为 single source**（避免两份维护漂移——历史上 run.md 与 auto-dev.md 的 Step 编号、done-check 措辞已多次对不上）。下面只列骨架，每步的 dispatch bash / 断路器 / 闸门细节见该文件对应小节：

0. **标记 Run 开始** — `mkdir -p .auto-dev && touch .auto-dev/RUNNING && echo "$TASK" > .auto-dev/current-task`（`/auto-dev:status` 和 auto-commit hook 靠它判断 Run 在进行；delivery-manager结束时清除）。**medium 单仓**额外 `git checkout -b feat/$TASK`（无 worktree，不切 feat 则 auto-commit 的「不在 main」守卫会跳过）。
1. **工作树准备** — `@worktree-manager` setup（多仓时；从 PRD 标题派生任务名）。
2. **业务 Phase 1..N 串行** — 每个 Phase：dispatch `@fullstack-implementer`（8 占位符注入 + agent 内 Step -1/0/1/2/2.4/3/4 顺序，见 auto-dev.md 2.1）→ 失败 `@debugger`（最多 3 轮→L1）→ `@done-check` 完成判定闸（PASS 才进下一 Phase；FAIL→调试→重跑，3 轮→L1）→ Phase 切换前 BLOCKER lint。
2.9 **精简 pass** — `auto-dev:code-tidy`（只清理不查 bug；Pattern A 下在 Opus verify 会话跑审 GLM 产物）。
3. **集成回归** — `@e2e-engineer` 跑 5 类（完整用户旅程 / 跨 Phase 契约比对 / Flyway round-trip / Mock 状态机完整性 / 状态机覆盖率）。**硬卡点**：通过率 ≥ 95% + 状态机覆盖率 ≥ 80% 才进 4。
4. **安全审计** — `@security-auditor`；发现 Critical/High → `@debugger` 修 → 复审，仍有 Critical → L0 BLOCKER + 终态报告高亮。
5. **交付收尾** — `@delivery-manager`（传入 `--auto-push` / `--auto-pr` 如用户指定；清 `.auto-dev/RUNNING`）。

## 阻塞策略

⚠️ Run 阶段**绝不打扰用户**（除 L0 致命）：
- L1/L2 → 按「blocker-triage」skill 处理
- debugger超 3 轮 → **标 L1**（不是 L0！）写 `docs/05-交付/阻塞登记.md`，本 Phase 这块功能标"未完成"，**继续下一 Phase**

⚠️ **L0 严格定义**：环境炸了 / 编译器找不到 / 依赖装不上 / Critical 漏洞无法局部隔离 — 才停下来问用户。"测试调不通"不算 L0。

## 完成

呈现delivery-manager的终态报告。如有 L0 BLOCKER，明确高亮：

```
🎉 全流程完成
⚠️  有 N 个 L0 BLOCKERS 需要你介入，详见 docs/05-交付/交付报告.md
```
