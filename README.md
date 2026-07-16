# auto-dev

> 全自动开发 harness — 需求文档 + 原型图 → 可交付代码 + 测试 + visual-verify + 安全审计 + PR
>
> 当前版本：**0.10.1** ｜ 详细架构见 [CLAUDE.md](./CLAUDE.md)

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

# 3. （可选）init 已经把根目录里的素材归位；如还没放，系统级文档扔 docs/00-需求/参考/、原型素材扔 docs/03-原型/

# 4. 启动 harness（balanced 模式默认）
/auto-dev:auto-dev "实现登录页面，需求见 docs/00-需求/参考/原始需求.md，原型在 docs/03-原型/"

# 5. Brief 阶段对齐后回 confirm，Run 阶段不打扰你跑完
```

## 12 个 Slash 命令

| 命令 | 用途 |
|---|---|
| `/auto-dev:init` | 项目初始化（建 v2 目录骨架 + 智能asset-archive + 探测 repo；多仓项目 docs 独立成仓） |
| `/auto-dev:auto-dev <需求>` | 端到端跑全流程（Brief → Run → 交付） |
| `/auto-dev:brief <需求>` | 只对齐，不实现（起手建任务档案）；末尾自动生成精简项目级 CLAUDE.md |
| `/auto-dev:run` | 已 Brief 完跑实现（Run 互斥锁+排队自动接棒；加 `--until impl` 实现完即停） |
| `/auto-dev:accept` | Run 收尾段独立入口（Opus 会话：tidy+集成回归+安全+验收闭环+交付）；配 `--until impl` 做 Pattern A 切分（v0.9）|
| `/auto-dev:status` | 看全景进度（注册表：谁在跑/排队/等确认/已交付 + 锁心跳、worktree、commits） |
| `/auto-dev:cleanup` | 清理临时产物（锁/队列/任务机房），保留代码和 docs/ 档案 |
| `/auto-dev:doctor` | harness 自检：hooks/MCP/skills/model-tiers↔agents/worktree/布局标记/锁一致性（v0.6）|
| `/auto-dev:docs-consolidate` | 把 delivered 任务的增量需求规格整编进真值层 `产品需求现状.md`（按需人工触发，v0.10）|
| `/auto-dev:migrate-docs` | 老布局（≤v0.9 固定路径）docs/ 一次性迁移到 v2（真值层+任务档案，v0.10）|
| `/auto-dev:multi-repo-worktree` | 多仓建隔离 worktree（共用分支/复用依赖/错开端口/起服务验证）；手工工具，与流水线无关 |
| `/auto-dev:retro` | 真实项目跑完做复盘：收集产物 + 症状→责任 spec 映射，产出可带回 harness 的改进清单（v0.8）|

## 11 个 Sub-agent

| Agent | 模型 | Effort | 角色 |
|---|---|---|---|
| requirements-analyst | Opus | max | 读需求+原型，产 PRD/不确定项/词表 + **原型功能清单 yaml**（v0.10.1：唯一常态确认点——UX 决策必答 + 原始资料意图必答"照抄vs实现逻辑" + 验收环境三要素） |
| architect | Opus | max | 数据库+API契约（含 **x-auth** 等 4 个安全 extension）+阶段切片+**Phase-N-context/prompt**（v0.10.1：默认 auto-proceed，三类例外 `[ARCH]` 才升级；技术假设标 `[RECON-VERIFY]`） |
| topology-probe | Sonnet | medium | 扫 repo 结构 + **8 项真值勘验**（数据源/缓存/迁移/端口/profile/mock 漂移/登录加密/鉴权框架） |
| worktree-manager | Sonnet | low | git worktree 编排 |
| **fullstack-implementer** ⭐ | Opus | xhigh | 一个 Phase 一次端到端：recon→后端+单测→前端→visual-verify→联调 |
| e2e-engineer | Opus | **max** | Run 末尾跑 5 类集成回归（硬卡点 95%） |
| debugger | Opus | max | 测试/构建/视觉失败回流定位+修复 |
| security-auditor | Opus | max | OWASP Top 10 全代码扫 |
| **verifier** ⭐ | Opus | **max** | Run 末尾**黑盒需求验收**：对着需求把产品跑起来核验（未达标/疑问/通过/无法验证），不审代码、禁改代码（v0.8；v0.10.1 加 E 类不伪造横切断言）|
| delivery-manager | Sonnet | medium | 汇总+commit+(可选)PR+**完成把握度清单**（逐需求 5 维%+证据类型+<80% 置顶，v0.10.1） |
| done-check ⭐ | Sonnet | medium | 每 Phase 完成判定闸：独立跑客观 done_criteria（v0.6）|

> 0.5 起把旧版「后端实现 || 前端实现 || 单测工程师」三 agent 并行合并为「fullstack-implementer」单 agent — 见 [CLAUDE.md "历史教训" 一节](./CLAUDE.md#历史教训为什么合并到fullstack-implementer单-agent)。

## 9 个 Skill

| Skill | 主要消费方 |
|---|---|
| **recon** ⭐ | fullstack-implementer Step 0：grep 既有规范，输出 RECON.md |
| **visual-verify** ⭐ | fullstack-implementer Step 2.4：Playwright 截图对比原型，原型清单缺一项不许 commit |
| **asset-archive** ⭐ | init Step 3.5：扫描杂乱素材自动归位（需求类 → 活动任务 `${TASK_DIR}/需求/` 或 `docs/00-需求/参考/`，原型 → `docs/03-原型/`） |
| prototype-parse | requirements-analyst |
| context-budget | architect |
| blocker-triage | fullstack-implementer / debugger |
| model-routing | 主对话 Brief 阶段 |
| code-tidy | verify 段（E2E 前）：精简清理，不查 bug（v0.6）|
| multi-repo-worktree | 用户手工调用：多仓建 worktree + 起隔离环境（hotfix/并行调试），与流水线无关 |

## 项目目录约定 v2（真值层 + 任务档案 + 英文机房）（v0.10）

```
项目根/
├── backend/  front/             # 业务代码（不动）
├── docs/                        # 中文 — 分两层
│   ├── README.md                # 导航 + <!-- auto-dev-layout: v2 --> 标记
│   ├── 00-需求/                 # 真值层：产品需求现状.md · 领域词表.md · 参考/
│   ├── 01-设计/                 # 真值层：API契约.yaml · 数据库全貌.md · 技术决策.md
│   ├── 02-计划/仓库拓扑.yaml    # 真值层：topology-probe 维护
│   ├── 03-原型/ 07-沟通管理/ 08-验收与上线/ 09-项目收尾/   # 用户目录
│   └── tasks/                   # 任务档案层（一轮 = 一夹）
│       └── <YYYYMMDD-中文短名>/  # = TASK_DIR：任务卡.md + 需求/ 计划/ 测试/ 交付/
├── .auto-dev/                   # 英文机房：tasks.yaml 注册表 · run.lock/ · queue/
│                                #   · tasks/<TASK_ID>/ · state/credentials.yaml
└── .claude/                     # Claude Code 项目配置
```

- **任务双名**：档案夹 `YYYYMMDD-<中文短名>`（给人）；`TASK_ID=YYYYMMDD-<english-slug>`（分支/机房）；dispatch prompt 一律显式带 `TASK_ID` + `TASK_DIR`
- **并发**：Brief 可并发（任务夹天然隔离）；Run 互斥——锁被占则排队，锁释放且为队头时自动接棒；心跳超 30 min 判僵死可 `--force` 接管
- **docs 独立仓**（多仓项目）：项目根非 git 仓时 `git -C docs init`，每次回写一个 commit 可回滚

## 设计理念

1. **两段式**：Brief 对齐 → Run 不打扰
2. **blocker-triage**：L0 才停，L1/L2 写清单继续
3. **单 agent 端到端**：一个 Phase 一次写完前后端 + 单测，避免跨 agent 信息丢失
4. **强制recon**：写代码前必须 grep 项目既有规范（DB 方言/命名/ORM/权限/前端栈/API 封装/i18n）
5. **强制visual-verify**：前端 commit 前必须 preview 截图对比原型，对齐度 < 80% 不许 commit
6. **中英分工**：`docs/` 中文（交付物） + `.auto-dev/` 英文（机房）
7. **多仓并行**：worktree 隔离 + OpenAPI 契约协调
8. **可观测**：自动 commit、进度追踪、artifacts 归档
9. **模型 Effort 分级**：按任务复杂度分配 max/xhigh/high/medium/low，不一刀切
10. **黑盒需求验收**（v0.8）：写+审之外加独立 `verifier` 角色——对着需求把产品跑起来核验，拦"功能做偏"，只读不改代码
11. **增量友好**（v0.8）：greenfield/brownfield 双轴；给已建项目加功能复用拓扑/契约、只设计 delta，真值取"新需求 + 当前 app"而非可能过时的老原型
12. **真值分层 + 任务档案**（v0.10）：docs = 真值层（累积演进）+ `docs/tasks/<任务>`（一轮一夹隔离档案）；Run 锁+排队自动接棒；多仓项目 docs 独立成仓；凭据一律出 docs 入 `.auto-dev/state/credentials.yaml`
13. **Brief 单确认 + 例外升级**（v0.10.1）：唯一常态确认点在需求层（含验收环境三要素硬前置）；architect 默认 auto-proceed、三类例外定向升级；交付自动附「完成把握度清单」（逐需求信心% + 证据类型）

## 目录结构（插件源码）

```
auto-dev/
├── .claude-plugin/      # marketplace.json / plugin.json
├── CLAUDE.md            # 总览（建议先读）
├── README.md            # 本文档
├── agents/              # 11 个 sub-agent
├── commands/            # 12 个入口命令
├── skills/              # 9 个 skill
├── hooks/               # 4 个事件钩子
├── scripts/             # 辅助脚本
├── templates/           # playwright.config / model-tiers / .gitignore.append / settings.json
├── output-styles/       # 中文专家输出风格
└── docs/                # 流程图、工件契约
```

## 版本历史

| 版本 | 主要改动 |
|---|---|
| **0.10.1** | **Brief 单确认 + 例外升级 + 完成把握度清单（采购方案生成 18 条整改真机复盘落规格）**：delivered 后真机黑盒验收 + 真实使用又抓出 4 类问题，且印证用户两条建议。①**Brief 单确认（用户建议②）**——唯一常态确认点前移到**需求层**（模型档/size/不确定项/验收环境三要素一起拍）；architect 默认 auto-proceed，仅三类例外 `[必答][ARCH]` 定向升级（交互形态 UX/推翻收窄需求假设/高风险面，禁自判"惯例内"——PG-15"抄文字vs做计算器"被自判非 UX 拍板型正是要拦的）；**配闸 A**：requirements-analyst「原始资料意图必答」（给了 excel/公式/样本 → 照抄产物 vs 实现其逻辑必答 + 验收标准必须可证伪，PG-15 首因在需求层）；技术假设（"后端是否校验"）标 `[RECON-VERIFY]` 交 **recon 新维度 11 跨端写入校验一致性**代码证据裁决（PG-10 @Pattern 400 用户 confirm 判不了）。②**完成把握度清单（用户建议①）**——delivery-manager 标准交付物：逐需求 5 维综合% + 证据类型（活体/单测/代码核/仅结构，仅结构不计通过）+ <80% 置顶 + 环境限制诚实栏。③**不伪造横切断言**——verifier E 类逐生成/检索路径注入（无来源场景断言不编造事实/不谎称来源 + 有来源抽样回溯）+ requirements-analyst 验收标准第④类边界项（R-04 局部化致"AI 汇总编造 58.8 万"漏网）。④**异步竞态**——e2e Type2 加竞态用例（用户选用未确认→切走→后台完成→切回不被覆盖，正反两向）+ fullstack 异步回填红线（后台写用户可编辑字段前查用户态、采纳/编辑即落库）。⑤**验收环境三要素硬前置**——账号/可写DB/外部key 在 Brief confirm 逐项**核验存在性**，缺项红字预标「无法验证」（复盘 #6 白跑一轮）。⑥verifier 算法/公式类需求手法：独立重推预期值+边界真跑，硬需求可并行多路独立复核（6 路复核 6 算法 0 漏的实战惊喜固化）。 |
| **0.10.0** | **docs 真值分层 + 任务档案 + Run 锁队列 + docs 独立仓**：真实项目 4 轮后 docs 现场审计发现——固定文件名互相覆盖、4 种临场归档命名并存、全量真值缺失、双窗口并发相撞、多仓 docs 无版本控制、凭据明文落 docs。①**docs 分两层**——真值层（产品需求现状/领域词表/API契约/数据库全貌/技术决策/仓库拓扑，永远代表系统现状、累积演进）+ `docs/tasks/<YYYYMMDD-中文短名>/` 任务档案层（任务卡 + 需求/计划/测试/交付，一轮一夹天然隔离，04/05/06 目录退役）；任务双名（中文档案夹给人 + 英文 TASK_ID 给分支/机房）+ 所有 dispatch prompt 显式注入 `TASK_DIR`，agent 自持身份不从共享文件反查。②**Run 互斥锁+排队**——`.auto-dev/run.lock/`（mkdir 原子 + owner/taskdir/heartbeat）+ `queue/` 排队票轮询、锁释放且为队头时**自动接棒开跑**；心跳超 30 min 判僵死提示 `--force` 接管；取代单例 RUNNING/current-task 标志；注册表 `.auto-dev/tasks.yaml` 管全任务状态（briefing→confirmed→queued→running→delivered/aborted），status 命令改注册表全景。③**delivery 真值层机械回写**——数据库全貌合并行、领域词表逐词追加、任务索引/注册表更新，禁重写全文；新命令 **`/auto-dev:docs-consolidate`**（产品需求现状按需整编，带 consolidated-through 水位）+ **`/auto-dev:migrate-docs`**（老布局一次性迁移，无法判归属进 `_未归档/` 绝不猜）。④**docs 独立仓**——多仓项目根非 git 仓时 `git -C docs init`，Brief 建档/delivery 回写/consolidate 各提交一次，写坏可回滚；hooks 改锁驱动（无锁不动作、进度日志入任务夹、docs 仓顺带提交）。⑤**凭据出 docs**——验收账号/密码唯一合法存放处 `.auto-dev/state/credentials.yaml`；RECON.md 只留 worktree。命令 10→**12**。 |
| **0.9.4** | **UX 拍板权前置 + UX 可枚举核验 + 邻接冒烟（采购稽核规则生成 A+B 复盘落规格）**：交付后功能验收 12/12 真行为全过，用户却对 UI/UX 三轮返工——折叠默认收起/紫竖条/自创"先预览后应用"草稿块全是 run 自主拍的**产品意图型 UX 板**，且下游 gate 拿实现者自己的决策当验收基准（流水线自洽闭环，验得越认真越通不过用户）。①**UX 拍板权前置**——requirements-analyst 加「UX 决策必答类」（新功能曝光层级/模糊交互语句解读/新增强调色→选项式 Brief 问用户）；blocker-triage 把这几类**排除出 L2**：Run 中仍不打扰，查 Brief 答案→没问过则**不发明、取既有样板最保守等价物**+记 `[UX-PENDING]`；delivery-manager **交付报告置顶「UX 决策待确认」**；architect 禁在切片中发明新交互。②**UX 可枚举核验**——visual-verify 加**同页组件一致性对照**（同表单同类控件同源同款、下拉真点开看有没有选项）+ **D 类 UX 启发式清单**（空态引导/必填死胡同/入口≤1 击可见/配色纪律/贴边遮挡/操作反馈，有无原型都跑）；verifier 同清单逐项出 AC；PRD 验收标准强制含空态/死胡同项。③**recon 维度 10**——字典/下拉组件数据源归属（恒查主库的封装组件如 JDictSelectTag 在 @DS 子库模块禁用）。④**邻接冒烟**——e2e Type2 对被改页面**所有可点交互（含未改动旧按钮）**各真实点击一次断言无 5xx（抓"输入即新建分类"类带病存量交互）。⑤**环境兼容**——security-auditor 红线"SSRF 纯 IP 黑名单不过审、须配可信域名白名单"（fake-IP 代理会把公网域名解析成 198.18.x 误拦）；doctor check 17 检测 fake-IP 代理。⑥**retro 自修**——产物按 mtime 过滤（防"零产物"误报）+ 同根 L2 提示。 |
| **0.9.3** | **验收验真实行为、消灭"假绿"（真实项目复盘落规格）**：交付后用户实用中发现 3 条"验收报告判通过、实际未达标"（消息没落库/抽取退化/过滤开关没传正文路径），根因是验了**结构/接线/空库**没验**真实数据×真实目标环境的行为**。①**verifier 验真实行为**——持久化类**回真库查行**（msg_count>0）、抽取/LLM 类**喂真实输入断言产出**；新增判定 **"无法验证（环境受限/仅结构）"** 与"未达标"一样挡交付，绝不把"跑不出错"当通过；加**看门狗+增量落盘**（浏览器卡死自救降级到 API 级、验一条即落盘）。②**e2e Type3 打真库克隆**——brownfield 迁移回放到**真实目标库的克隆**而非空库（`CREATE TABLE IF NOT EXISTS` 对存量表是 no-op、掩盖 schema 分叉）；报告区分"真实行为 vs 仅结构"。③**recon 维度 9**——brownfield 对真库探已存在目标表的**列定义分叉**（过窄 varchar/NOT NULL 无默认/类型不符）。④**topology-probe** 标 `env_gating`（开关/网关本环境空→该功能不可测）+ `migration_watermark`（各环境迁移水位差）。⑤**done-check file-scope 基线**改 **Phase off-vertex**（非 `develop`，修波次串行误报）。⑥**worktree 顶层绝对路径**（修相对路径嵌套进仓内）。⑦有登录即在 **Brief 把可登录测试账号作为 `[必答]`**。 |
| **0.9.2** | **需求就绪闸（模糊需求先澄清）+ UI 设计质量/风格一致**：①**需求就绪闸**——requirements-analyst(opus/max) 判"需求就绪度"+ 把关键 `[必答]` 模糊点做成"问题+选项+默认"；`NEEDS-CLARIFY` 时主 agent 在 architect 切片**之前**用 `AskUserQuestion` 主动澄清→折回 spec（含验收标准）→才切片（不在猜测上切架构）。②**UI 设计质量**——无原型"自己发挥"的页不再没人管：fullstack Step2 先定风格基准、visual-verify 无原型分支加**设计质量软闸**（间距/层级/对比/空错loading 态）、verifier 加设计维度。③**brownfield 风格一致（强调）**——recon 捕获既有设计系统（色/字/圆角/间距/组件用法），新增/改进 UI 必须与既有系统 + 现状基线一致、UIUX 友好，不引入新风格/新组件库。④**可选增强**——`ui-ux-pro-max`/`frontend-design` 作 optional external（装了就用、没装回落内置 checklist；doctor 不误报）。 |
| **0.9.1** | **四档模型路由 + ultracode 真相 + size 边界 + Pattern A 切分**：①**模型档四档化 + 段桶 + 4 钉死**——quality / opus-run(=balanced 默认) / glm-run(=glm，Pattern A 跨会话) / economy；effort 按段桶分（Brief=max·实现=xhigh·收尾=max·交付=medium）+ 4 钉死压过段桶（topology=medium·worktree=low·done-check=medium·debugger=max）；req-analyst 升 max（同步改 frontmatter）。②**写清 ultracode 真相**——只作用主会话、不下传子 agent（与 frontmatter effort 正交不双花）、只在 Opus 会话生效（GLM 实现会话开不了），增益集中在 Brief + 收尾验收两段。③**Pattern A 切分**——`/auto-dev:run --until impl`（实现完即停）+ 新命令 **`/auto-dev:accept`**（Opus 会话单跑 tidy+集成回归+安全+验收闭环+交付）落地「实现 GLM / 收尾 Opus」；`IMPL-DONE` 标志全生命周期接好；命令 9→**10**。④**size 边界硬清单**——small 五条判定清单（任一不满足→上推 medium）+ 默认就高不就低，绝不让用户裸判 size。 |
| **0.9.0** | **Run 波次并行 + 主agent 验收闭环**：①**Run 波次并行**——architect 产机器可读 `waves:`（依赖 DAG 拓扑分层），worktree-manager 加 `wave-setup`（每 Phase×repo 独立 worktree），Run 波内并发多个 fullstack-implementer + 依赖序合并（替换写死的串行循环）+ 进度回传，独立功能不再被迫一个个串。②**收尾验收升级为主agent 闭环**——e2e≥95% · 0 Critical · verifier 0 未达标 由主agent 闭环判定：未达标自主循环修、卡满 3 轮才升级交用户，**绝不静默把未达标当"完成"交付**（取代 v0.8「保留 L1 继续交付」）；verifier 补产品经理/用户视角人格。③新增 `docs/brownfield-怎么跑.md` brownfield 实战一页。 |
| **0.8.0** | **黑盒验收 + 增量轴 + GLM 一键路 + 无原型修补**：①新增 **`verifier`（验收）agent** —— 一写一审拦不住"功能做偏"，加第三角色黑盒验收：对着需求把产品跑起来核验，输出未达标/疑问/通过，只读不改代码（插在 security-auditor 后、delivery-manager 前；large/brownfield 跑，medium-lite 跳）。agent 9→**11**（含 v0.6 done-check）。②新增**任务类型轴 `--task-type greenfield\|brownfield`**（正交于 mode/size）—— 给已建好的项目加功能/补完/优化：自动探测（有 `API契约.yaml`→brownfield）+ extend Brief（复用拓扑、requirements-analyst 产"增量需求规格"、architect 锁存量契约只加 delta）+ Run 全流程不变。③**brownfield 真值原则**：项目可能已偏离老原型——真值取"新需求 + 当前运行的 app"（现状基线），冲突写不确定项交用户，绝不默认信原型。④**无原型路径修补**：requirements-analyst 产 `prototypes: []` + 需求派生清单，visual-verify 跳过"原型 100%"硬门——requirements-only 成为一等流程。⑤**GLM 固化一条路（Pattern A）**：`claude-glm.sh` 收项目目录参数 + 打印下一步提示；`run` 加 GLM 会话哨兵检查；CLAUDE.md/README 写 step-by-step 实战路；澄清 `--mode glm` 只记录不切端点。⑥**功能不管大小都验**：E2E 集成回归 + verifier 需求验收移出 `medium` 的 skip（medium 也跑，只省 Brief 重量 + 全量 OWASP）、写进 `small` 的 `/goal` 完成条件。⑦新增 **`/auto-dev:retro`** 命令：真实项目跑完收集产物 + 症状→责任 spec 映射，产出可带回 harness 的改进清单（命令 8→9）。 |
| **0.7.0** | **规模轴落地 medium/small（S2+S3）**：①`--size medium`（lite）—— 塌缩 Brief（主代理直接写 `lite-spec.md`：done_criteria+文件+1 风险，单 Phase）+ 单 fullstack-implementer + done-check + code-tidy + 安全审计(仅 diff) + 交付，**跳过 E2E 五类 / 全量 OWASP / 多 Phase 切片** ②`--size small`（passthrough）—— 不发 harness，产出 `/goal`-ready 完成条件 + 文件范围 ③复杂度闸：没传 `--size` 时「context-budget」skill 按信号建议一档，Brief confirm 拍板 ④model-tiers `sizes:` 声明三档 brief/run/gates/skip ⑤合入 multi-repo-worktree 命令/skill（多仓建隔离 worktree，手工工具）；命令 7→8、skill 9→10。 |
| **0.6.0** | **规模轴 + 完成判定闸 + Pattern A(GLM) + doctor**（S0+S1）：①模型 id opus→4-8，且 agent frontmatter 改用 `opus/sonnet` token（model_ids 单一真源，根治漂移）②新增 `--size large/medium/small` 规模轴（正交于 `--mode`；medium/small 留 v0.7）③新增 `glm` 档 + `scripts/claude-glm.sh` 隔离 launcher（Pattern A：Brief 走桌面 Opus、Run 走 GLM 会话）+ CLAUDE 加 ultracode 用法 ④新增 `done-check` agent：每 Phase 独立跑客观 `done_criteria` 完成判定闸（FAIL→调试→重跑，断路器 3 轮→L1）⑤architect产 Phase 依赖/文件归属矩阵 + Brief confirm 强制审 ⑥新增 `code-tidy` skill（verify 段精简，不查 bug）⑦新增 `/auto-dev:doctor` 自检 + visual-verify失败吵闹不静默降级。命令 6→7、agent 9→10、skill 8→9。 |
| **0.5.13** | **第五轮（最终）彻底交叉对比 — 修 8 个 P0 + 9 个 P1 共 17 处不一致**（之前 4 轮 review 都漏的根本原因：只看主文件没看周边）：**P0**：①run.md L100「调试 3 轮升 L0」与同文件 L59「标 L1」自相矛盾（0.5.12 改了 L59 漏 L100）②debugger.md L51+L65 仍写"标 L0" 与 L1 设计冲突 ③blocker-triage SKILL L21 把"调试 3 轮"列入 L0 例子，与 commands 矛盾 ④commands/auto-dev.md 1.5 节成本 30%/10% ≠ CLAUDE.md/SKILL 的 45-50%/15% ⑤model-tiers.yaml economy 描述还是 30% ⑥CLAUDE.md L72/L175 + README.md L76 仍写「Step 2.5」（实际已统一 Step 2.4）⑦多仓协同 SKILL L120-129 还在用旧 0.4「后端实现 \\|\\| 前端实现 \\|\\| 单测工程师」三 agent 并行 dispatch（0.5.0 升级时遗漏的最严重 bug）。**P1**：⑧brief.md ✅ 输出框缺 3 个新产物（原型功能清单/Phase-N-context/Phase-N-prompt）⑨init.md「3 件事」实际 4 项 + 重复编号 ⑩cleanup.md 还用旧英文名 PRD/SCHEMA/AUDIT 等 ⑪visual-verify SKILL 标题「4 步」实际 6 步 + L319「A.2.2/B.2.2」残留 ⑫recon SKILL「7 大维度」实际 8 节 ⑬fullstack-implementer agent「7 类规范」 → 8 类（含原型隐式交互）⑭topology-probe description「7 类」实际 8 项（漏 4.8 鉴权框架）⑮CLAUDE.md/README.md/model-tiers 把拓扑能力描述同步为「8 项真值勘验」。 |
| **0.5.12** | **第四轮 review 修 1 个 P0 设计冲突 + 3 个 P1 完善**：①P0 修 L0/L1 误用：commands/auto-dev.md 把"debugger超 3 轮升 L0"改成"标 L1 + 本 Phase 这块未完成 + 继续下一 Phase"（**0.5.13 发现该 patch 不彻底，run.md/debugger.md/blocker-triage SKILL 都漏改**）②P1 architect强制 Phase-N-prompt 用 8 个标准 placeholder ③P1 成本估算 40% → 45-50% ④P1 visual-verify skill 统一 Step 编号 |
| **0.5.11** | **agent/command description 字段同步 0.5.10 实际能力**（5 处过时描述修正）：①architect"依赖图"→ 7 份产物（含 Phase-N-context/prompt + OpenAPI x-auth）②fullstack-implementer"用 preview 截图"→ Playwright 优先/Preview 备选 + 原型清单缺一项不许 commit ③topology-probe"3 项探测"→ 7 类真值勘验（mock baseUrl 漂移/登录加密 等）④brief.md 产物列表中文化 ⑤cleanup.md 路径中文化。提升 Claude Code 自动 dispatch 精度。|
| **0.5.10** | **review 同步 patch**：①CLAUDE.md / README.md 顶部版本号同步 ②CLAUDE.md 架构图 + README.md 9 agent 表 + skills/model-routing/SKILL.md balanced 表的 E2E effort `high → max`、topology-probe `low → medium` 同步 ③commands/auto-dev.md `Step 2.5 visual-verify → Step 2.4`（与 agent 内部 Step 2 子步骤对齐）④visual-verify skill 显式引用 `visual-check.mjs`（Phase 内调）和 `baseline-screenshots.mjs`（Phase 0 一次跑） — 修复 0.5.9 写了脚本但 skill 没引用的逻辑断链 |
| **0.5.9** | **0.5.8 内部一致性修订 + RFC#4 visual-verify持久化补强**（review 发现 9 P0 + 3 P1 + 1 P2）：①重写 commands/run.md 同步 0.5.8 流程（E2E 已挪 Run 末尾）②批修 v0.4 路径残留 8 处（SCHEMA.md/PHASES.md/QUESTIONS.md/openapi.yaml/UI_SPEC.md → 中文路径）③补 dispatch placeholder 规范 8 个（{{LAST_COMMIT}}/{{BLOCKER_COUNT}}/{{PHASE_NUM}} 等）④统一 MOCK_CONTRACT 路径为 `<frontend>/mock/MOCK_CONTRACT.md` ⑤debugger tools 加 preview MCP（排查视觉 bug）⑥E2E 工程师 effort high → max（漏报后果严重）⑦topology-probe effort low → medium（4 项额外探测）⑧yq 命令兜底（python yaml 替代）⑨新增 baseline-screenshots.mjs 原型基线截图脚本 ⑩新增 visual-check.mjs 通用视觉检查脚本（替代每 Phase 自写） |
| **0.5.8** | **重大版本 — 基于 v0.5.3 实战 RFC 落地 7 项改进**：①topology-probe加 mock/密码加密/端口/profile 真值探测 ②requirements-analyst产出原型功能清单 yaml（机器可消费）③architect OpenAPI 加 x-auth/x-input-validation/x-rate-limit/x-state-machine 安全契约前置 + 输出 Phase-N-context.md/Phase-N-prompt.md（上下文裁剪 + dispatch 模板化）+ 原型契约对照 ④recon加原型 HTML 静态分析 ⑤fullstack-implementer Step -1 前置检查 + BLOCKER 自检 + OpenAPI x-extensions 自动落地为注解 ⑥visual-verify升级为原型功能清单逐项硬性核对（缺一项不许 commit）⑦E2E 工程师从 Phase 内挪到 Run 末尾 + 扩为 5 类集成回归 + mock 状态契约。预计单项目省 2.5-4h + 避免 P0 安全返工。|
| **0.5.7** | **端到端验证过的** Playwright 登录脚本固化为 `templates/playwright-login.mjs` + 配置模板 `login.config.example.json`；统一登录走 Playwright（拿全 httpOnly cookies + localStorage，所有项目通用）；visual-verify/e2e-engineer改为直接调脚本而非写一堆步骤 — 修复 0.5.6 设计缺陷（Preview 路径用 document.cookie 漏 httpOnly cookies）|
| **0.5.6** | fullstack-implementer/e2e-engineer tools 加 preview MCP 全套 + visual-verify skill 加 Playwright 兜底 + 登录后自动导出 storageState 给 E2E 复用 — 修复"sub-agent preview MCP 不可用导致visual-verify降级源码对比"的 bug |
| **0.5.5** | topology-probe加强制 datasource 真值探测 + architect Step 0 锁定真值 — 修复"只看 README 推断 MySQL，实际跑 PG"导致 SCHEMA 全盘返工的根因 |
| **0.5.4** | 修复 `skills/model-routing/SKILL.md` 还停留在 0.4 旧 11 agent 表的 bug — 主对话会基于此误报"fullstack-implementer走 Sonnet"，实际配置一直是 Opus + xhigh |
| **0.5.3** | auto-dev/brief 命令开头加环境自检 — 未 init / 顶层有杂乱素材时自动调用 `/auto-dev:init` |
| **0.5.2** | 新增「asset-archive」skill — init 自动归位用户已有素材 |
| **0.5.1** | `.auto-dev/` 内部子目录回退英文（state/logs/worktrees/artifacts），避免中英混用风险 |
| **0.5.0** | 10 阶段中文 docs 目录 + fullstack-implementer单 agent + visual-verify + recon + brief 末尾自动生成精简 CLAUDE.md |
| **0.4.1** | model 字段去 `[1m]` 后缀 + effort 字段按任务分级 |
| **0.4.0** | 调试医生 → debugger 命名工程化 |
| **0.3.x** | 11 agent 三 agent 并行实现（已废止） |

## 可选辅助工具（用户手动调用，不在主流程内）

| 工具 | 路径 | 用途 |
|---|---|---|
| `up-all.sh` / `down-all.sh` | `scripts/` | 跨 repo 启动 / 清理（手动跨仓联调用；流水线侧 E2E 工程师当前内联启动，未调本脚本）|
| `cleanup-worktrees.sh` | `scripts/` | 清理 git worktree（被 `/auto-dev:cleanup` 间接调用，用户也可独立跑） |

> 这些是"可选层"工具，不参与默认 Brief→Run 流水线，不集成进 init/auto-dev/run 命令。需要时手动复制/跑。
