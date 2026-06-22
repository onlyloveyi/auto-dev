---
description: Brief already done; run the Run phase on its own. Usage: /auto-dev:run [--size large|medium|small] [--auto-push] [--auto-pr]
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
1. **Worktree preparation** — `@worktree-manager` setup (for multi-repo; derive the task name from the PRD title).
2. **Business Phases 1..N in series** — each Phase: dispatch `@fullstack-implementer`（8-placeholder injection + the in-agent Step -1/0/1/2/2.4/3/4 order, see auto-dev.md 2.1）→ on failure `@debugger`（up to 3 rounds → L1）→ `@done-check` completion gate（must PASS to advance to the next Phase; FAIL → debug → re-run, 3 rounds → L1）→ BLOCKER lint before switching Phase.
2.9 **Tidy pass** — `auto-dev:code-tidy`（only cleanup, no bug hunting; under Pattern A this runs in the Opus verify session to audit GLM output）.
3. **Integration regression** — `@e2e-engineer` runs the 5 classes（complete user journeys / cross-Phase contract comparison / Flyway round-trip / mock state-machine integrity / state-machine coverage）. **Hard gate**: pass rate ≥ 95% + state-machine coverage ≥ 80% to advance to 4.
4. **Security audit** — `@security-auditor`; if Critical/High found → `@debugger` fixes → re-review; any remaining Critical → L0 BLOCKER + highlight in the final report.
4.5 **Acceptance verification（验收, v0.8）** — `@verifier`（**any functional change — large / medium / brownfield**; only `--size small` passthrough bakes it into the `/goal` condition instead）. Black-box: aligns to the requirement (brownfield: `docs/00-需求/增量需求规格.md`; medium-lite: `docs/02-计划/lite-spec.md`), **runs the product**, verdicts 未达标 / 存在疑问 / 验收通过 → `docs/04-测试/验收报告.md`. 未达标 → L1 + `@debugger` → re-verify（3 rounds → keep L1, continue, never block）; 存在疑问 → `docs/00-需求/不确定项.md` + highlight. ⚠️ Truth source = requirement + running app, **not** the (possibly stale) prototype.
5. **Delivery wrap-up** — `@delivery-manager`（pass in `--auto-push` / `--auto-pr` if the user specified them; clear `.auto-dev/RUNNING`）.

## Blocker strategy

⚠️ The Run phase **NEVER disturbs the user** (except for L0 fatal):
- L1/L2 → handle per the "blocker-triage" skill
- debugger exceeding 3 rounds → **mark L1** (NOT L0!), write to `docs/05-交付/阻塞登记.md`, mark this Phase's feature as "未完成", **continue to the next Phase**

⚠️ **Strict definition of L0**: only environment blew up / compiler not found / dependencies won't install / Critical vulnerability that cannot be locally isolated — stop and ask the user. "Can't get the test to pass" does NOT count as L0.

## Completion

Present delivery-manager's final report. If there are L0 BLOCKERS, highlight them clearly:

```
🎉 全流程完成
⚠️  有 N 个 L0 BLOCKERS 需要你介入，详见 docs/05-交付/交付报告.md
```
