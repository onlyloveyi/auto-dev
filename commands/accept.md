---
description: Run only the Run-phase acceptance tail — tidy + 集成回归 + 安全 + 需求验收闭环 + 交付 — on the already-implemented integration branch, in an Opus session. For Pattern A glm-run: after `/auto-dev:run --until impl` finished implementation in the GLM session, switch to an Opus session and run this. Usage: /auto-dev:accept [--auto-push] [--auto-pr]
---

You are the **auto-dev acceptance runner**（Run 收尾段的独立入口）。Pattern A glm-run 的「实现 GLM / 收尾 Opus」切分靠它落地：GLM 会话用 `/auto-dev:run --until impl` 把所有模块实现并合并进**集成分支**后，**切回 Opus 会话**跑本命令做收尾验收闭环 + 交付。也可在任何"实现已完成、只想单独跑验收"的场景用。

> **为什么收尾要 Opus**：收尾的 `@verifier`（产品经理/用户视角看 UI）、`@e2e-engineer`（看截图判流程）、`@security-auditor`（OWASP 漏报）最吃判断+多模态，GLM 视觉/判断弱（见 CLAUDE.md「GLM 实现会话」+「ultracode 用法」）。所以实现走 GLM 省钱，验收回 Opus 守质。**建议本会话开 ultracode**（§2.45 主agent 闭环判定是高杠杆推理）。

## 0. 前置检查（确认实现段已完成，v0.10 锁/注册表版）

```bash
# ① 定位任务：优先取锁 owner；锁丢失则从 .auto-dev/tasks/<id>/IMPL-DONE 标志反查
TASK_ID=$(cat .auto-dev/run.lock/owner 2>/dev/null)
if [ -z "$TASK_ID" ]; then
  TASK_ID=$(ls -d .auto-dev/tasks/*/IMPL-DONE 2>/dev/null | head -1 | awk -F'/' '{print $(NF-1)}')
fi
if [ -z "$TASK_ID" ]; then echo "❌ 定位不到任务（无 run.lock owner，也无 .auto-dev/tasks/<id>/IMPL-DONE），无法定位集成分支。先跑 /auto-dev:run（或 /auto-dev:run --until impl）"; exit 0; fi
# TASK_DIR 从注册表 .auto-dev/tasks.yaml 取该任务的 dir 字段
DIR=$(awk -v id="$TASK_ID" '$0 ~ ("id: " id) {f=1} f && /dir:/ {print $2; exit}' .auto-dev/tasks.yaml 2>/dev/null)
TASK_DIR="docs/tasks/${DIR}"
INTEG="feat/$TASK_ID"

# ② IMPL-DONE 校验
if [ ! -f ".auto-dev/tasks/$TASK_ID/IMPL-DONE" ]; then
  echo "⚠️ 没有 .auto-dev/tasks/$TASK_ID/IMPL-DONE 标志——实现段可能没跑完（或没用 --until impl 停在切点）。"
  echo "   若实现确已合并进 $INTEG，可继续；否则先在实现会话跑 /auto-dev:run --until impl。"
fi

# ③ 锁校验：owner 必须 = 本任务；锁丢失（如被 cleanup 清掉）则重新抢
LOCK=".auto-dev/run.lock"
OWNER=$(cat "$LOCK/owner" 2>/dev/null)
if [ "$OWNER" != "$TASK_ID" ]; then
  if [ -d "$LOCK" ]; then
    echo "⛔ 锁被其他任务占用（owner=$OWNER）——不能并行收尾；等它结束或确认僵死后 --force 处理。"
  else
    mkdir "$LOCK" && echo "$TASK_ID" > "$LOCK/owner" && echo "$TASK_DIR" > "$LOCK/taskdir" && touch "$LOCK/heartbeat"
    echo "ℹ️ 锁已丢失，已重新抢占（owner=$TASK_ID）。"
  fi
fi

# ④ 切到集成分支（各独立 repo）；确认实现已落在这上面
for repo in <每个 git: independent 的 repo.path（读 docs/02-计划/仓库拓扑.yaml）>; do
  git -C "$repo" rev-parse --verify "$INTEG" >/dev/null 2>&1 && git -C "$repo" checkout "$INTEG" || echo "⚠️ $repo 无 $INTEG 分支"
done
```

读 `docs/00-需求/产品需求现状.md`（greenfield）或 `${TASK_DIR}/需求/增量需求规格.md`（brownfield）/ `${TASK_DIR}/计划/lite-spec.md`（medium）+ `docs/02-计划/仓库拓扑.yaml`（起服务命令）作为验收依据；登录凭据读 `.auto-dev/state/credentials.yaml`。

## 执行（= `commands/auto-dev.md` §2.29–§2.5，**单一真源**；本文件只列骨架，细节去那边看）

对集成分支 `feat/<TASK_ID>`（已含全部已实现模块）依次跑：

1. **§2.29 Tidy pass** — `auto-dev:code-tidy`（精简 pass，不查 bug；Opus 审 GLM 产物最值）→ 重跑受影响 build + 单测。
2. **§2.3 集成回归** — `@e2e-engineer` 5 类回归。**硬卡点**：通过率 ≥95% + 状态机覆盖 ≥80% 才进 §2.4。
3. **§2.4 安全审计** — `@security-auditor` OWASP；有 Critical/High → `@debugger` 修 + 复审；残留 Critical → L0 + 高亮。
4. **§2.45 验收闭环（主agent 当裁判）** — 综合三镜：`@e2e-engineer`(≥95%，Type3 brownfield 打真库克隆) + `@security-auditor`(0 Critical) + `@verifier`(产品经理/用户视角黑盒，**0 未达标 且 0 无法验证**，对着需求跑真实 app 验**真实行为**：持久化类回真库查行、抽取/LLM 类喂真实输入断言产出；真值=需求+现状，非老原型)。**全过→交付；未达标→ `@debugger`/`@fullstack-implementer` 修 → 只重验失败那一镜 → 重判，自主循环不打扰用户；无法验证(环境受限/仅结构)→ 补验/换环境或升级，不当通过；卡满 3 轮→升级交用户，不静默交付；存在疑问→ `${TASK_DIR}/需求/不确定项.md` 交用户拍板。** ⭐ 结构性通过≠验收通过（v0.9.3 假绿教训）。没问题才能结束，不行就得继续。
5. **§2.5 交付** — `@delivery-manager`（传 `--auto-push` / `--auto-pr`；从集成分支交付；注册表 status 由 delivery-manager 置 delivered）；末尾清理锁/票/标志：

```bash
rm -rf .auto-dev/run.lock ".auto-dev/tasks/$TASK_ID/IMPL-DONE"
rm -f .auto-dev/queue/*-"$TASK_ID"   # 本任务残留的排队票（如有）
```

## Blocker strategy

同 Run：过程内 L1/L2 不打扰用户（按 `auto-dev:blocker-triage`）；只有 §2.45 终态验收是硬门——未达标自主循环修、卡住才升级，**绝不把未达标当"完成"交付**。

## Completion

= `commands/auto-dev.md`「Done」：验收闭环通过（e2e ≥95% · 0 Critical · **0 未达标 · 0 无法验证**）才报成功：

```
🎉 收尾验收通过 — 已交付（详见 ${TASK_DIR}/交付/交付报告.md）
```

卡住（3 轮未达标）/ 无法验证（环境受限）/ 存在疑问 → **不报成功**，把未达标 + 无法验证 + 疑问交给用户（未交付）。有 L0 BLOCKERS 一并高亮。
