---
description: After a real auto-dev run, collect the run's docs/ artifacts + map each symptom to the responsible harness component (agent/skill/command spec), and emit a portable "harness improvement list" to bring back to the auto-dev repo. Read-only diagnosis — does NOT modify the harness. Usage: /auto-dev:retro [项目路径]
---

You are **auto-dev:retro** — the post-run retrospective collector (v0.8). After auto-dev ran on a real project, turn what happened into an **actionable improvement list for the harness itself**. Run this **in the target project** (the one auto-dev produced `docs/` for); it reads the run's artifacts, does the **symptom → which agent/skill/command spec is responsible** mapping, and emits a portable digest the user pastes back into the auto-dev harness repo (or hands to Claude there).

⚠️ **This command diagnoses, it does not fix.** It is read-only with respect to the harness source. It only writes 复盘 into the target task's archive folder（`${TASK_DIR}/交付/复盘.md`）+ prints the digest. The actual spec edits happen later, in the auto-dev repo.

## User input

`$ARGUMENTS` — optional project path (defaults to the current working directory)；也可以附带指定要复盘的任务夹名（`docs/tasks/` 下的 `YYYYMMDD-中文短名`）。

## Steps

### 1. Locate + sanity check + 选定复盘对象

```bash
PROJ="${ARGUMENTS:-.}"
cd "$PROJ"
[ -d docs ] || { echo "❌ 这里没有 docs/，不是 auto-dev 跑过的项目目录"; exit 0; }
# 布局检测：v2 走任务档案；无标记走「老布局回退」（§2.5）
grep -q "auto-dev-layout: v2" docs/README.md 2>/dev/null && echo "LAYOUT=v2" || echo "LAYOUT=legacy"
```

**v2 布局下选定复盘对象任务**（老布局见 §2.5）：

```bash
# 候选：注册表里的任务（默认取最近一条 delivered；用户参数可指定任务夹名）
cat .auto-dev/tasks.yaml 2>/dev/null
ls -dt docs/tasks/*/ 2>/dev/null | head -5
```

确定后设 `TASK_DIR=docs/tasks/<夹名>`。如果用户想复盘多轮，逐夹遍历、digest 里注明每条证据出自哪轮。

### 2. Collect run metadata + artifacts（v2 路径）

```bash
# 运行档（尽力探测）
echo "mode/size/task-type:"; cat .auto-dev/state/routing.local.yaml 2>/dev/null; ls "$TASK_DIR/计划/lite-spec.md" 2>/dev/null && echo "(medium/lite)"; ls docs/01-设计/API契约.yaml 2>/dev/null && echo "(brownfield 迹象：契约已存在)"
# feat 分支改动
for r in $(python3 -c "import yaml;[print(x['path']) for x in yaml.safe_load(open('docs/02-计划/仓库拓扑.yaml')).get('repositories',[])]" 2>/dev/null); do
  echo "== $r =="; git -C "$r" log --oneline -20 2>/dev/null
done
```

⭐ **产物按 mtime 过滤（v0.9.4）**：判断"某产物目录本次有没有产出"（如 `$TASK_DIR/测试/视觉对比/`）时，**必须对照本次 run 的时间窗**（feat 分支首末 commit 时间）看文件 mtime / `git log -- <dir>`，别看见目录里全是旧文件名就下"本次零产物"的结论——上一批的产物会长住同一目录（v0.9.4 复盘 #5 就此误报"visual-verify 静默空转"，实际它跑了且产出了 diff.md）。v2 任务夹天然按轮隔离，这类误报大幅减少，但同一任务内多次重跑仍适用。

Read whichever of these exist (note any that are **missing** — a missing report is itself a signal):
- `$TASK_DIR/交付/交付报告.md` — overall outcome
- `$TASK_DIR/交付/验收报告.md` ⭐ — verifier verdicts (未达标/疑问/通过/无法验证) — the richest source of "做偏"
- `$TASK_DIR/测试/E2E报告/集成回归报告.md` — E2E 5-class results
- `$TASK_DIR/交付/阻塞登记.md` + `$TASK_DIR/交付/实施决策.md` — where it got stuck / what it assumed
- `$TASK_DIR/测试/安全审计.md`
- `$TASK_DIR/交付/进度日志.md`

### 2.5 老布局回退（目标项目无 v2 标记时）

目标项目 `docs/README.md` 缺 `auto-dev-layout: v2` 标记 → 按 ≤v0.9 固定路径读取。本节是老布局兼容白名单，允许出现老路径；复盘对象即"整个 docs/ 工作台的最近一轮"：

- 交付报告：`docs/05-交付/交付报告.md` <!-- 老布局兼容，白名单 -->
- 验收报告 ⭐：`docs/04-测试/验收报告.md` <!-- 老布局兼容，白名单 -->
- 集成回归报告：`docs/04-测试/集成回归报告.md` <!-- 老布局兼容，白名单 -->
- 阻塞/决策：`docs/05-交付/阻塞登记.md` + `docs/05-交付/实施决策.md` <!-- 老布局兼容，白名单 -->
- 安全审计：`docs/06-质量与安全/安全审计.md` <!-- 老布局兼容，白名单 -->
- 进度日志：`docs/05-交付/进度日志.md`；lite 迹象：`docs/02-计划/lite-spec.md` <!-- 老布局兼容，白名单 -->
- mtime 过滤示例目录：`docs/04-测试/视觉对比/` <!-- 老布局兼容，白名单 -->
- 复盘产物也写老位置：`docs/05-交付/复盘.md` <!-- 老布局兼容，白名单 -->

读完回到 §3 继续分析（分析与归因流程两种布局完全一致）。顺带提示用户：可跑 `/auto-dev:migrate-docs` 一次性迁到 v2。

### 3. Analyze across 4 dimensions

Pull concrete items (with evidence file:line) into:
- **做对了（别动）** — what worked; protect it from future regressions.
- **做偏 / 做错** — from 验收报告 未达标/疑问 + E2E failures + visual diffs. Each: 期望 / 实际 / 证据.
- **卡住 / 绕过** — from 阻塞登记 L0/L1 + 实施决策 默认假设. Each: 它绕过了什么、用什么兜底.
  - ⭐ **同根 L2 提示（v0.9.4）**：登记过的 L2 若与本次某条缺陷**同根源**（如都是 @DS 数据源穿透），显式标注"同根"并提示：该根源可能还有第三处未爆——建议对同类模式做一次全库 grep 扫描（v0.9.4 复盘：L2-ARGT-01 字典跨库噪音与"输入即新建分类"穿透同根，前者早已登记却没触发同类排查）。
- **体验毛刺** — not a bug, but friction worth smoothing.

### 4. ⭐ Map each issue → responsible harness component (the core of retro)

For every "做偏 / 卡住 / 毛刺" item, attribute it to the spec that should change, using this table:

| 症状 | 多半是谁的责任 | 改进落点（候选规则/闸）|
|---|---|---|
| 功能做偏（需求理解错） | requirements-analyst（PRD 验收标准不清）/ verifier（没抓住） | 收紧 PRD acceptance criteria / 给 verifier 补该类断言 |
| UI 与预期/现状差 | visual-verify / fullstack-implementer Step 2 | 原型清单逐项 / brownfield 现状基线对照 |
| UX 结构决策遭用户推翻（折叠/入口/配色/新交互） | requirements-analyst UX 必答类（v0.9.4 漏问）/ blocker-triage L2 边界 | 补 UX 必答类问题 / 收窄 L2 + `[UX-PENDING]` 置顶（注意：这类问题验收 gate 治不了——gate 验的是实现者自己的决策基准） |
| 改动连带回归（碰坏旧功能） | e2e-engineer Type 2 / verifier 类C | 加跨模块回归用例 / verifier 抽样重跑旧流程 |
| 用错 DB 方言/命名/ORM | recon（Step 0 漏扫）/ topology-probe | 补 recon 维度或拓扑真值勘验 |
| 卡住停太久 / 该停没停 | blocker-triage 分级 / done-check 断路器 | 调 L0/L1 边界、断路器轮数 |
| 前后端契约对不上 | architect API契约 / Phase-N-context 裁剪 | 契约补全 / 上下文指针 |
| 安全漏报 | architect x-extensions 前置 / security-auditor 清单 | 加 x-extension / 审计项 |
| 跑错了 size/task-type | 复杂度闸 / brownfield 自动探测信号 | 调探测信号或建议逻辑 |
| 原型已过时却被当真值 | brownfield 真值裁决 / verifier | 强化"新需求>现状>原型"裁决 |
| 环境/接线坏没被发现 | doctor 覆盖不足 | 加一条 doctor 检查项 |
| 任务档案/注册表/锁状态乱（v0.10） | brief 建档 §0.5 / run §0 锁队列 / delivery §D 回写 | 补建档字段 / 锁生命周期 / doctor check 19-20 |
| dispatch 模板漏注入/占位泄漏 | architect Phase-N-prompt / 主代理注入 | 占位符规范 / doctor check 11 |

If a symptom doesn't fit any row, attribute it to the nearest spec and say so — a novel failure class is itself a finding.

### 5. Write `${TASK_DIR}/交付/复盘.md` + print the portable digest

（老布局项目写老位置，见 §2.5。）The **digest** (a compact block at the top of the file AND echoed to screen) is what the user carries back to the auto-dev repo. Keep it self-contained (include the project path so Claude-in-harness can read deeper if needed).

```markdown
# 真实项目验证复盘 — <项目名> <日期由用户/参数提供>

> ⬇️ 复制下面这段「改进清单」回到 auto-dev 仓库，交给 Claude 落成规格修改。

## 📋 给 harness 的改进清单（portable digest）
- 项目路径：<绝对路径>（Claude 可直接读其 docs/ 深挖）
- 复盘任务：<TASK_ID> / docs/tasks/<夹名>（老布局则注明 legacy）
- 运行档：<mode> / <size> / <task-type>
- 跑到哪：✅完整 / ⛔卡在 <step>

| # | 症状（期望/实际） | 证据 | 责任 spec | 候选改进 |
|---|---|---|---|---|
| 1 | 列表应按更新时间倒序，实际创建时间 | 验收报告 AC-007 | requirements-analyst + verifier | PRD 显式写排序验收 + verifier 加排序断言 |
| 2 | … | … | … | … |

## ✅ 做对了（别动 / 防回归）
- …

## ⚠️ 做偏 / 做错
- [期望__ / 实际__ / 证据 <文件>]

## ⛔ 卡住 / 绕过（L0/L1）
- [<阻塞登记条目> → 兜底了什么 → harness 该怎么处理]

## 💢 体验毛刺
- …

## 🎁 惊喜（做对了的亮点）
- …
```

Then echo to the user:
```
✅ 复盘完成 → <TASK_DIR>/交付/复盘.md
📋 改进清单 <N> 条（做偏 K / 卡住 M / 毛刺 L）
下一步：把上面「改进清单」段落复制回 auto-dev 仓库，或在 auto-dev 仓库里说
        "读 <本项目路径>/<TASK_DIR>/交付/复盘.md，按改进清单落规格"
```

## Constraints

- **Read-only on the harness**; this command only writes 复盘.md into the target task's `交付/`（老布局项目写老位置，见 §2.5）. It must NOT edit any agent/skill/command spec — that step is interactive, back in the auto-dev repo.
- Every issue must carry **evidence (file:line / report section)** — no hand-waving, same bar as the rest of the harness.
- Be honest: list the surprises (what worked) too, so future changes don't regress them.
- If an artifact is missing (e.g. no 验收报告.md), say so explicitly — a missing gate is a finding (maybe the run skipped a step it shouldn't have).
