# auto-dev

> 全自动开发 harness — 需求文档 + 原型图 → 可交付代码 + 测试 + 视觉验证 + 安全审计 + PR
>
> 当前版本：**0.7.0** ｜ 详细架构见 [CLAUDE.md](./CLAUDE.md)

## 安装

```bash
claude plugin marketplace add ~/.claude/plugins/local/auto-dev
claude plugin install auto-dev@auto-dev
```

或在 Claude Code 会话里：

```
/plugin marketplace add ~/.claude/plugins/local/auto-dev
/plugin install auto-dev@auto-dev
```

后续升级：

```bash
claude plugin update auto-dev@auto-dev
```

## 快速开始（5 步）

```bash
# 1. 进入你的项目根
cd /path/to/your-project

# 2. 一键初始化（建中文目录骨架 + 自动归档已有素材 + 配 hooks + 探测 repo）
/auto-dev:init

# 3. （可选）init 已经把根目录里的素材归位；如还没放，按提示扔进 docs/00-需求/、docs/03-原型/

# 4. 启动 harness（balanced 模式默认）
/auto-dev:auto-dev "实现登录页面，需求见 docs/00-需求/原始需求.md，原型在 docs/03-原型/"

# 5. Brief 阶段对齐后回 confirm，Run 阶段不打扰你跑完
```

## 8 个 Slash 命令

| 命令 | 用途 |
|---|---|
| `/auto-dev:init` | 项目初始化（建中文目录骨架 + 智能素材归档 + 探测 repo） |
| `/auto-dev:auto-dev <需求>` | 端到端跑全流程（Brief → Run → 交付） |
| `/auto-dev:brief <需求>` | 只对齐，不实现；末尾自动生成精简项目级 CLAUDE.md |
| `/auto-dev:run` | 已 Brief 完跑实现 |
| `/auto-dev:status` | 看当前进度（阶段、worktree、blockers、commits） |
| `/auto-dev:cleanup` | 清理临时产物，保留代码和文档 |
| `/auto-dev:doctor` | harness 自检：hooks/MCP/skills/model-tiers↔agents/worktree（v0.6）|
| `/auto-dev:multi-repo-worktree` | 多仓建隔离 worktree（共用分支/复用依赖/错开端口/起服务验证）；手工工具，与流水线无关 |

## 10 个 Sub-agent

| Agent | 模型 | Effort | 角色 |
|---|---|---|---|
| 需求分析师 | Opus | xhigh | 读需求+原型，产 PRD/不确定项/词表 + **原型功能清单 yaml** |
| 架构师 | Opus | max | 数据库+API契约（含 **x-auth** 等 4 个安全 extension）+阶段切片+**Phase-N-context/prompt** |
| 拓扑探测 | Sonnet | medium | 扫 repo 结构 + **8 项真值勘验**（数据源/缓存/迁移/端口/profile/mock 漂移/登录加密/鉴权框架） |
| 工作树管理 | Sonnet | low | git worktree 编排 |
| **全栈实现** ⭐ | Opus | xhigh | 一个 Phase 一次端到端：先勘探→后端+单测→前端→视觉验证→联调 |
| E2E工程师 | Opus | **max** | Run 末尾跑 5 类集成回归（硬卡点 95%） |
| 调试工程师 | Opus | max | 测试/构建/视觉失败回流定位+修复 |
| 安全审计员 | Opus | max | OWASP Top 10 全代码扫 |
| 交付经理 | Sonnet | medium | 汇总+commit+(可选)PR |
| done-check ⭐ | Sonnet | medium | 每 Phase 完成判定闸：独立跑客观 done_criteria（v0.6）|

> 0.5 起把旧版「后端实现 || 前端实现 || 单测工程师」三 agent 并行合并为「全栈实现」单 agent — 见 [CLAUDE.md "历史教训" 一节](./CLAUDE.md#历史教训为什么合并到全栈实现单-agent)。

## 10 个 Skill

| Skill | 主要消费方 |
|---|---|
| **先勘探** ⭐ | 全栈实现 Step 0：grep 既有规范，输出 RECON.md |
| **视觉验证** ⭐ | 全栈实现 Step 2.4：Playwright 截图对比原型，原型清单缺一项不许 commit |
| **素材归档** ⭐ | init Step 3.5：扫描杂乱素材自动归到 `docs/<阶段>/` |
| 原型图理解 | 需求分析师 |
| 上下文预算 | 架构师 |
| 阻塞分级 | 全栈实现 / 调试工程师 |
| 多仓协同 | 工作树管理 / 交付经理 |
| 模型路由 | 主对话 Brief 阶段 |
| code-tidy | verify 段（E2E 前）：精简清理，不查 bug（v0.6）|
| multi-repo-worktree | 用户手工调用：多仓建 worktree + 起隔离环境（hotfix/并行调试），与流水线无关 |

## 项目目录约定（10 阶段中文 + 英文机房）

```
项目根/
├── backend/  front/             # 业务代码（不动）
├── docs/                        # 中文 — 项目交付物
│   ├── 00-需求/   01-设计/   02-计划/   03-原型/
│   ├── 04-测试/  (E2E用例/E2E报告/视觉对比)
│   ├── 05-交付/   06-质量与安全/
│   ├── 07-沟通管理/  08-验收与上线/  09-项目收尾/
├── .auto-dev/                   # 英文 — 机房内部，可整删
│   ├── state/  logs/  worktrees/  e2e/  artifacts/
└── .claude/                     # Claude Code 项目配置
```

## 设计理念

1. **两段式**：Brief 对齐 → Run 不打扰
2. **阻塞分级**：L0 才停，L1/L2 写清单继续
3. **单 agent 端到端**：一个 Phase 一次写完前后端 + 单测，避免跨 agent 信息丢失
4. **强制先勘探**：写代码前必须 grep 项目既有规范（DB 方言/命名/ORM/权限/前端栈/API 封装/i18n）
5. **强制视觉验证**：前端 commit 前必须 preview 截图对比原型，对齐度 < 80% 不许 commit
6. **中英分工**：`docs/` 中文（交付物） + `.auto-dev/` 英文（机房）
7. **多仓并行**：worktree 隔离 + OpenAPI 契约协调
8. **可观测**：自动 commit、进度追踪、artifacts 归档
9. **模型 Effort 分级**：按任务复杂度分配 max/xhigh/high/medium/low，不一刀切

## 目录结构（插件源码）

```
auto-dev/
├── .claude-plugin/      # marketplace.json / plugin.json
├── CLAUDE.md            # 总览（建议先读）
├── README.md            # 本文档
├── agents/              # 10 个 sub-agent
├── commands/            # 8 个入口命令
├── skills/              # 10 个 skill
├── hooks/               # 4 个事件钩子
├── scripts/             # 辅助脚本（含 migrate-to-v0.5.sh 升级工具）
├── templates/           # playwright.config / model-tiers / .gitignore.append / settings.json
├── output-styles/       # 中文专家输出风格
└── docs/                # 流程图、工件契约
```

## 版本历史

| 版本 | 主要改动 |
|---|---|
| **0.7.0** | **规模轴落地 medium/small（S2+S3）**：①`--size medium`（lite）—— 塌缩 Brief（主代理直接写 `lite-spec.md`：done_criteria+文件+1 风险，单 Phase）+ 单 全栈实现 + done-check + code-tidy + 安全审计(仅 diff) + 交付，**跳过 E2E 五类 / 全量 OWASP / 多 Phase 切片** ②`--size small`（passthrough）—— 不发 harness，产出 `/goal`-ready 完成条件 + 文件范围 ③复杂度闸：没传 `--size` 时「上下文预算」skill 按信号建议一档，Brief confirm 拍板 ④model-tiers `sizes:` 声明三档 brief/run/gates/skip ⑤合入 multi-repo-worktree 命令/skill（多仓建隔离 worktree，手工工具）；命令 7→8、skill 9→10。 |
| **0.6.0** | **规模轴 + 完成判定闸 + Pattern A(GLM) + doctor**（S0+S1）：①模型 id opus→4-8，且 agent frontmatter 改用 `opus/sonnet` token（model_ids 单一真源，根治漂移）②新增 `--size large/medium/small` 规模轴（正交于 `--mode`；medium/small 留 v0.7）③新增 `glm` 档 + `scripts/claude-glm.sh` 隔离 launcher（Pattern A：Brief 走桌面 Opus、Run 走 GLM 会话）+ CLAUDE 加 ultracode 用法 ④新增 `done-check` agent：每 Phase 独立跑客观 `done_criteria` 完成判定闸（FAIL→调试→重跑，断路器 3 轮→L1）⑤架构师产 Phase 依赖/文件归属矩阵 + Brief confirm 强制审 ⑥新增 `code-tidy` skill（verify 段精简，不查 bug）⑦新增 `/auto-dev:doctor` 自检 + 视觉验证失败吵闹不静默降级。命令 6→7、agent 9→10、skill 8→9。 |
| **0.5.14** | **第六轮 review — 全链路追踪发现 3 P0 + 5 死代码**：之前 5 轮只看主文件，没看 `hooks/` `scripts/` `mcp-configs/` `templates/` 实际内容。**P0**：①CLAUDE.md L77 多仓协同表里写「**repos.yaml** 拓扑」（0.5 已改名 `仓库拓扑.yaml`，0.5.0 升级时漏改）②CLAUDE.md L174 关键设计决策表写「写代码前 grep **7 大维度**」（0.5.13 已统一为 8 大但漏改这处）③skills/素材归档/SKILL.md 两处写「init 命令的 **Step 2.5**」，但 init.md 实际叫 **Step 3.5**（0.5.2 加 skill 时编号就错了，至今从未发现）。**死代码清理**：①删 `scripts/detect-repos.sh`（被拓扑探测 agent 自实现替代）②删 `scripts/setup-worktrees.sh`（被工作树管理 agent 自实现替代）③删 `templates/repos.yaml`（被 `docs/02-计划/仓库拓扑.yaml` 替代）④`scripts/verify-all.sh` + `mcp-configs/{filesystem,mysql,postgres}.json` 0 引用 → README 加「可选辅助工具」章节让它们不再是孤儿。 |
| **0.5.13** | **第五轮（最终）彻底交叉对比 — 修 8 个 P0 + 9 个 P1 共 17 处不一致**（之前 4 轮 review 都漏的根本原因：只看主文件没看周边）：**P0**：①run.md L100「调试 3 轮升 L0」与同文件 L59「标 L1」自相矛盾（0.5.12 改了 L59 漏 L100）②调试工程师.md L51+L65 仍写"标 L0" 与 L1 设计冲突 ③阻塞分级 SKILL L21 把"调试 3 轮"列入 L0 例子，与 commands 矛盾 ④commands/auto-dev.md 1.5 节成本 30%/10% ≠ CLAUDE.md/SKILL 的 45-50%/15% ⑤model-tiers.yaml economy 描述还是 30% ⑥CLAUDE.md L72/L175 + README.md L76 仍写「Step 2.5」（实际已统一 Step 2.4）⑦多仓协同 SKILL L120-129 还在用旧 0.4「后端实现 \\|\\| 前端实现 \\|\\| 单测工程师」三 agent 并行 dispatch（0.5.0 升级时遗漏的最严重 bug）。**P1**：⑧brief.md ✅ 输出框缺 3 个新产物（原型功能清单/Phase-N-context/Phase-N-prompt）⑨init.md「3 件事」实际 4 项 + 重复编号 ⑩cleanup.md 还用旧英文名 PRD/SCHEMA/AUDIT 等 ⑪视觉验证 SKILL 标题「4 步」实际 6 步 + L319「A.2.2/B.2.2」残留 ⑫先勘探 SKILL「7 大维度」实际 8 节 ⑬全栈实现 agent「7 类规范」 → 8 类（含原型隐式交互）⑭拓扑探测 description「7 类」实际 8 项（漏 4.8 鉴权框架）⑮CLAUDE.md/README.md/model-tiers 把拓扑能力描述同步为「8 项真值勘验」。 |
| **0.5.12** | **第四轮 review 修 1 个 P0 设计冲突 + 3 个 P1 完善**：①P0 修 L0/L1 误用：commands/auto-dev.md 把"调试工程师超 3 轮升 L0"改成"标 L1 + 本 Phase 这块未完成 + 继续下一 Phase"（**0.5.13 发现该 patch 不彻底，run.md/调试工程师.md/阻塞分级 SKILL 都漏改**）②P1 架构师强制 Phase-N-prompt 用 8 个标准 placeholder ③P1 成本估算 40% → 45-50% ④P1 视觉验证 skill 统一 Step 编号 |
| **0.5.11** | **agent/command description 字段同步 0.5.10 实际能力**（5 处过时描述修正）：①架构师"依赖图"→ 7 份产物（含 Phase-N-context/prompt + OpenAPI x-auth）②全栈实现"用 preview 截图"→ Playwright 优先/Preview 备选 + 原型清单缺一项不许 commit ③拓扑探测"3 项探测"→ 7 类真值勘验（mock baseUrl 漂移/登录加密 等）④brief.md 产物列表中文化 ⑤cleanup.md 路径中文化。提升 Claude Code 自动 dispatch 精度。|
| **0.5.10** | **review 同步 patch**：①CLAUDE.md / README.md 顶部版本号同步 ②CLAUDE.md 架构图 + README.md 9 agent 表 + skills/模型路由/SKILL.md balanced 表的 E2E effort `high → max`、拓扑探测 `low → medium` 同步 ③commands/auto-dev.md `Step 2.5 视觉验证 → Step 2.4`（与 agent 内部 Step 2 子步骤对齐）④视觉验证 skill 显式引用 `visual-check.mjs`（Phase 内调）和 `baseline-screenshots.mjs`（Phase 0 一次跑） — 修复 0.5.9 写了脚本但 skill 没引用的逻辑断链 |
| **0.5.9** | **0.5.8 内部一致性修订 + RFC#4 视觉验证持久化补强**（review 发现 9 P0 + 3 P1 + 1 P2）：①重写 commands/run.md 同步 0.5.8 流程（E2E 已挪 Run 末尾）②批修 v0.4 路径残留 8 处（SCHEMA.md/PHASES.md/QUESTIONS.md/openapi.yaml/UI_SPEC.md → 中文路径）③补 dispatch placeholder 规范 8 个（{{LAST_COMMIT}}/{{BLOCKER_COUNT}}/{{PHASE_NUM}} 等）④统一 MOCK_CONTRACT 路径为 `<frontend>/mock/MOCK_CONTRACT.md` ⑤调试工程师 tools 加 preview MCP（排查视觉 bug）⑥E2E 工程师 effort high → max（漏报后果严重）⑦拓扑探测 effort low → medium（4 项额外探测）⑧yq 命令兜底（python yaml 替代）⑨新增 baseline-screenshots.mjs 原型基线截图脚本 ⑩新增 visual-check.mjs 通用视觉检查脚本（替代每 Phase 自写） |
| **0.5.8** | **重大版本 — 基于 v0.5.3 实战 RFC 落地 7 项改进**：①拓扑探测加 mock/密码加密/端口/profile 真值探测 ②需求分析师产出原型功能清单 yaml（机器可消费）③架构师 OpenAPI 加 x-auth/x-input-validation/x-rate-limit/x-state-machine 安全契约前置 + 输出 Phase-N-context.md/Phase-N-prompt.md（上下文裁剪 + dispatch 模板化）+ 原型契约对照 ④先勘探加原型 HTML 静态分析 ⑤全栈实现 Step -1 前置检查 + BLOCKER 自检 + OpenAPI x-extensions 自动落地为注解 ⑥视觉验证升级为原型功能清单逐项硬性核对（缺一项不许 commit）⑦E2E 工程师从 Phase 内挪到 Run 末尾 + 扩为 5 类集成回归 + mock 状态契约。预计单项目省 2.5-4h + 避免 P0 安全返工。|
| **0.5.7** | **端到端验证过的** Playwright 登录脚本固化为 `templates/playwright-login.mjs` + 配置模板 `login.config.example.json`；统一登录走 Playwright（拿全 httpOnly cookies + localStorage，所有项目通用）；视觉验证/E2E工程师改为直接调脚本而非写一堆步骤 — 修复 0.5.6 设计缺陷（Preview 路径用 document.cookie 漏 httpOnly cookies）|
| **0.5.6** | 全栈实现/E2E工程师 tools 加 preview MCP 全套 + 视觉验证 skill 加 Playwright 兜底 + 登录后自动导出 storageState 给 E2E 复用 — 修复"sub-agent preview MCP 不可用导致视觉验证降级源码对比"的 bug |
| **0.5.5** | 拓扑探测加强制 datasource 真值探测 + 架构师 Step 0 锁定真值 — 修复"只看 README 推断 MySQL，实际跑 PG"导致 SCHEMA 全盘返工的根因 |
| **0.5.4** | 修复 `skills/模型路由/SKILL.md` 还停留在 0.4 旧 11 agent 表的 bug — 主对话会基于此误报"全栈实现走 Sonnet"，实际配置一直是 Opus + xhigh |
| **0.5.3** | auto-dev/brief 命令开头加环境自检 — 未 init / 顶层有杂乱素材时自动调用 `/auto-dev:init` |
| **0.5.2** | 新增「素材归档」skill — init 自动归位用户已有素材 |
| **0.5.1** | `.auto-dev/` 内部子目录回退英文（state/logs/worktrees/artifacts），避免中英混用风险 |
| **0.5.0** | 10 阶段中文 docs 目录 + 全栈实现单 agent + 视觉验证 + 先勘探 + brief 末尾自动生成精简 CLAUDE.md |
| **0.4.1** | model 字段去 `[1m]` 后缀 + effort 字段按任务分级 |
| **0.4.0** | 调试医生 → 调试工程师 命名工程化 |
| **0.3.x** | 11 agent 三 agent 并行实现（已废止） |

## 升级旧项目

`< 0.5` 的项目要升级到 `0.5+` 的中文目录：

```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/migrate-to-v0.5.sh"           # dry-run 预览
bash "$CLAUDE_PLUGIN_ROOT/scripts/migrate-to-v0.5.sh" --apply   # 真执行
```

## 可选辅助工具（用户手动调用，不在主流程内）

| 工具 | 路径 | 用途 |
|---|---|---|
| `verify-all.sh` | `scripts/verify-all.sh` | 对 `docs/02-计划/仓库拓扑.yaml` 里每个 repo 跑一次 build + test，做最终交付前的健康检查 |
| `up-all.sh` / `down-all.sh` | `scripts/` | E2E 跨 repo 启动 / 清理（多仓协同 skill 用，但用户也可手动跑）|
| `cleanup-worktrees.sh` | `scripts/` | 清理 git worktree（被 `/auto-dev:cleanup` 间接调用，用户也可独立跑） |
| `mcp-configs/postgres.json` | `mcp-configs/` | PostgreSQL MCP 模板，复制到项目 `.mcp.json` 后填连接串 |
| `mcp-configs/mysql.json` | `mcp-configs/` | MySQL MCP 模板（JeecgBoot 项目常用）|
| `mcp-configs/filesystem.json` | `mcp-configs/` | Filesystem MCP 模板（限定 AI 可读目录）|

> 这些是"可选层"工具，不参与默认 Brief→Run 流水线，不集成进 init/auto-dev/run 命令。需要时手动复制/跑。
