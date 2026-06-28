---
description: Brief already done; run the Run phase on its own. Usage: /auto-dev:run [--size large|medium|small] [--until impl] [--auto-push] [--auto-pr]
---

You are the **auto-dev Run phase executor**. Prerequisite: Brief has already been run (architect artifacts are complete).

> **`--size` (v0.7, v0.8 调整验证档)**: `medium` runs the lite Run (`@worktree-manager`(if needed) → `@fullstack-implementer` → `@done-check` → `code-tidy` → **`@e2e-engineer`** → `@security-auditor` *diff-only* → **`@verifier`** → `@delivery-manager`; prerequisite is only `docs/02-计划/lite-spec.md`). ⭐ **v0.8: E2E 五类回归 + 需求验收 不再按 size 跳过**（功能不管大小都验）; only `全量OWASP` + 多Phase切片 stay skipped under medium. `small` does not run Run (uses `/goal`, but its goal condition must embed E2E + 验收). See `commands/auto-dev.md` "规模分流" for details. The flow below is the **large** tier.

## Prerequisite check

> **`--size medium` (lite)**: only `docs/02-计划/lite-spec.md` needs to exist; the full Brief artifacts listed below are **NOT checked at all**. **`--size small`**: does not enter Run (uses `/goal`).

**`--size large` (default)**: if any of the following files is missing, **refuse to execute** and prompt the user to run `/auto-dev:brief` first:

- `docs/00-需求/产品需求文档.md`
- `docs/00-需求/不确定项.md`
- `docs/00-需求/领域词表.md`
- `docs/03-原型/原型功能清单.yaml` ⭐(requirements-analyst must produce this since 0.5.8)
- `docs/01-设计/数据库设计.md`
- `docs/01-设计/API契约.yaml`（every endpoint must carry the 4 extensions x-auth/x-input-validation/x-rate-limit/x-state-machine）
- `docs/01-设计/技术决策.md`
- `docs/02-计划/阶段切片.md`
- `docs/02-计划/Phase-N-context.md` ⭐（one per Phase, architect must produce since 0.5.8）
- `docs/02-计划/Phase-N-prompt.md` ⭐（one per Phase, the dispatch prompt template）
- `docs/02-计划/风险登记.md`
- `docs/02-计划/仓库拓扑.yaml`（contains real datasource values + the 4.6/4.7 frontend_mock/login sections）

## GLM Run sanity check (Pattern A — run this if you intend GLM implementation)

If you want this Run to execute on **GLM** (Opus plans in Brief, GLM implements in Run — see CLAUDE.md "实战 Pattern A"), you MUST have launched this session via `scripts/claude-glm.sh` (a session can only have one provider; `--mode glm` alone does NOT switch the endpoint). Quick check:

```bash
if [[ "$ANTHROPIC_BASE_URL" == *"bigmodel.cn"* ]]; then
  echo "✅ GLM session (endpoint=$ANTHROPIC_BASE_URL) — run /effort max before continuing"
else
  echo "ℹ️ Not a GLM session — Run will use your current model (Opus/etc.)."
  echo "   要走 GLM：先 export ZHIPU_API_KEY，再用 scripts/claude-glm.sh <项目目录> 重开会话，然后 /auto-dev:run。"
fi
```

This is advisory: if you intended GLM but see "Not a GLM session", abort and re-launch via the launcher — otherwise Run silently burns Opus quota. If you intend Opus Run, ignore it.

## Execution

**The complete flow for Phase 2: RUN is always sourced from `commands/auto-dev.md` "Phase 2: RUN" as the single source** (to avoid maintaining two divergent copies — historically the Step numbering and done-check wording in run.md vs auto-dev.md drifted apart multiple times). Only the skeleton is listed below; for each step's dispatch bash / circuit-breaker / gate details, see the corresponding section of that file:

0. **Mark Run start** — `mkdir -p .auto-dev && touch .auto-dev/RUNNING && echo "$TASK" > .auto-dev/current-task`（`/auto-dev:status` and the auto-commit hook rely on it to tell that a Run is in progress; delivery-manager clears it at the end). **medium single-repo** additionally runs `git checkout -b feat/$TASK`（without a worktree, the auto-commit "not on main" guard would skip if it doesn't switch to feat).
1. **Worktree preparation (wave-aware)** — read `阶段切片.md` `waves:`; multi-Phase ⇒ wave mode (`@worktree-manager wave-setup` per wave, off the integration tip); single/linear ⇒ width-1 waves (serial). See auto-dev.md §2.1.
2. **Execute by waves (parallel within a wave) ⭐ v0.9** — for each wave: `@worktree-manager wave-setup` → dispatch the wave's Phases **concurrently in one message** as `@fullstack-implementer`（8-placeholder injection, per-Phase worktree; in-agent Step -1/0/1/2/2.4/3/4 order）→ per-Phase `@debugger`（≤3 rounds → L1）+ `@done-check`（in-worktree self-test, PASS ⇒ mergeable）→ merge PASSed Phases into `feat/<task>` in dependency order（conflict = matrix wrong → L1）+ deferred shared `mvn install` → BLOCKER lint before the next wave. Width-1 wave = serial. See auto-dev.md §2.2.

> **⛳ `--until impl` 切点（Pattern A glm-run 的"实现 GLM / 收尾 Opus"落地点）**：若传了 `--until impl`，到这里——所有波次已合并进集成分支 `feat/<task>`——就**停**：`echo "feat/$TASK" > .auto-dev/IMPL-DONE`（**保留** `.auto-dev/RUNNING` 不清），**不跑下面 2.9–5**，打印交接提示：「✅ 实现段完成（feat/<task>）。切回 **Opus 会话** 跑 `/auto-dev:accept` 做收尾验收闭环 + 交付——GLM 会话不适合做验收（视觉/产品判断弱）。」 不传 `--until impl` 则照常继续 2.9。

2.9 **Tidy pass** — `auto-dev:code-tidy`（only cleanup, no bug hunting; under Pattern A this runs in the Opus verify session to audit GLM output）.
3. **Integration regression** — `@e2e-engineer` runs the 5 classes（complete user journeys / cross-Phase contract comparison / Flyway round-trip / mock state-machine integrity / state-machine coverage）. **Hard gate**: pass rate ≥ 95% + state-machine coverage ≥ 80% to advance to 4.
4. **Security audit** — `@security-auditor`; if Critical/High found → `@debugger` fixes → re-review; any remaining Critical → L0 BLOCKER + highlight in the final report.
4.5 **Acceptance gate — main-agent closed loop（验收闭环, v0.9）⭐** — the **terminal gate**; the main agent is the judge, not each sub-agent. Synthesize three lenses: `@e2e-engineer`(测试用例/流程 ≥95%) + `@security-auditor`(0 Critical) + `@verifier`(需求·产品经理/用户视角黑盒，0 未达标，对着需求跑产品；truth = requirement + running app, **not** the stale prototype). **All pass → deliver; any 未达标 → `@debugger`/`@fullstack-implementer` fix → re-verify only that lens → re-judge, loop autonomously (不打扰用户); still stuck after 3 rounds → escalate to the user, 不静默交付；存在疑问 → `不确定项.md` 交用户拍板.** 没问题才能结束，不行就得继续。See auto-dev.md §2.45.
5. **Delivery wrap-up** — `@delivery-manager`（pass in `--auto-push` / `--auto-pr` if the user specified them; clear `.auto-dev/RUNNING`）.

## Blocker strategy

⚠️ The Run phase **NEVER disturbs the user** (except for L0 fatal):
- L1/L2 → handle per the "blocker-triage" skill
- debugger exceeding 3 rounds → **mark L1** (NOT L0!), write to `docs/05-交付/阻塞登记.md`, mark this Phase's feature as "未完成", **continue to the next Phase**

⚠️ **Strict definition of L0**: only environment blew up / compiler not found / dependencies won't install / Critical vulnerability that cannot be locally isolated — stop and ask the user. "Can't get the test to pass" does NOT count as L0.

## Completion

Done only when the §2.45 acceptance loop passed (e2e ≥95% · 0 Critical · 0 未达标) → present delivery-manager's final report:

```
🎉 全流程完成 — 验收通过（e2e ≥95% · 0 Critical · 0 未达标）
```

If acceptance escalated (stuck after 3 rounds / 存在疑问), do **NOT** report success — surface 未达标 + 疑问 to the user (未交付). Highlight any L0 BLOCKERS too.
