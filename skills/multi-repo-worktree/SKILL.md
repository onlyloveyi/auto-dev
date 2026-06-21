---
name: multi-repo-worktree
description: When a project has multiple independent git repos (typically one each for frontend / backend / Python), create isolated worktrees for every repo at once under the project root's `.worktrees/<task>/<repo>/`, sharing the same new branch name (branched from each repo's default branch), reusing the main workspace's dependencies (jar hardlink / venv symlink / pnpm store), automatically offsetting ports, writing `.env.local` to override the proxy target, appending `launch.json` config, and starting and verifying full-stack connectivity via the preview MCP. Aggregates the worktrees of all related repos for a task in one top-level place for easy cross-repo querying and cleanup. Proactively use this skill when the user mentions "create worktree", "multi-repo worktree", "hotfix branch", "open an isolated environment", "urgent production fix", "debug two services in parallel", "open the same branch across all repos for a bug", and the project directory contains multiple `*/.git` subdirectories. Not applicable to a single monorepo (top-level `.git` tracking all code).
---

# multi-repo-worktree

For the scenario of "one project, code spread across multiple independent git repos", **at once** switch all related repos onto isolated worktrees of the same new branch, and prepare a runtime environment that can be **started immediately with preview_start**.

This is a manual tool, unrelated to the auto-dev pipeline. Users summon it for daily hotfixes, parallel tuning, or comparing old vs new versions.

## When to use

✅ **Triggering scenarios**:
- The project root has multiple independent git repos (each subdirectory has its own `.git`) that together support one product
- You want to do a production hotfix, but cannot disturb the dev environment currently running
- You want to open the same feature/bug branch across all related repos at once
- You want to run two non-interfering environments for comparison (A/B tuning, old vs new version comparison)

❌ **Not applicable**:
- A single monorepo (top-level `.git`, no independent `.git` in subdirectories) → a single `git worktree add` is enough
- Touching only one repo → run `git worktree add` directly, no need to go through the whole workflow
- auto-dev pipeline-driven scenarios → go through the YAML path in `agents/worktree-manager.md`

## Directory layout (core design)

**Aggregated by task** — all worktrees of the related repos for a task live under the top-level `.worktrees/<task>/`:

```
项目根/
├── .worktrees/
│   └── <task>/             ← 任务工作区（如 hotfix-arm64）
│       ├── backend/        ← backend repo 的 worktree
│       ├── front/          ← front repo 的 worktree
│       └── python/         ← python repo 的 worktree
├── backend/    ← 主工作区
├── front/      ← 主工作区
└── python/     ← 主工作区
```

**Key understanding**:
- The `.worktrees/<task>/` **outer directory** is just a **plain folder** created by `mkdir -p`; the **top-level git is not involved at all** (it doesn't matter whether the top level has a .git or not)
- Each repo's worktree is created by **each repo's own `git worktree add`** command; the target path simply **points into** a top-level subdirectory
- The three worktrees are independent and invisible to each other; on the git side this is completely equivalent to placing each under `<repo>/.worktrees/`

**Why this layout**:
1. **Aggregated by task** — all worktrees for a task are in one place; a single cd lets you sweep the status of all three repos
2. **Shorter cross-repo relative paths** — `../python/...` is more concise than `../../../python/.worktrees/<task>/...`
3. **Batch cleanup at a glance** — one `.worktrees/<task>/` directory covers the whole task (actual removal still goes through `git worktree remove` to handle git metadata, but the physical directory sweep is simple)
4. **Simpler .gitignore management** — only one ignore entry is needed at the top level (if the top level is git tracked); child repos' `.gitignore` need not be touched

## Why this is more than just `git worktree add`

Creating worktrees alone won't start the services. A multi-repo isolated environment that actually runs also needs:

1. **Dependency reuse** — avoid reinstalling hundreds of MB of dependencies inside the worktree
2. **Port allocation** — avoid services that are currently running, otherwise port conflicts
3. **Environment override** — the frontend proxy target must point at the new worktree's backend, not still the main workspace's backend
4. **launch.json registration** — so the preview MCP can bring it up by name with one click
5. **Health verification** — `preview_start` returning success does not mean the service is actually usable

The skill orchestrates this manual workflow. Understanding the **why** of each step matters more than memorizing the steps — every non-obvious decision in the workflow below has an explanation.

## Complete workflow

### Step 1: Probe the repo topology

Do not assume the directory structure. Run from the project root:

```bash
find . -maxdepth 3 -type d -name ".git" | grep -v "node_modules\|\.worktrees" | head -10
```

Each `<dir>/.git` corresponds to an independent repo. Identify the repo type (this decides the dependency reuse strategy downstream):

| Marker file | Type | Dependency directory |
|---|---|---|
| `package.json` + `vite.config.*` / `vue` / `react` | frontend (node) | `node_modules/` |
| `pom.xml` / `build.gradle` | backend (java) | `target/` (build output) |
| `requirements.txt` / `pyproject.toml` / `main.py` | python | `venv/` |

**Probe each repo's default branch** (the worktree's base — not the branch the user is currently on):

```bash
cd <repo>
git symbolic-ref --short refs/remotes/origin/HEAD | cut -d/ -f2-
# 输出形如 master / main / develop
```

If that command fails (remote HEAD is not set), fall back to `git branch --show-current`, and clearly tell the user in the result "used the current branch as the base, please confirm".

**Do not** use `git branch --show-current` as the default base — the user may have the main workspace checked out on some feature branch for debugging; a hotfix should branch from the release mainline, not from that feature.

**The top-level `.git` is irrelevant to the workflow**: even if the top level has a garbage empty-init .git, you **do not need** to clean it up or touch it. It has zero impact on creating the child repo worktrees.

### Step 2: Confirm branch name / task short name / ports

- **Branch name** defaults to `hotfix/<descriptor>` (e.g. `hotfix/production-fixes`, `hotfix/archive-extract-arm64`). All three repos use the same new branch name, for easy git history threading and PR cross-link.
- **Task short name** (`<task>`, used as the directory name under `.worktrees/`) defaults to the last segment of the branch name or a short slug (e.g. `hotfix-arm64`). It is a physical path name and does not affect functionality.
- **Port allocation**: scan existing usage, and recommend ports **close to** the main workspace's ports (e.g. main workspace backend 8190 → hotfix backend 8191) for easy memorization.

```bash
lsof -nP -i -P 2>/dev/null | grep LISTEN | awk '{print $9}' | grep -oE '[0-9]+$' | sort -un
```

If the user has not specified explicitly, you can pick a default and keep going, **then tell the user after the fact what you used**; rename if they are not satisfied. **Do not repeatedly interrupt the user over naming issues**.

### Step 3: Handle `.gitignore`

If the `.worktrees/` directory is not ignored, it can pollute `git status` and be mistakenly swept into a commit by `git add .`.

**Key judgment**: which git repos will "see" `.worktrees/`?

- If the top level has a valid git repo (has commits, tracks files), add `.worktrees/` to the **top-level** `.gitignore`
- If the top level is an empty init or has no .git (the typical case), the child repos cannot possibly see `<project-root>/.worktrees/` from their own workspace (it is outside the child repo's workspace), so **no** .gitignore is needed

```bash
# 仅当顶层是有效 git 仓库时
if git -C <project-root> rev-parse HEAD >/dev/null 2>&1; then
  if ! grep -qE "^\.worktrees/?$" <project-root>/.gitignore 2>/dev/null; then
    printf "\n## worktree\n.worktrees/\n" >> <project-root>/.gitignore
  fi
fi
```

The child repos' `.gitignore` **does not need** to change (in this layout the worktree is outside the child repo's workspace).

### Step 4: Create worktrees in parallel

First prepare the target outer directory with `mkdir -p`, then **run one command per repo in parallel** (multiple Bash calls in the same message):

```bash
mkdir -p .worktrees/<task>

# 三个并行
cd <project-root>/backend && git worktree add ../.worktrees/<task>/backend -b <branch-name> <base-branch>
cd <project-root>/front   && git worktree add ../.worktrees/<task>/front   -b <branch-name> <base-branch>
cd <project-root>/python  && git worktree add ../.worktrees/<task>/python  -b <branch-name> <base-branch>
```

`<base-branch>` is the repo's default branch probed in Step 1 (may be master / main / develop; the three repos need not share the same name).

**Path explanation**:
- The command runs inside `<project-root>/<repo>/`; `../.worktrees/<task>/<repo>` resolves to `<project-root>/.worktrees/<task>/<repo>/` — pointing into the top-level `.worktrees/`
- git worktree accepts any physical path; the target being outside the child repo's workspace is totally fine

**Common failure**: `fatal: a branch named '<branch>' already exists`. This means the repo previously left a branch of the same name behind but its worktree is gone. To handle it: either `git branch -D <branch>` to delete the old branch and retry, or pick a different branch name.

### Step 5: Prepare dependencies (handle per repo type)

**Core principle**: reuse the main workspace's dependencies wherever possible; do not reinstall. Note that all paths are based on the new layout (worktree at `.worktrees/<task>/<repo>/`).

#### Frontend (node)

```bash
cd <project-root>/.worktrees/<task>/front
pnpm install   # 走 pnpm 全局 store，依赖以 symlink 落到 worktree 的 node_modules，分钟级
```

If the project uses npm/yarn instead of pnpm, reuse is not as automatic, but install is still necessary.

#### Backend (Java/Spring Boot)

The main workspace has usually already `mvn package`d a jar. Reuse it with a **hardlink**:

```bash
JAR_REL="<path-to-jar-relative-to-repo-root>"   # 如 jeecg-module-system/jeecg-system-start/target/foo.jar
SRC=<project-root>/backend/${JAR_REL}
DST=<project-root>/.worktrees/<task>/backend/${JAR_REL}
mkdir -p "$(dirname "$DST")"
ln "$SRC" "$DST"   # hardlink
```

**Why hardlink instead of symlink**: the jar is hundreds of MB; a hardlink takes no double space and each worktree appears to have "its own" jar; later running `mvn package` inside the worktree writes a new inode and splits automatically, **without polluting the main workspace**. A symlink would let mvn overwrite the main workspace's jar directly — that would wreck it.

If the main workspace has no ready jar, or the user changed backend code and a rebuild is needed, run `mvn clean package -DskipTests` inside the worktree; it takes a few minutes.

#### Python

```bash
cd <project-root>/.worktrees/<task>/python
ln -s ../../../python/venv venv
```

Note the relative path: from `<project-root>/.worktrees/<task>/python/` to `<project-root>/python/venv` you need `../../../python/venv` (up three levels to the project root, then into python/venv).

A venv is large and strongly tied to the OS/Python version; a **symlink is more appropriate than a hardlink** (a venv has a lot of small files and internal symlinks). If the user changed `requirements.txt`, build the worktree its own venv separately as needed.

### Step 6: Environment override

If the frontend main workspace's `.env.development` (or similar) hardcodes the main workspace's backend port, the frontend inside the worktree must **point at the new backend port**, otherwise the environments cross-talk.

Override with **`.env.development.local`**. Vite load order: `.env.[mode].local` > `.env.[mode]` > `.env.local` > `.env`, and `.env.*.local` is in the frontend's `.gitignore` by default (will not pollute git).

```bash
cd <project-root>/.worktrees/<task>/front
sed "s|:<old-backend-port>|:<new-backend-port>|g" .env.development > .env.development.local
```

If the project uses a different port notation (e.g. `localhost:8090` without the colon prefix), adjust the sed pattern. Carefully grep `.env.development` to find the real pattern.

For other frameworks like React/Next/Nuxt, the override file name and loading rules differ:
- Next.js: `.env.development.local`
- Nuxt 3: `.env` (no mode-specific override)
- Create-React-App: `.env.development.local`

### Step 7: Append `.claude/launch.json` config

Read the existing `.claude/launch.json` and append a new entry at the end of the `configurations` array. **Copy the main workspace's entry for the corresponding service, and change three things**:

1. `name`: add a suffix, e.g. `Backend (hotfix)`
2. `cwd`: change to the new worktree's relative path (e.g. `.worktrees/<task>/backend`, **not** `backend/.worktrees/<task>`)
3. `port` + the port parameter in the command line: change to the new port

If the service has cross-service dependency parameters (e.g. the backend's startup args specify a python service address), change those to the new port as well:

```
-Dreview-service.workflow_xxx=http://127.0.0.1:<new-python-port>/python/xxx
```

If `.claude/launch.json` does not exist, first create an empty skeleton (refer to the preview_start tool's documentation).

### Step 8: Start the three services in parallel with preview_start

```
preview_start { name: "Backend (hotfix)" }
preview_start { name: "Python (hotfix)" }
preview_start { name: "Frontend (hotfix)" }
```

Put all three calls in one message and fire them in parallel.

### Step 9: Wait for the backend to be ready (conditional polling, do not sleep a fixed time)

Spring Boot takes 30-60 seconds to start. **Do not `sleep 60` style hard-wait**; use conditional polling:

```bash
until lsof -nP -i :<backend-port> 2>/dev/null | grep -q LISTEN; do sleep 3; done
echo "BACKEND-LISTENING"
```

Give it a 120-second timeout cap; if exceeded, raise an error and let the user look at the logs.

### Step 10: Health verification

You cannot call it "done" just because `preview_start` returned success. Verify item by item:

1. **Error logs**: `preview_logs --level error` to check for errors/exceptions
2. **Backend ready signal**: `preview_logs --search "Started"` for Spring Boot's `Started XxxApplication in NN seconds`
3. **Frontend reachable**: `preview_screenshot` to capture a screenshot, confirming the login page / home page can render (which means the vite proxy is configured correctly and can reach the backend)

If any item has a problem, go back to the corresponding Step to troubleshoot.

### Step 11: Output a summary table

Give the user a clear table, containing at least:

| 服务 | worktree 路径 | 分支 | 端口 | preview serverId |
|---|---|---|---|---|
| Backend (hotfix) | `.worktrees/<task>/backend/` | ... | 8191 | ... |
| Frontend (hotfix) | `.worktrees/<task>/front/` | ... | 3201 | ... |
| Python (hotfix) | `.worktrees/<task>/python/` | ... | 8892 | ... |

Add the access URL (e.g. `http://localhost:<frontend-port>/<base-path>/`) and hints about what the user can do next.

## Port allocation strategy

**Simple greedy approach** (good enough for 99% of scenarios):

1. Main workspace's existing dev service port + 1 (e.g. 3200 → 3201)
2. If +1 is also taken (a hotfix is already running), keep incrementing by 1
3. **Avoid**: MySQL 3306, Redis 6379, PostgreSQL 5432, common dev port ranges (8080/3000/3001) — if the main workspace is already using these, jump to the next free range

The benefit of staying close: the user can remember a pattern like "main workspace is 3200/8190/8991, hotfix is 3201/8191/8892".

If you want to offset thoroughly, use a separate range (e.g. 3300/8290/8893). Let the user decide.

## Key design decisions (why)

### Why hardlink + symlink instead of uniformly one type

- jar: a single large file; hardlink is perfect (no space + copy-on-write split)
- venv: a huge number of small files + internal symlinks; symlinking the whole directory is most economical
- node_modules: pnpm already does content-addressing via its global store automatically; calling `pnpm install` is more standard than manual linking

### Why the three repos use the same branch name

For easy git history threading (`git log --all --grep '<ticket>'` can correlate across repos), for easy PR cross-link, and for human memorization. **Which repo actually has changes depends on the nature of the bug**; repos with no changes stay on base unchanged, and at commit/PR time only the repo with changes is touched.

### Why base is the default branch rather than the current branch

The intent of a hotfix is "fix based on the production release point". The user may have the main workspace checked out on some feature branch for debugging, which **should not affect** the hotfix's base. The default branch (what origin/HEAD points to) is the stand-in name for the repo's "mainline"; for the vast majority of projects that is master/main.

If the project uses a release-branch model (`release/3.8.x`), then the hotfix may want to be based on the release branch rather than master — this is supported by specifying the base via the `--base release/3.8.x` parameter.

### Why the layout is top-level `.worktrees/<task>/<repo>/` instead of `<repo>/.worktrees/<task>/`

**Task view vs repo view**:

| 维度 | `<repo>/.worktrees/<task>/`（repo 视角） | `.worktrees/<task>/<repo>/`（任务视角） |
|---|---|---|
| 心智模型 | 每个 repo 各管各的 worktree | 一个任务下所有相关 repo 的 worktree 在一处 ⭐ |
| 跨仓引用 | `../../../<other-repo>/...`（3 层 ..） | `../<other-repo>/...`（1 层 ..）⭐ |
| 批量状态查询 | 要 cd 三处 | `for d in .worktrees/<task>/*/; do ...` 一次扫完 ⭐ |
| .gitignore | 三个 repo 各自加 | 顶层加一次（或顶层非 git 不用加）⭐ |
| hardlink jar 源路径 | `../../target/...`（短）✓ | `../../../<repo>/target/...`（稍长） |

`.worktrees/<task>/<repo>/` is better on most dimensions. On the git side the two are **completely equivalent** — the worktree's physical path does not affect git behavior.

### Why the top-level git is not involved

`git worktree add <path>` simply checks out some ref of the **current repo** at the path. It **does not require** the directory containing the path to be the workspace of any git repo. So the outer `.worktrees/<task>/` of `.worktrees/<task>/<repo>/` is just a plain folder, a hierarchy "assembled" by several child repo worktree commands.

The top-level .git (if it exists, whether valid or an empty init) is **completely unrelated** to the whole workflow.

### Why auto-start instead of just stopping after setup

The user's pain point is "wanting a parallel environment that works right away", not "wanting 3 worktree directories". Full startup + screenshot verification is the closed loop. Surfacing failures early is better than letting the user discover problems when they start the services themselves.

## Failure scenarios and recovery

| 情景 | 处理 |
|---|---|
| `git worktree add` 报 `branch already exists` | `git branch -D <branch>` 删旧分支再试，或换分支名 |
| `git worktree add` 报 `<path> already exists` | 之前残留。`rm -rf .worktrees/<task>/<repo>` 后再试，或 `git worktree prune` |
| `pnpm install` 失败 | 多半是 Node 版本不对，让用户检查 `.nvmrc` |
| backend 启动后立即报错 | `preview_logs --level error`，常见：端口冲突 / 数据库连不上 / 配置文件缺失 |
| 前端登录页 404 或空白 | 检查 `.env.development.local` 的代理端口；检查 backend 实际端口 vs launch.json 配的端口 |
| 探测 default branch 失败（remote HEAD 未设置） | 回退到 `git branch --show-current`，并提示用户确认 base 是否合适 |

## Cleanup (after the task is done)

```bash
# 1. 停服务
preview_stop <serverId-frontend>
preview_stop <serverId-backend>
preview_stop <serverId-python>

# 2. 删 worktree（已合并 / 已 push 后）。注意 git worktree remove 要在 repo 内跑，不是在 worktree 目录跑
cd <project-root>
for r in backend front python; do
  (cd $r && git worktree remove ../.worktrees/<task>/$r)
done

# 3. 扫尾顶层任务目录（worktree remove 后应该是空的）
rmdir .worktrees/<task> 2>/dev/null
rmdir .worktrees 2>/dev/null

# 4. 删分支（仅当已合并）
for r in backend front python; do
  (cd $r && git branch -D <branch-name>)
done

# 5. 从 .claude/launch.json 删 hotfix entries
```

If the branch is unmerged and unpushed, **keep the branch** and only remove the worktree (the user may want to come back and continue later).

The `.worktrees/` lines in the top-level `.gitignore` can be left in place; they are harmless to git.

## Renaming a branch (when you want to rename mid-way)

The worktree does not need to be rebuilt; just rename the branch:

```bash
for r in backend front python; do
  (cd $r && git branch -m <old-branch> <new-branch>)
done
```

The worktree's physical directory name (`.worktrees/<task>/`) is decoupled from the branch name; leaving the directory name untouched is totally fine — it is just a disk path. Forcing them in sync would instead require stopping the services + `git worktree move` + editing launch.json, which is not worth it.

## Relationship with other auto-dev capabilities

- **Does not read** `docs/02-计划/仓库拓扑.yaml`, and does not depend on auto-dev pipeline outputs
- **Does not call** `agents/worktree-manager.md`; works independently
- Orthogonal to the pipeline's "multi-repo protocol" (API contract alignment, PR cross-link): this skill only handles physically creating worktrees + starting services (the how), not cross-repo contracts (the why, handled by `docs/01-设计/API契约.yaml` + the delivery-manager cross-link)
- Strongly coupled with the preview MCP (`mcp__Claude_Preview__preview_*`) — this is a design choice, because preview is the only reliable service-management channel for the user's daily debugging
