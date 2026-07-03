---
description: Health-check the auto-dev harness's own wiring (hooks/MCP/skills/model-tiers/agents/worktree/git); confirm the environment isn't broken before running a flow. Usage: /auto-dev:doctor
---

You are **auto-dev:doctor** — a harness self-check (v0.6 S1.4). Verify the harness's OWN wiring is intact BEFORE a Brief/Run, and fail LOUD on anything broken. auto-dev's #1 recurring bug class is silent wiring drift (stale model ids, MCP not connected, skill/command renamed but referenced by the old name). Read-only diagnosis — do not edit project code.

## Checks (run each; report ✅/❌ with evidence)

1. **Hooks** — `.claude/settings.json` exists and registers the 4 hooks (progress-tracker, auto-commit, security-pretool, format-postedit); each hook script exists and is executable.
2. **MCP servers** — the preview / playwright MCP that the visual + E2E stages need are actually CONNECTED (not merely configured). If missing → those stages would degrade; flag it (do not let it pass silently).
3. **Skills resolve** — every skill referenced by agents/commands exists under `skills/` (recon, visual-verify, blocker-triage, model-routing, context-budget, asset-archive, prototype-parse, code-tidy, multi-repo-worktree).
4. **model-tiers ↔ agents** — `templates/model-tiers.yaml` parses; `model_ids` resolve to current models (no stale ids); every agent in `balanced.routing` has a matching `agents/<name>.md`, and every `agents/*.md` is covered by routing (no orphan, no missing).
5. **Agent frontmatter** — each `agents/*.md` has valid frontmatter (name / model / tools / effort); effort is valid for the model tier.
6. **Worktree / git** — repo is a git repo; `.gitignore` ignores `.auto-dev/` and `.worktrees/`; if `.worktrees/manifest.json` exists, its paths exist.
7. **Docs scaffold** — when the project is initialized, the `docs/` 10-phase skeleton is present.
8. **plugin.json registration** — `.claude-plugin/plugin.json` enumerates `agents` EXPLICITLY (one line per agent). Verify every `agents/*.md` is listed there — an unlisted agent (e.g. a newly added one) silently never loads. `skills` / `commands` are directory-globbed (`./skills/`, `./commands/`), so they auto-discover (no per-item entry needed). Also check plugin `version` matches CLAUDE.md / README.md.

**Checks 9–17 below encode drift classes that survived multiple past review rounds — each is mechanically grep/count-checkable. Run them.**

9. **Dangling skill references** — grep `agents/` + `commands/` for skill invocations of form `plugin:name` (e.g. `ecc:santa-method`) or `anthropic-skills:pdf`; each must either exist under `skills/` or be declared in `plugin.json` dependencies. Known past leaks: `ecc:santa-method`, `anthropic-skills:pdf` (Claude Code's built-in `Read` reads PDF directly via `pages` — don't reference a non-existent pdf skill). ⭐ **Exception (v0.9.2)**: `ui-ux-pro-max` / `frontend-design` are **optional external enhancers** — NOT required; every reference must be phrased "装了就用、没装回落到内置 checklist" (graceful fallback, never a hard dependency). Don't flag them as dangling, but DO verify they're always optional-with-fallback.
10. **manifest.json single-sourced** — every reference to `manifest.json` uses the same path `.worktrees/manifest.json`; grep must find ZERO `.auto-dev/worktrees/manifest.json` (past leak: writers used `.worktrees/`, readers used `.auto-dev/worktrees/`).
11. **Placeholder inject completeness** — the dispatch bash in `commands/auto-dev.md` + `commands/run.md` injects ALL 8 placeholders that `agents/architect.md` declares (PHASE_NUM/PHASE_NAME/LAST_COMMIT/LAST_FRONT_COMMIT/BLOCKER_COUNT/DUE_BLOCKERS/BACKEND_WORKTREE/FRONT_WORKTREE), and none is a bare `${VAR}` with no extraction (would leak `{{...}}` verbatim into the agent prompt).
12. **RUNNING flag lifecycle** — `.auto-dev/RUNNING` has a **producer** (`touch` at Run entry, for ALL sizes incl medium/lite — not only in worktree-manager which lite skips) AND a **remover** (delivery-manager / cleanup). Zero producer → auto-commit hook never fires + `status` always shows "not in progress". Same discipline for `.auto-dev/IMPL-DONE` (Pattern A `--until impl` 切点标志): producer = `run --until impl`, remover = delivery-manager / cleanup.
13. **model-tiers effort coverage** — for EVERY mode (balanced/economy/glm), every agent in `routing` also has an entry in `effort`. (Check 4 only covers balanced.routing↔agents; this extends to all modes' effort blocks. Past leak: economy missing done-check.)
14. **sizes.run ⊆ agents/** — every name in `sizes.{large,medium}.run` is a real `agents/<name>.md`. Skills belong in `gates`, NOT `run`. (Past leak: `code-tidy`, a skill, was listed in run.)
15. **Count consistency** — the "N 个 Skill / N agent / N 命令" headings in CLAUDE.md + README.md match `ls skills/`, `ls agents/*.md`, `ls commands/*.md`. (Past leak: skill count said 10 after the multi-repo coordination skill was deleted.)
16. **No abolished agent names** — grep for dispatch refs `@后端实现` / `@前端实现` / `@单测工程师` and for these as **role names** in `docs/工件契约.md` (consumer/producer columns) + `docs/流程图.md` (nodes). They were abolished in 0.5 (merged into fullstack-implementer). ⚠️ Don't flag the legitimate non-agent uses: fullstack-implementer's own `Step 1：后端实现` / `Step 2：前端实现` (activity/step names) and the 历史教训 prose in CLAUDE.md / fullstack-implementer.md that *explains* the merge.
17. **fake-IP 代理检测（v0.9.4，环境类）** — 解析一个已知公网域名，落进 fake-IP 段即警告：
    ```bash
    ip=$(dig +short obs.cn-north-4.myhuaweicloud.com A | tail -1)
    case "$ip" in 198.1[89].*) echo "⚠️ fake-IP 代理（Clash 等 fake-ip 模式）：公网域名解析为 $ip";; esac
    ```
    命中 ≠ 环境坏（不算 ❌，标 ⚠️），但要提示两件事：①本机跑活体验收时，"按解析 IP 拦内网段"的 SSRF/下载防护会**误伤合法公网域名**（v0.9.4 复盘 #7：验收环境侥幸通过、用户 fake-IP 真机被拦）；②交付物若含此类防护，须已配可信域名白名单（见 security-auditor v0.9.4 红线）。

## Output
```
auto-dev doctor — <n> checks
✅ <check>: <evidence>
❌ <check>: <what's broken> → <fix hint>
overall: OK | <m> problems
```
For ❌ on hooks/MCP/skills/model-tiers, recommend the fix — do NOT auto-fix config silently.

## Fail-loud principle (v0.6 S1.4)
Wherever the harness could silently fall back (e.g. visual-verify dropping to source-only compare when the preview MCP is unavailable), that degradation must surface as a **harness-level blocker**, not a quiet downgrade. doctor catches these before they bite mid-run.
