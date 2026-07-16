---
description: Brief already done; run the Run phase on its own. Usage: /auto-dev:run [--size large|medium|small] [--until impl] [--auto-push] [--auto-pr]
---

You are the **auto-dev Run phase executor**. Prerequisite: Brief has already been run (architect artifacts are complete).

> **`--size` (v0.7, v0.8 调整验证档)**: `medium` runs the lite Run (`@worktree-manager`(if needed) → `@fullstack-implementer` → `@done-check` → `code-tidy` → **`@e2e-engineer`** → `@security-auditor` *diff-only* → **`@verifier`** → `@delivery-manager`; prerequisite is only `${TASK_DIR}/计划/lite-spec.md`). ⭐ **v0.8: E2E 五类回归 + 需求验收 不再按 size 跳过**（功能不管大小都验）; only `全量OWASP` + 多Phase切片 stay skipped under medium. `small` does not run Run (uses `/goal`, but its goal condition must embed E2E + 验收). See `commands/auto-dev.md` "规模分流" for details. The flow below is the **large** tier.

## Prerequisite check

**定位任务（v0.10，先于一切）**：从 `.auto-dev/tasks.yaml` 注册表取 status ∈ {`confirmed`, `queued`, `running`} 的任务（多条则让用户指明哪一条）→ 得到 `TASK_ID` 与 `TASK_DIR=docs/tasks/<dir>`。三种状态都是本命令的合法入口：`confirmed` = Brief 刚 confirm 的正常起跑；`queued` = 上次排队中断后续跑、或按 §0 判 STALE 后 `/auto-dev:run --force` 接管；`running` = 本任务 L0 中断后恢复重跑（残留锁的新旧/僵死交给 §0 的心跳判定处理）。定位到的任务若已有 `.auto-dev/tasks/<TASK_ID>/IMPL-DONE`（`--until impl` 已停在切点）→ 实现段已完成，提示**改跑 `/auto-dev:accept`**，不在本命令重复实现段。找不到任何可跑条目 → 拒绝执行，按情况分流提示：注册表不存在或没有任何条目 → 先跑 `/auto-dev:brief`（Brief §0.5 建档 + confirm 才产生条目）；条目全是 `delivered`/`aborted` → 本轮已收尾或已放弃，新需求请重新走 `/auto-dev:brief`。

**⭐ [ARCH] 例外未决闸（v0.10.1）**：定位到任务后、抢锁之前，检查 `grep -c '\[必答\]\[ARCH\]' "${TASK_DIR}/需求/不确定项.md"`。存在未清除的 `[必答][ARCH]` 条目 = architect 例外升级没走完（Brief 会话在 §1.5b 前中断 / Pattern A 换了会话）——**不许带着"必须问用户"的板开跑**：先在本会话复用 `auto-dev.md` §1.5b 逻辑，把这些条目用 `AskUserQuestion` 定向问完 → 答案折回 spec/契约/切片并清除条目 → 再继续抢锁。（v0.10.1 起 status=confirmed 只代表需求层 confirm 已过，不再蕴含"architect 方案闸已过"。）

> **`--size medium` (lite)**: only `${TASK_DIR}/计划/lite-spec.md` needs to exist; the full Brief artifacts listed below are **NOT checked at all**. **`--size small`**: does not enter Run (uses `/goal`).

**`--size large` (default)**: if any of the following files is missing, **refuse to execute** and prompt the user to run `/auto-dev:brief` first:

- `docs/00-需求/产品需求现状.md`（greenfield）或 `${TASK_DIR}/需求/增量需求规格.md`（brownfield）
- `${TASK_DIR}/需求/不确定项.md`
- `docs/00-需求/领域词表.md`（真值层）
- `${TASK_DIR}/需求/原型功能清单.yaml` ⭐(requirements-analyst must produce this since 0.5.8)
- `${TASK_DIR}/计划/数据库设计（增量）.md`
- `docs/01-设计/API契约.yaml`（真值层；every endpoint must carry the 4 extensions x-auth/x-input-validation/x-rate-limit/x-state-machine）
- `docs/01-设计/技术决策.md`（真值层）
- `${TASK_DIR}/计划/阶段切片.md`
- `${TASK_DIR}/计划/Phase-N-context.md` ⭐（one per Phase, architect must produce since 0.5.8）
- `${TASK_DIR}/计划/Phase-N-prompt.md` ⭐（one per Phase, the dispatch prompt template）
- `${TASK_DIR}/计划/风险登记.md`
- `docs/02-计划/仓库拓扑.yaml`（真值层；contains real datasource values + the 4.6/4.7 frontend_mock/login sections）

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

**The complete flow for Phase 2: RUN is always sourced from `commands/auto-dev.md` "Phase 2: RUN" as the single source** (to avoid maintaining two divergent copies — historically the Step numbering and done-check wording in run.md vs auto-dev.md drifted apart multiple times). Only the skeleton is listed below; for each step's dispatch bash / circuit-breaker / gate details, see the corresponding section of that file. **例外：「§0 锁与排队」以本文件为单一真源**（auto-dev.md §2.0 / status / cleanup / doctor 引用的都是这一套文件名）:

### §0 Run 互斥锁与排队（v0.10）

**抢锁（原子）**：
```bash
LOCK=".auto-dev/run.lock"
if mkdir "$LOCK" 2>/dev/null; then
  echo "$TASK_ID" > "$LOCK/owner"; echo "$TASK_DIR" > "$LOCK/taskdir"; touch "$LOCK/heartbeat"
  # 注册表该任务 status → running
fi
```
成功 → 注册表 status=running → 继续 §1。失败 → 排队：

```bash
QUEUE=".auto-dev/queue"; mkdir -p "$QUEUE"
TICKET="$QUEUE/$(date +%s)-$TASK_ID"; touch "$TICKET"
# 注册表 status → queued；然后循环执行（每轮一次 Bash 调用，轮内 sleep 60 × 最多 9 次，**每次 sleep 后都 touch 票**）：
touch "$TICKET"                                          # 刷新自己的票（轮内每次 sleep 后也 touch，保证 ≥2× 轮询余量）
find "$QUEUE" -type f -mmin +20 -delete 2>/dev/null      # 清过期票（>20min 未刷新 = 放弃）
if [ -d "$LOCK" ] && [ -n "$(find "$LOCK/heartbeat" -mmin +30 2>/dev/null)" ]; then
  echo "STALE"                                           # owner 心跳超 30min → 疑似僵死
fi
HEAD=$(ls "$QUEUE" 2>/dev/null | sort | head -1)
if [ ! -d "$LOCK" ] && [ "$HEAD" = "$(basename "$TICKET")" ] && mkdir "$LOCK" 2>/dev/null; then
  echo "$TASK_ID" > "$LOCK/owner"; echo "$TASK_DIR" > "$LOCK/taskdir"; touch "$LOCK/heartbeat"
  rm -f "$TICKET"; echo "ACQUIRED"
fi
```
- `ACQUIRED` → **直接开跑 §1，不再询问用户**（Brief 已 confirm，Run 无打扰）。
- `STALE` → 停止轮询，报告用户：「前方 Run（owner=<id>）心跳已停 >30min，疑似僵死（如 L0 中断残留）。确认后用 `/auto-dev:run --force` 接管。」
- `--force`：`rm -rf "$LOCK"` + 旧 owner 任务注册表 status=aborted + 按「抢锁」重来。

**心跳义务**：Run 主 agent 在每个波次开始、每个 Phase done-check 通过后 `touch .auto-dev/run.lock/heartbeat`。
**释放**：delivery-manager 收尾成功后 `rm -rf .auto-dev/run.lock`（其「§D 真值层回写」第 8 步）；`/auto-dev:cleanup` 兜底。

### 流程骨架

0. **§0 锁与排队**（上面整节）— 抢到锁（或队头自动接棒）才继续；注册表 status=running（`/auto-dev:status` and the auto-commit hook rely on `run.lock` to tell that a Run is in progress; delivery-manager releases it at the end). **medium single-repo** additionally runs `git checkout -b feat/$TASK_ID`（without a worktree, the auto-commit "not on main" guard would skip if it doesn't switch to feat).
1. **Worktree preparation (wave-aware)** — read `${TASK_DIR}/计划/阶段切片.md` `waves:`; multi-Phase ⇒ wave mode (`@worktree-manager wave-setup` per wave, off the integration tip); single/linear ⇒ width-1 waves (serial). See auto-dev.md §2.1.
2. **Execute by waves (parallel within a wave) ⭐ v0.9** — for each wave: `@worktree-manager wave-setup` → dispatch the wave's Phases **concurrently in one message** as `@fullstack-implementer`（8-placeholder injection, per-Phase worktree; in-agent Step -1/0/1/2/2.4/3/4 order）→ per-Phase `@debugger`（≤3 rounds → L1）+ `@done-check`（in-worktree self-test, PASS ⇒ mergeable）→ merge PASSed Phases into `feat/<TASK_ID>` in dependency order（conflict = matrix wrong → L1）+ deferred shared `mvn install` → BLOCKER lint before the next wave. Width-1 wave = serial. See auto-dev.md §2.2.

> **⛳ `--until impl` 切点（Pattern A glm-run 的"实现 GLM / 收尾 Opus"落地点）**：若传了 `--until impl`，到这里——所有波次已合并进集成分支 `feat/<TASK_ID>`——就**停**：`echo "feat/$TASK_ID" > .auto-dev/tasks/$TASK_ID/IMPL-DONE`（**锁 `.auto-dev/run.lock` 保留不释放**——accept 是同一任务的续段），**不跑下面 2.9–5**，打印交接提示：「✅ 实现段完成（feat/<TASK_ID>）。切回 **Opus 会话** 跑 `/auto-dev:accept` 做收尾验收闭环 + 交付——GLM 会话不适合做验收（视觉/产品判断弱）。」 不传 `--until impl` 则照常继续 2.9。

2.9 **Tidy pass** — `auto-dev:code-tidy`（only cleanup, no bug hunting; under Pattern A this runs in the Opus verify session to audit GLM output）.
3. **Integration regression** — `@e2e-engineer` runs the 5 classes（complete user journeys / cross-Phase contract comparison / Flyway round-trip / mock state-machine integrity / state-machine coverage）. **Hard gate**: pass rate ≥ 95% + state-machine coverage ≥ 80% to advance to 4.
4. **Security audit** — `@security-auditor`; if Critical/High found → `@debugger` fixes → re-review; any remaining Critical → L0 BLOCKER + highlight in the final report.
4.5 **Acceptance gate — main-agent closed loop（验收闭环, v0.9）⭐** — the **terminal gate**; the main agent is the judge, not each sub-agent. Synthesize three lenses: `@e2e-engineer`(测试用例/流程 ≥95%) + `@security-auditor`(0 Critical) + `@verifier`(需求·产品经理/用户视角黑盒，0 未达标，对着需求跑产品；truth = requirement + running app, **not** the stale prototype). **All pass → deliver; any 未达标 → `@debugger`/`@fullstack-implementer` fix → re-verify only that lens → re-judge, loop autonomously (不打扰用户); still stuck after 3 rounds → escalate to the user, 不静默交付；存在疑问 → `${TASK_DIR}/需求/不确定项.md` 交用户拍板.** 没问题才能结束，不行就得继续。See auto-dev.md §2.45.
5. **Delivery wrap-up** — `@delivery-manager`（pass in `--auto-push` / `--auto-pr` if the user specified them; 收尾成功后释放锁 `rm -rf .auto-dev/run.lock` + 注册表 status → delivered）.

## Blocker strategy

⚠️ The Run phase **NEVER disturbs the user** (except for L0 fatal):
- L1/L2 → handle per the "blocker-triage" skill
- debugger exceeding 3 rounds → **mark L1** (NOT L0!), write to `${TASK_DIR}/交付/阻塞登记.md`, mark this Phase's feature as "未完成", **continue to the next Phase**

⚠️ **Strict definition of L0**: only environment blew up / compiler not found / dependencies won't install / Critical vulnerability that cannot be locally isolated — stop and ask the user. "Can't get the test to pass" does NOT count as L0.

## Completion

Done only when the §2.45 acceptance loop passed (e2e ≥95% · 0 Critical · 0 未达标) → present delivery-manager's final report:

```
🎉 全流程完成 — 验收通过（e2e ≥95% · 0 Critical · 0 未达标）
```

If acceptance escalated (stuck after 3 rounds / 存在疑问), do **NOT** report success — surface 未达标 + 疑问 to the user (未交付). Highlight any L0 BLOCKERS too.
