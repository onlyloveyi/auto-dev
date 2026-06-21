---
name: multi-repo-worktree
description: 项目下有多个独立 git repo（典型如前端 / 后端 / Python 各一个仓）时，一次性在项目根的 .worktrees/<task>/<repo>/ 下为每个 repo 创建隔离 worktree、共用同一个新分支名（从各 repo 的 default branch 建）、复用主仓库依赖（jar 硬链接 / venv 软链接 / pnpm store）、自动错开端口、写 .env.local 覆盖代理、追加 launch.json 配置、用 preview MCP 启动并验证整栈联通。按任务聚合所有相关 repo 的工作树到顶层一处，便于跨仓查询和清理。当用户提到「建 worktree」「多仓 worktree」「hotfix 分支」「开隔离环境」「线上紧急修复」「并行调试两套服务」「为某个 bug 在所有仓库同时开分支」，且项目目录下有多个 */.git 子目录时，主动使用这个 skill。不适用于单 monorepo（顶层 .git 跟踪所有代码）。
---

# multi-repo-worktree

为「一个项目，代码分散在多个独立 git repo」的场景，**一次性**把所有相关 repo 切到同一个新分支的隔离 worktree，并准备好可以**立即用 preview_start 跑起来**的运行时环境。

这是手工工具，跟 auto-dev 流水线无关。用户日常做 hotfix、并行调参、对比新旧版本时召唤它。

## 何时使用

✅ **触发场景**：
- 项目根有多个独立 git repo（每个子目录有自己的 `.git`），共同支撑一个产品
- 想做线上 hotfix，但不能动当前在跑的 dev 环境
- 想在所有相关仓上同时开同一个 feature/bug 分支
- 想跑两套互不干扰的环境对比（A/B 调参、新旧版本对比）

❌ **不适用**：
- 单 monorepo（顶层 `.git`、子目录无独立 `.git`）→ 一条 `git worktree add` 就够
- 只动一个 repo → 直接 `git worktree add`，无需走整套流程
- auto-dev 流水线驱动的场景 → 走 `agents/工作树管理.md` 那条 YAML 路

## 目录布局（核心设计）

**按任务聚合**——一个任务下所有相关 repo 的 worktree 都放在顶层 `.worktrees/<task>/` 下：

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

**关键认知**：
- `.worktrees/<task>/` 这个**外层目录**只是 `mkdir -p` 创建的**普通文件夹**，**顶层 git 完全不参与**（顶层有没有 .git 都行）
- 每个 repo 的 worktree 是**各自 repo 的 `git worktree add`** 命令创建的，只是目标路径**指向**了顶层的子目录
- 三个 worktree 各自独立、互不可见，git 上跟分别放在 `<repo>/.worktrees/` 完全等价

**为什么用这种布局**：
1. **任务视角聚合**——一个任务下所有 worktree 在一处，cd 一次就能跑遍三个 repo 状态
2. **跨仓引用相对路径短**——`../python/...` 比 `../../../python/.worktrees/<task>/...` 简洁
3. **批量清理一目了然**——`.worktrees/<task>/` 一个目录涵盖整个任务（实际删除仍要走 `git worktree remove` 走 git 元数据，但物理目录扫尾简单）
4. **.gitignore 管理简化**——只需要顶层（如果顶层是 git tracked）加一处 ignore，子 repo `.gitignore` 不用动

## 为什么不止是 `git worktree add`

光建 worktree 起不了服务。能跑起来的多仓隔离环境还需要：

1. **依赖复用**——避免在 worktree 里重装一遍几百 MB 的依赖
2. **端口分配**——避开正在跑的服务，否则端口冲突
3. **环境覆盖**——前端代理目标要指向新 worktree 的后端，不能还指主仓库后端
4. **launch.json 注册**——让 preview MCP 能用名字一键拉起
5. **健康验证**——`preview_start` 返回成功不等于服务真的可用

skill 把这套手工流程编排起来。理解每一步的 **why** 比死记步骤更重要——下面工作流里每个非显然的决策都有解释。

## 完整工作流

### Step 1：探测仓库拓扑

不要假设目录结构。在项目根跑：

```bash
find . -maxdepth 3 -type d -name ".git" | grep -v "node_modules\|\.worktrees" | head -10
```

每个 `<dir>/.git` 对应一个独立 repo。识别 repo 类型（决定后续依赖复用策略）：

| 标志文件 | 类型 | 依赖目录 |
|---|---|---|
| `package.json` + `vite.config.*` / `vue` / `react` | frontend (node) | `node_modules/` |
| `pom.xml` / `build.gradle` | backend (java) | `target/` (build 产物) |
| `requirements.txt` / `pyproject.toml` / `main.py` | python | `venv/` |

**探测各 repo 的 default branch**（worktree 的 base，不是用户当前所在的分支）：

```bash
cd <repo>
git symbolic-ref --short refs/remotes/origin/HEAD | cut -d/ -f2-
# 输出形如 master / main / develop
```

如果该命令失败（remote HEAD 没设置），回退到 `git branch --show-current`，并在结果里明确提示用户"用了当前分支作为 base，请确认"。

**不要**用 `git branch --show-current` 当默认 base——用户在主仓库可能 checkout 在某个 feature 分支调试，hotfix 应该从发布主线起，不从那个 feature 起。

**顶层 `.git` 跟流程无关**：哪怕顶层有空 init 的垃圾 .git，也**不需要**清理或动它。它对子 repo worktree 的创建毫无影响。

### Step 2：确认分支名 / 任务短名 / 端口

- **分支名**默认 `hotfix/<descriptor>`（如 `hotfix/production-fixes`、`hotfix/archive-extract-arm64`）。三个 repo 都用同一个新分支名，便于 git history 串联和 PR cross-link。
- **任务短名**（`<task>`，作为 `.worktrees/` 下的目录名）默认是分支名最后一段或一个 short slug（如 `hotfix-arm64`）。它是物理路径名，不影响功能。
- **端口分配**：扫现有占用，建议**紧贴**主仓库端口（如主仓库 backend 8190 → hotfix backend 8191），便于记忆。

```bash
lsof -nP -i -P 2>/dev/null | grep LISTEN | awk '{print $9}' | grep -oE '[0-9]+$' | sort -un
```

如果用户没明确指定，可以自己拍板默认值往下走，**完成后告诉用户用的什么**，他不满意再改名。**不要为命名问题反复打断用户**。

### Step 3：处理 `.gitignore`

`.worktrees/` 目录如果不 ignore，可能污染 `git status`，容易被 `git add .` 误纳入提交。

**关键判断**：哪些 git 仓库会"看到" `.worktrees/`？

- 如果顶层有有效 git 仓库（有 commit、跟踪文件），把 `.worktrees/` 加到**顶层** `.gitignore`
- 如果顶层是空 init 或无 .git（典型情况），子 repo 在自己的工作区里不可能看到 `<project-root>/.worktrees/`（它在子 repo 的工作区之外），**不需要**加 .gitignore

```bash
# 仅当顶层是有效 git 仓库时
if git -C <project-root> rev-parse HEAD >/dev/null 2>&1; then
  if ! grep -qE "^\.worktrees/?$" <project-root>/.gitignore 2>/dev/null; then
    printf "\n## worktree\n.worktrees/\n" >> <project-root>/.gitignore
  fi
fi
```

子 repo 的 `.gitignore` **不需要**改（这个布局下 worktree 在子 repo 工作区之外）。

### Step 4：并行创建 worktree

先用 `mkdir -p` 准备目标外层目录，然后**每个 repo 一条命令并行跑**（多个 Bash 调用塞在同一条消息里）：

```bash
mkdir -p .worktrees/<task>

# 三个并行
cd <project-root>/backend && git worktree add ../.worktrees/<task>/backend -b <branch-name> <base-branch>
cd <project-root>/front   && git worktree add ../.worktrees/<task>/front   -b <branch-name> <base-branch>
cd <project-root>/python  && git worktree add ../.worktrees/<task>/python  -b <branch-name> <base-branch>
```

`<base-branch>` 是 Step 1 探测到的该 repo 的 default branch（可能是 master / main / develop，三个 repo 不一定同名）。

**路径解释**：
- 命令在 `<project-root>/<repo>/` 里跑，`../.worktrees/<task>/<repo>` 相对就是 `<project-root>/.worktrees/<task>/<repo>/`——指到顶层 `.worktrees/` 下
- git worktree 接受任意物理路径，目标在子 repo 工作区之外完全 OK

**常见失败**：`fatal: a branch named '<branch>' already exists`。说明该 repo 之前留过同名分支但 worktree 没了。处理：要么 `git branch -D <branch>` 删旧分支再试，要么换分支名。

### Step 5：准备依赖（按 repo 类型分别处理）

**核心原则**：能复用主仓库的就复用，不重装。注意所有路径基于新布局（worktree 在 `.worktrees/<task>/<repo>/`）。

#### Frontend (node)

```bash
cd <project-root>/.worktrees/<task>/front
pnpm install   # 走 pnpm 全局 store，依赖以 symlink 落到 worktree 的 node_modules，分钟级
```

如果项目用的是 npm/yarn 而不是 pnpm，复用没那么自动，但 install 还是必要的。

#### Backend (Java/Spring Boot)

主仓库通常已经 `mvn package` 出 jar。用 **hardlink** 复用：

```bash
JAR_REL="<path-to-jar-relative-to-repo-root>"   # 如 jeecg-module-system/jeecg-system-start/target/foo.jar
SRC=<project-root>/backend/${JAR_REL}
DST=<project-root>/.worktrees/<task>/backend/${JAR_REL}
mkdir -p "$(dirname "$DST")"
ln "$SRC" "$DST"   # hardlink
```

**为什么 hardlink 而不是 symlink**：jar 几百 MB，hardlink 不占双倍空间且每个 worktree 看起来都有"自己的"jar；未来在 worktree 里 `mvn package` 会写新 inode，自动分裂，**不会污染主仓库**。symlink 会让 mvn 直接覆盖主仓库的 jar，那就毁了。

如果主仓库没有现成 jar、或用户改了 backend 代码需要重新编译，在 worktree 里 `mvn clean package -DskipTests`，时间几分钟。

#### Python

```bash
cd <project-root>/.worktrees/<task>/python
ln -s ../../../python/venv venv
```

注意相对路径：`<project-root>/.worktrees/<task>/python/` 到 `<project-root>/python/venv` 需要 `../../../python/venv`（向上三层到项目根，再进 python/venv）。

venv 体积大、和 OS/Python 版本强相关，**symlink 比 hardlink 合适**（venv 内部有大量小文件和符号链接）。如果用户改了 `requirements.txt`，需要时再单独建 worktree 自己的 venv。

### Step 6：环境覆盖

如果 frontend 主仓库的 `.env.development`（或类似）写死了主仓库 backend 端口，worktree 里的前端必须**指向新 backend 端口**，否则跨环境串了。

用 **`.env.development.local`** 覆盖。Vite 加载顺序：`.env.[mode].local` > `.env.[mode]` > `.env.local` > `.env`，且 `.env.*.local` 默认在前端 `.gitignore` 里（不会污染 git）。

```bash
cd <project-root>/.worktrees/<task>/front
sed "s|:<old-backend-port>|:<new-backend-port>|g" .env.development > .env.development.local
```

如果项目用别的端口写法（如 `localhost:8090` 没冒号前缀），调整 sed pattern。仔细 grep `.env.development` 找到真实模式。

如果是 React/Next/Nuxt 等其他框架，覆盖文件名和加载规则不同：
- Next.js：`.env.development.local`
- Nuxt 3：`.env`（无 mode-specific override）
- Create-React-App：`.env.development.local`

### Step 7：追加 `.claude/launch.json` 配置

读现有 `.claude/launch.json`，在 `configurations` 数组末尾追加新 entry。**复制主仓库对应服务的 entry，改三处**：

1. `name`：加后缀，如 `Backend (hotfix)`
2. `cwd`：改成新 worktree 相对路径（如 `.worktrees/<task>/backend`，**不是** `backend/.worktrees/<task>`）
3. `port` + 命令行里的 port 参数：改成新端口

如果服务有跨服务依赖参数（如 backend 启动参数里指定 python 服务地址），也要一并改成新端口：

```
-Dreview-service.workflow_xxx=http://127.0.0.1:<new-python-port>/python/xxx
```

如果 `.claude/launch.json` 不存在，就先创建一个空骨架（参考 preview_start 工具的说明）。

### Step 8：用 preview_start 并行启动三个服务

```
preview_start { name: "Backend (hotfix)" }
preview_start { name: "Python (hotfix)" }
preview_start { name: "Frontend (hotfix)" }
```

三个调用塞在一条消息里并行发。

### Step 9：等 backend 就绪（条件轮询，不要 sleep 固定时间）

Spring Boot 启动 30-60 秒。**不要 `sleep 60` 这种死等**，用条件轮询：

```bash
until lsof -nP -i :<backend-port> 2>/dev/null | grep -q LISTEN; do sleep 3; done
echo "BACKEND-LISTENING"
```

给个 120 秒超时上限，超了报错让用户看 logs。

### Step 10：健康验证

不能 `preview_start` 返回 success 就说"完成"。逐项验证：

1. **错误日志**：`preview_logs --level error` 看是否有 error/exception
2. **后端就绪标志**：`preview_logs --search "Started"` 看 Spring Boot 的 `Started XxxApplication in NN seconds`
3. **前端可访问**：`preview_screenshot` 截图，确认登录页 / 首页能渲染（说明 vite proxy 配置正确、能联到 backend）

任何一项有问题，回到对应 Step 排查。

### Step 11：输出汇总表

给用户一张清晰的表格，至少包含：

| 服务 | worktree 路径 | 分支 | 端口 | preview serverId |
|---|---|---|---|---|
| Backend (hotfix) | `.worktrees/<task>/backend/` | ... | 8191 | ... |
| Frontend (hotfix) | `.worktrees/<task>/front/` | ... | 3201 | ... |
| Python (hotfix) | `.worktrees/<task>/python/` | ... | 8892 | ... |

加上访问地址（如 `http://localhost:<frontend-port>/<base-path>/`）和接下来用户可以做什么的提示。

## 端口分配策略

**简单贪心法**（够用 99% 的场景）：

1. 主仓库现有 dev 服务端口 + 1（如 3200 → 3201）
2. 如果 +1 也被占（已经有 hotfix 在跑），继续 +1
3. **避开**：MySQL 3306、Redis 6379、PostgreSQL 5432、常见 dev 端口段（8080/3000/3001）—— 主仓库已经在用这些就跳到下一空闲段

紧贴的好处：用户能记住「主仓库是 3200/8190/8991，hotfix 是 3201/8191/8892」这种规律。

如果要彻底错开，用单独段（如 3300/8290/8893）。让用户拍板。

## 关键设计决策（why）

### 为什么 hardlink + symlink 而不是统一一种

- jar：单个大文件，hardlink 完美（不占空间 + 写时分裂）
- venv：海量小文件 + 内部 symlink，symlink 整个目录最经济
- node_modules：pnpm 已经自动用全局 store 做内容寻址了，调 `pnpm install` 比手动链接更标准

### 为什么三个 repo 用同一个分支名

便于 git history 串联（`git log --all --grep '<ticket>'` 能跨 repo 关联）、便于 PR cross-link、便于人脑记忆。**哪个 repo 实际有改动取决于 bug 性质**，没改动的 repo 保持 base 不动，commit/PR 时只动有改动的那个 repo。

### 为什么 base 用 default branch 而不是当前分支

hotfix 的本意是"基于线上发布点修复"。用户在主仓库可能 checkout 在某个 feature 分支调试，**不该影响** hotfix 的 base。default branch（origin/HEAD 指向的）是该 repo 的"主线"代名词，对绝大多数项目就是 master/main。

如果项目用 release 分支模式（`release/3.8.x`），那 hotfix 可能想基于 release 分支而不是 master——支持通过参数指定 `--base release/3.8.x`。

### 为什么布局是顶层 `.worktrees/<task>/<repo>/` 而不是 `<repo>/.worktrees/<task>/`

**任务视角 vs repo 视角**：

| 维度 | `<repo>/.worktrees/<task>/`（repo 视角） | `.worktrees/<task>/<repo>/`（任务视角） |
|---|---|---|
| 心智模型 | 每个 repo 各管各的 worktree | 一个任务下所有相关 repo 的 worktree 在一处 ⭐ |
| 跨仓引用 | `../../../<other-repo>/...`（3 层 ..） | `../<other-repo>/...`（1 层 ..）⭐ |
| 批量状态查询 | 要 cd 三处 | `for d in .worktrees/<task>/*/; do ...` 一次扫完 ⭐ |
| .gitignore | 三个 repo 各自加 | 顶层加一次（或顶层非 git 不用加）⭐ |
| hardlink jar 源路径 | `../../target/...`（短）✓ | `../../../<repo>/target/...`（稍长） |

`.worktrees/<task>/<repo>/` 在绝大多数维度上更优。git 上两种**完全等价**——worktree 物理路径不影响 git 行为。

### 为什么顶层 git 不参与

`git worktree add <path>` 只是把**当前 repo** 的某个 ref checkout 到 path。它**不需要** path 所在的目录是任何 git repo 的工作区。所以 `.worktrees/<task>/<repo>/` 这个外层 `.worktrees/<task>/` 只是普通文件夹，由几次子 repo 的 worktree 命令"凑"出来的层级。

顶层 .git（如果存在、不论是有效的还是空 init）跟整个流程**毫无关系**。

### 为什么自动启动而不是只 setup 完就停

用户的痛点是「想要一个能立刻用的并行环境」，不是「想要 3 个 worktree 目录」。完整启动 + 截图验证才是闭环。失败提前暴露比让用户自己起服务时再发现问题强。

## 失败场景与恢复

| 情景 | 处理 |
|---|---|
| `git worktree add` 报 `branch already exists` | `git branch -D <branch>` 删旧分支再试，或换分支名 |
| `git worktree add` 报 `<path> already exists` | 之前残留。`rm -rf .worktrees/<task>/<repo>` 后再试，或 `git worktree prune` |
| `pnpm install` 失败 | 多半是 Node 版本不对，让用户检查 `.nvmrc` |
| backend 启动后立即报错 | `preview_logs --level error`，常见：端口冲突 / 数据库连不上 / 配置文件缺失 |
| 前端登录页 404 或空白 | 检查 `.env.development.local` 的代理端口；检查 backend 实际端口 vs launch.json 配的端口 |
| 探测 default branch 失败（remote HEAD 未设置） | 回退到 `git branch --show-current`，并提示用户确认 base 是否合适 |

## 清理（任务做完后）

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

如果分支未合并未 push，**保留分支**只 remove worktree（用户后续可能还想回来继续）。

顶层 `.gitignore` 的 `.worktrees/` 那两行可以保留，对 git 无害。

## 重命名分支（中途想改名时）

worktree 不需要重建，只重命名分支即可：

```bash
for r in backend front python; do
  (cd $r && git branch -m <old-branch> <new-branch>)
done
```

worktree 物理目录名（`.worktrees/<task>/`）和分支名解耦，目录名不动也完全 ok——它只是磁盘路径。强行同步反而要停服务 + `git worktree move` + 改 launch.json，得不偿失。

## 与 auto-dev 其他能力的关系

- **不读** `docs/02-计划/仓库拓扑.yaml`，不依赖 auto-dev 流水线产物
- **不调用** `agents/工作树管理.md`，独立工作
- 与流水线的「多仓协议」（API 契约对齐、PR cross-link）正交：本 skill 只管物理建 worktree + 起服务（how），不管跨仓契约（why，由 `docs/01-设计/API契约.yaml` + 交付经理 cross-link 负责）
- 与 preview MCP（`mcp__Claude_Preview__preview_*`）强耦合——这是设计选择，因为 preview 是用户日常调试唯一靠谱的服务管理通道
