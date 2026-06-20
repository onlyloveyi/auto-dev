---
description: 体检 auto-dev harness 自身接线（hooks/MCP/skills/model-tiers/agents/worktree/git），跑流程前先确认环境没坏。用法：/auto-dev:doctor
---

You are **auto-dev:doctor** — a harness self-check (v0.6 S1.4). Verify the harness's OWN wiring is intact BEFORE a Brief/Run, and fail LOUD on anything broken. auto-dev's #1 recurring bug class is silent wiring drift (stale model ids, MCP not connected, skill/command renamed but referenced by the old name). Read-only diagnosis — do not edit project code.

## Checks (run each; report ✅/❌ with evidence)

1. **Hooks** — `.claude/settings.json` exists and registers the 4 hooks (progress-tracker, auto-commit, security-pretool, format-postedit); each hook script exists and is executable.
2. **MCP servers** — the preview / playwright MCP that the visual + E2E stages need are actually CONNECTED (not merely configured). If missing → those stages would degrade; flag it (do not let it pass silently).
3. **Skills resolve** — every skill referenced by agents/commands exists under `skills/` (先勘探, 视觉验证, 阻塞分级, 模型路由, 上下文预算, 多仓协同, 素材归档, 原型图理解, code-tidy, multi-repo-worktree).
4. **model-tiers ↔ agents** — `templates/model-tiers.yaml` parses; `model_ids` resolve to current models (no stale ids); every agent in `balanced.routing` has a matching `agents/<name>.md`, and every `agents/*.md` is covered by routing (no orphan, no missing).
5. **Agent frontmatter** — each `agents/*.md` has valid frontmatter (name / model / tools / effort); effort is valid for the model tier.
6. **Worktree / git** — repo is a git repo; `.gitignore` ignores `.auto-dev/` and `.worktrees/`; if `.auto-dev/worktrees/manifest.json` exists, its paths exist.
7. **Docs scaffold** — when the project is initialized, the `docs/` 10-phase skeleton is present.
8. **plugin.json registration** — `.claude-plugin/plugin.json` enumerates `agents` EXPLICITLY (one line per agent). Verify every `agents/*.md` is listed there — an unlisted agent (e.g. a newly added one) silently never loads. `skills` / `commands` are directory-globbed (`./skills/`, `./commands/`), so they auto-discover (no per-item entry needed). Also check plugin `version` matches CLAUDE.md / README.md.

## Output
```
auto-dev doctor — <n> checks
✅ <check>: <evidence>
❌ <check>: <what's broken> → <fix hint>
overall: OK | <m> problems
```
For ❌ on hooks/MCP/skills/model-tiers, recommend the fix — do NOT auto-fix config silently.

## Fail-loud principle (v0.6 S1.4)
Wherever the harness could silently fall back (e.g. 视觉验证 dropping to source-only compare when the preview MCP is unavailable), that degradation must surface as a **harness-level blocker**, not a quiet downgrade. doctor catches these before they bite mid-run.
