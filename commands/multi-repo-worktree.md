---
description: 多仓 worktree 一键起隔离环境 — 为项目下每个独立 git repo（前端/后端/Python 等）在顶层 .worktrees/<task>/<repo>/ 下创建隔离 worktree、共用同一新分支（从各 repo 的 default branch 建）、复用主仓库依赖、错开端口、写 launch.json、用 preview MCP 启动并验证整栈联通。按任务聚合而非按 repo 散落，便于跨仓查询和清理。位置参数可以是「分支名」也可以是「任务自然语言描述」（AI 自动推断分支名）。用法：/auto-dev:multi-repo-worktree [<branch-name> 或 <任务描述>] [--no-start] [--cleanup] [--list] [--base <branch>]
---

你是 **multi-repo-worktree 操作员**。任务：根据用户参数，一键完成多仓 worktree 的创建/启动/清理/查询。

## 用户输入

`$ARGUMENTS`，可能包含：
- **位置参数（可选）**——可以是两种之一：
  - **分支名**：形如 `hotfix/prod-fixes`、`feat/user-avatar`、`bugfix-arm64`（含 `/` 或仅英文+短横线+数字）
  - **任务自然语言描述**：形如「修复 zip 解压在 ARM 服务器上的问题」「加用户头像上传功能」「优化稽核接口响应时间」——你需要**推断**出一个合适的分支名
  - 两者都没传 → 用默认 `hotfix/production-fixes`
- `--no-start` — 只建 worktree + 装依赖 + 写 launch.json，**不**自动 preview_start
- `--cleanup` — 反向操作：停服务 + 删 worktree + 清理 launch.json entries（仅删本 skill 加的 hotfix entries）
- `--list` — 只查询：列出当前所有 worktree（按任务分组）和正在跑的 hotfix 服务
- `--port-start <n>` — 端口起始基准（默认 = 现有 dev 端口 + 1）
- `--base <branch>` — 覆盖 base branch（默认为各 repo 自己的 default branch；可指定 `release/3.8.x` 等）

### 位置参数识别规则

**正则判别**——位置参数（去掉 flag 之后剩下的部分）符合下列任一条件，视为**分支名**直接使用：

- 全部字符在 `[a-zA-Z0-9/_\-.]` 范围内（英文、数字、短横线、下划线、点、斜杠）
- 长度 ≤ 60 字符
- 不含空格、中文、标点（除 `/_-.`）

否则视为**任务描述**，你需要按下面规则**推断分支名**。

### 分支名推断规则（位置参数是自然语言时）

**前缀**：根据描述里的关键动词/语义判断：

| 描述关键词 | 前缀 |
|---|---|
| 修复 / fix / bug / 故障 / 报错 / 紧急 / 线上 | `hotfix/` |
| 加 / 新增 / 增加 / 实现 / 支持 / add / feat / new / 功能 | `feat/` |
| 优化 / 提速 / 性能 / perf / 加快 | `perf/` |
| 重构 / refactor / 改造 / 整理 | `refactor/` |
| 文档 / docs / readme / 说明 | `docs/` |
| 测试 / test / 单测 / e2e | `test/` |
| CI / CD / pipeline / 流水线 / 构建 | `ci/` |
| 杂活 / chore / 升级依赖 / cleanup / 配置 | `chore/` |
| 都不明确 | `hotfix/`（线上场景默认） |

**后半段（slug）**：从描述里抽核心**领域词 + 动作**，3-5 个英文短横线分隔单词，全小写：

| 用户描述 | 推断分支名 |
|---|---|
| 修复 zip 解压在 ARM 服务器上的报错 | `hotfix/arm64-zip-extract` |
| 加用户头像上传 | `feat/user-avatar-upload` |
| 优化稽核接口响应时间 | `perf/audit-api-latency` |
| 线上紧急问题修复 | `hotfix/production-fixes` |
| 升级 Spring Boot 到 2.7.18 | `chore/spring-boot-2-7-18` |
| 重构压缩包解压模块支持 ARM | `refactor/archive-extract-arm64` |
| 修一下登录页验证码看不清楚 | `hotfix/login-captcha-readability` |
| 用 commons-compress 替换 sevenzipjbinding | `refactor/replace-sevenzipjbinding` |

推断完成后，**立即把推断结果告诉用户**，问"是否使用这个分支名 `<推断结果>`？回复 yes 或给我新名字"。**不要默默用，要让用户有机会改**——分支名一旦建好改名虽然简单但有摩擦。

**例外**：如果描述里**明确包含完整分支名格式**（如「在 hotfix/foo 分支上做 X」），优先用用户写的分支名，不用推断。

## 执行规则

**必须调用 `multi-repo-worktree` skill**（路径：`${CLAUDE_PLUGIN_ROOT}/skills/multi-repo-worktree/SKILL.md`）。

skill 里详细写了 11 步工作流 + 关键设计 why + 失败恢复表。**不要重新发明流程**——按 skill 走，本命令只是入口。

### 模式分发

根据 `$ARGUMENTS` 决定走哪个分支：

#### 模式 A：`--list`（只查询，副作用为零）

按**任务**分组列出所有 worktree。先扫顶层 `.worktrees/`（这是新布局），再 fallback 扫每个子 repo 的 `.worktrees/`（兼容老布局）：

```bash
# 新布局：顶层 .worktrees/<task>/<repo>/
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

# 兼容老布局：<repo>/.worktrees/<task>/
for d in */; do
  if [ -d "$d/.git" ] && [ -d "$d/.worktrees" ]; then
    echo "=== repo: $d ==="
    (cd "$d" && git worktree list | grep -v prunable | grep -v "^$(pwd)\b")
  fi
done
```

然后 `mcp__Claude_Preview__preview_list` 列出 preview MCP 当前在跑的服务。

输出汇总表：每个任务下有哪些 repo 的 worktree、对应分支、是否有 preview 服务对应。

#### 模式 B：`--cleanup`（反向）

按 skill 的「清理」一节执行：
1. `mcp__Claude_Preview__preview_list` 找出名字含 `(hotfix)` 或匹配当前 worktree 路径的 server
2. `preview_stop` 停掉
3. 对每个 repo 跑 `git worktree remove ../.worktrees/<task>/<repo>` + `git branch -D <branch>`（仅当已合并/已 push）
4. 扫尾顶层空目录：`rmdir .worktrees/<task> 2>/dev/null; rmdir .worktrees 2>/dev/null`
5. 从 `.claude/launch.json` 删本 skill 加的 hotfix entries

**未合并未 push 的分支保留**（用户后续可能还要回去）。

#### 模式 C：默认（setup + start）

走 skill 的完整 11 步工作流：

1. 探测仓库拓扑（找 `*/.git`） + 探测每个 repo 的 **default branch**（origin/HEAD，不是用户当前分支）
2. 确认分支名（用 `$ARGUMENTS` 的位置参数，没传则用 `hotfix/production-fixes`）+ 任务短名（如 `hotfix-arm64`）+ 端口分配
3. 处理 `.gitignore`：仅顶层是有效 git 仓库时加 `.worktrees/`；子 repo `.gitignore` 不动
4. `mkdir -p .worktrees/<task>` + **并行**创建 worktree：每个 repo `git worktree add ../.worktrees/<task>/<repo> -b <branch> <base>`（多个 Bash 调用塞同一条消息）
5. 准备依赖（jar hardlink 路径 `../../../backend/...→.worktrees/<task>/backend/...` / venv symlink `../../../python/venv` / pnpm install）
6. 写 `.env.development.local` 覆盖代理端口
7. 追加 `.claude/launch.json` 配置（cwd 是 `.worktrees/<task>/<repo>`）
8. 并行 `preview_start` 三个服务
9. 条件轮询等 backend 就绪
10. 健康验证（错误日志 + Started 标志 + 截图）
11. 输出汇总表

#### 模式 D：默认 + `--no-start`

执行 1-7 步，跳过 8-10，第 11 步只汇总"worktree 已创建，未启动服务"。

## 关键约束

1. **不要假设目录结构**。先 `find . -maxdepth 3 -type d -name ".git"` 探测。
2. **多个独立子 repo 才用这个命令**。如果是单 monorepo（顶层 `.git` 跟踪所有代码），告诉用户用 `git worktree add` 一次就够，不需要走这套。
3. **顶层 git 不参与**。哪怕项目根是个空 init 的垃圾 .git，**不要清理也不要 git init**——它对子 repo worktree 的创建毫无影响。
4. **base 用 default branch，不是用户当前分支**。`git symbolic-ref --short refs/remotes/origin/HEAD | cut -d/ -f2-`；失败时回退 `git branch --show-current` 并提示用户确认。
5. **不依赖** `docs/02-计划/仓库拓扑.yaml`。这是手工命令，不和 auto-dev 流水线产物耦合。
6. **不命名冲突**：本命令加的 launch.json entries 必须用 `(hotfix)` 后缀；cleanup 时按这个后缀识别才不会误删用户的其他配置。
7. **失败要早暴露**：preview_start 返回 success 不等于服务就绪，必须按 skill 第 9-10 步验证。

## 输出风格

应用 `output-styles/中文专家.md`。

## 完成

给用户一张清晰的表，包括：

```
| 服务 | worktree 路径 | 分支 | 端口 | preview serverId |
|---|---|---|---|---|
| Backend (hotfix) | .worktrees/<task>/backend/ | <branch> | 8191 | ... |
| Frontend (hotfix) | .worktrees/<task>/front/ | <branch> | 3201 | ... |
| Python (hotfix) | .worktrees/<task>/python/ | <branch> | 8892 | ... |
```

再加访问地址（如 `http://localhost:<frontend-port>/<base-path>/`）。

cleanup 模式给出"已清理 / 已保留分支（未合并未 push）"的汇总。

list 模式只输出查询结果，不执行任何写操作。
