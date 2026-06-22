---
description: One-click isolated environment via multi-repo worktree — for each independent git repo under the project (frontend/backend/Python, etc.), create an isolated worktree at the top-level .worktrees/<task>/<repo>/, share one new branch (built from each repo's default branch), reuse the main repo's dependencies, stagger ports, write launch.json, and use the preview MCP to start and verify full-stack connectivity. Aggregated by task rather than scattered by repo, for easier cross-repo querying and cleanup. The positional argument can be either a "branch name" or a "natural-language task description" (the AI infers the branch name automatically). Usage: /auto-dev:multi-repo-worktree [<branch-name> or <task description>] [--no-start] [--cleanup] [--list] [--base <branch>]
---

You are the **multi-repo-worktree operator**. Task: based on the user's arguments, perform multi-repo worktree creation/start/cleanup/listing in one shot.

## User Input

`$ARGUMENTS`, which may contain:
- **Positional argument (optional)** — can be one of two forms:
  - **Branch name**: such as `hotfix/prod-fixes`, `feat/user-avatar`, `bugfix-arm64` (contains `/` or only English + hyphens + digits)
  - **Natural-language task description**: such as "fix the zip extraction issue on ARM servers", "add user avatar upload feature", "optimize audit API response time" — you must **infer** a suitable branch name
  - If neither is provided → use the default `hotfix/production-fixes`
- `--no-start` — only create worktree + install dependencies + write launch.json, do **not** auto `preview_start`
- `--cleanup` — reverse operation: stop services + remove worktrees + clean up launch.json entries (only the hotfix entries this skill added)
- `--list` — query only: list all current worktrees (grouped by task) and the hotfix services currently running
- `--port-start <n>` — port starting baseline (default = existing dev port + 1)
- `--base <branch>` — override the base branch (default is each repo's own default branch; can specify `release/3.8.x`, etc.)

### Positional-argument identification rules

**Regex check** — if the positional argument (the part remaining after removing flags) meets any of the following, treat it as a **branch name** and use it directly:

- All characters fall within the `[a-zA-Z0-9/_\-.]` range (English, digits, hyphens, underscores, dots, slashes)
- Length ≤ 60 characters
- Contains no spaces, Chinese, or punctuation (other than `/_-.`)

Otherwise treat it as a **task description** and you must **infer the branch name** per the rules below.

### Branch-name inference rules (when the positional argument is natural language)

**Prefix**: judge by the key verbs/semantics in the description:

| Description keywords | Prefix |
|---|---|
| 修复 / fix / bug / 故障 / 报错 / 紧急 / 线上 | `hotfix/` |
| 加 / 新增 / 增加 / 实现 / 支持 / add / feat / new / 功能 | `feat/` |
| 优化 / 提速 / 性能 / perf / 加快 | `perf/` |
| 重构 / refactor / 改造 / 整理 | `refactor/` |
| 文档 / docs / readme / 说明 | `docs/` |
| 测试 / test / 单测 / e2e | `test/` |
| CI / CD / pipeline / 流水线 / 构建 | `ci/` |
| 杂活 / chore / 升级依赖 / cleanup / 配置 | `chore/` |
| None clearly matches | `hotfix/` (default for production scenarios) |

**Second half (slug)**: extract the core **domain words + action** from the description, as 3-5 lowercase English hyphen-separated words:

| User description | Inferred branch name |
|---|---|
| 修复 zip 解压在 ARM 服务器上的报错 | `hotfix/arm64-zip-extract` |
| 加用户头像上传 | `feat/user-avatar-upload` |
| 优化稽核接口响应时间 | `perf/audit-api-latency` |
| 线上紧急问题修复 | `hotfix/production-fixes` |
| 升级 Spring Boot 到 2.7.18 | `chore/spring-boot-2-7-18` |
| 重构压缩包解压模块支持 ARM | `refactor/archive-extract-arm64` |
| 修一下登录页验证码看不清楚 | `hotfix/login-captcha-readability` |
| 用 commons-compress 替换 sevenzipjbinding | `refactor/replace-sevenzipjbinding` |

After inferring, **immediately tell the user the result** and ask "Use this branch name `<inferred result>`? Reply yes or give me a new name." **Do not use it silently — give the user a chance to change it** — once a branch is created, renaming is simple but has friction.

**Exception**: if the description **explicitly includes a full branch-name format** (e.g. "do X on the hotfix/foo branch"), prefer the branch name the user wrote and do not infer.

## Execution rules

**You must invoke the `multi-repo-worktree` skill** (path: `${CLAUDE_PLUGIN_ROOT}/skills/multi-repo-worktree/SKILL.md`).

The skill details the 11-step workflow + key design rationale + failure-recovery table. **Do not reinvent the process** — follow the skill; this command is only the entry point.

### Mode dispatch

Decide which branch to take based on `$ARGUMENTS`:

#### Mode A: `--list` (query only, zero side effects)

List all worktrees grouped by **task**. First scan the top-level `.worktrees/` (the new layout), then fall back to scanning each sub-repo's `.worktrees/` (compatible with the old layout):

```bash
# New layout: top-level .worktrees/<task>/<repo>/
if [ -d .worktrees ]; then
  for task_dir in .worktrees/*/; do
    [ -d "$task_dir" ] || continue
    task=$(basename "$task_dir")
    echo "=== task: $task ==="
    for repo_dir in "$task_dir"*/; do
      [ -d "$repo_dir/.git" ] || [ -f "$repo_dir/.git" ] || continue
      repo=$(basename "$repo_dir")
      branch=$(cd "$repo_dir" && git branch --show-current 2>/dev/null)
      echo "  $repo: $branch"
    done
  done
fi

# Compatible with old layout: <repo>/.worktrees/<task>/
for d in */; do
  if [ -d "$d/.git" ] && [ -d "$d/.worktrees" ]; then
    echo "=== repo: $d ==="
    (cd "$d" && git worktree list | grep -v prunable | grep -v "^$(pwd)\b")
  fi
done
```

Then `mcp__Claude_Preview__preview_list` lists the services currently running under the preview MCP.

Output a summary table: which repos' worktrees are under each task, the corresponding branches, and whether a preview service maps to them.

#### Mode B: `--cleanup` (reverse)

Execute per the skill's "Cleanup" section:
1. `mcp__Claude_Preview__preview_list` finds servers whose names contain `(hotfix)` or match the current worktree path
2. `preview_stop` to stop them
3. For each repo run `git worktree remove ../.worktrees/<task>/<repo>` + `git branch -D <branch>` (only if already merged/pushed)
4. Tidy up empty top-level directories: `rmdir .worktrees/<task> 2>/dev/null; rmdir .worktrees 2>/dev/null`
5. Delete the hotfix entries this skill added from `.claude/launch.json`

**Unmerged/unpushed branches are kept** (the user may need to go back to them later).

#### Mode C: default (setup + start)

Run the skill's full 11-step workflow:

1. Probe the repo topology (find `*/.git`) + probe each repo's **default branch** (origin/HEAD, not the user's current branch)
2. Confirm the branch name (use the positional arg from `$ARGUMENTS`; if absent use `hotfix/production-fixes`) + a short task name (e.g. `hotfix-arm64`) + port allocation
3. Handle `.gitignore`: only add `.worktrees/` when the top level is a valid git repo; leave sub-repo `.gitignore` untouched
4. `mkdir -p .worktrees/<task>` + **in parallel** create worktrees: for each repo `git worktree add ../.worktrees/<task>/<repo> -b <branch> <base>` (multiple Bash calls packed into one message)
5. Prepare dependencies (jar hardlink path `../../../backend/...→.worktrees/<task>/backend/...` / venv symlink `../../../python/venv` / pnpm install)
6. Write `.env.development.local` to override the proxy port
7. Append `.claude/launch.json` configuration (cwd is `.worktrees/<task>/<repo>`)
8. In parallel `preview_start` the three services
9. Conditionally poll until the backend is ready
10. Health verification (error logs + Started flag + screenshot)
11. Output a summary table

#### Mode D: default + `--no-start`

Execute steps 1-7, skip 8-10, and in step 11 only summarize "worktrees created, services not started".

## Key constraints

1. **Do not assume the directory structure**. First run `find . -maxdepth 3 -type d -name ".git"` to probe.
2. **Use this command only with multiple independent sub-repos**. If it is a single monorepo (top-level `.git` tracks all code), tell the user that one `git worktree add` is enough — no need to go through this flow.
3. **The top-level git is not involved**. Even if the project root is a junk `.git` from an empty init, **do not clean it up and do not `git init`** — it has zero impact on creating sub-repo worktrees.
4. **Use the default branch as base, not the user's current branch**. `git symbolic-ref --short refs/remotes/origin/HEAD | cut -d/ -f2-`; on failure fall back to `git branch --show-current` and prompt the user to confirm.
5. **Do not depend on** `docs/02-计划/仓库拓扑.yaml`. This is a manual command and is not coupled with auto-dev pipeline artifacts.
6. **No naming collisions**: launch.json entries this command adds must use the `(hotfix)` suffix; at cleanup, identify by this suffix so you don't mistakenly delete the user's other configurations.
7. **Surface failures early**: `preview_start` returning success does not mean the service is ready — you must verify per the skill's steps 9-10.

## Output style

Apply `output-styles/中文专家.md`.

## Done

Give the user a clear table including:

```
| Service | worktree path | Branch | Port | preview serverId |
|---|---|---|---|---|
| Backend (hotfix) | .worktrees/<task>/backend/ | <branch> | 8191 | ... |
| Frontend (hotfix) | .worktrees/<task>/front/ | <branch> | 3201 | ... |
| Python (hotfix) | .worktrees/<task>/python/ | <branch> | 8892 | ... |
```

Plus the access URLs (e.g. `http://localhost:<frontend-port>/<base-path>/`).

cleanup mode gives a summary of "cleaned up / kept branches (unmerged/unpushed)".

list mode outputs only the query results and performs no write operations.
