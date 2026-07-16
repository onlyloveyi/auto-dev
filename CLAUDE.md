# auto-dev 全自动开发 harness

> 把"需求文档 + 原型图"自动跑成"可交付代码 + 测试 + visual-verify + 安全审计 + PR"的一站式编排。
>
> 当前版本：**0.10.1**

## 核心理念

**两段式执行，前对齐后不打扰**：

```
Brief 阶段（人参与）→ 你 confirm → Run 阶段（无打扰一口气跑完）→ 终态汇报
```

- **Brief**：topology-probe、需求理解、技术方案、阶段切片 — 一次性对齐。⭐ **唯一常态确认点在需求层**（v0.10.1）：需求理解 + 模型档/size + 验收环境三要素一次 confirm；architect 之后默认直进 Run，仅三类例外（交互形态 UX/推翻需求假设/高风险面）`[必答][ARCH]` 定向升级
- **Run**：按**波次并行**（wave）dispatch fullstack-implementer——同波互不重叠的 Phase 各自 worktree 并发、波间按依赖序合并；遇到 L1/L2 问题不停（写阻塞登记/实施决策继续），只有 L0 致命才停
- **终态**：先过**验收闭环**（主agent 判 e2e≥95% · 0 Critical · 0 未达标，没问题才收尾，不行就循环修/升级）→ delivery-manager 汇总报告，含 commit、测试报告、视觉对比、安全审计、待跟进清单

## 12 个入口命令

| 命令 | 用途 |
|---|---|
| `/auto-dev:init` | 项目初始化（建 v2 目录骨架 + 自动归档已有素材 + 配模板/hooks + 探测 repo + 多仓 docs 独立成仓） |
| `/auto-dev:auto-dev <需求或文档路径>` | 端到端跑完 Brief→Run→交付 |
| `/auto-dev:brief <需求或文档路径>` | 只跑 Brief，产出对齐文档；末尾自动生成精简项目级 CLAUDE.md |
| `/auto-dev:run` | 已 Brief 完，单独执行 Run（加 `--until impl` 实现完即停，配 accept 做 Pattern A 切分）|
| `/auto-dev:accept` | Run 收尾段独立入口（Opus 会话：tidy+集成回归+安全+验收闭环+交付）；配 `/auto-dev:run --until impl` 实现 glm-run 的"实现 GLM / 收尾 Opus"切分（v0.9）|
| `/auto-dev:status` | 看任务全景（注册表：谁在跑/排队/等确认/已交付 + 锁心跳 + worktree、commits）（v0.10 改版）|
| `/auto-dev:cleanup` | 清理运行态（run.lock/queue/任务机房临时物、worktree）；docs/tasks/ 档案永不清 |
| `/auto-dev:doctor` | harness 自检（hooks/MCP/skills/model-tiers↔agents/worktree/布局 v2/锁队列生命周期/老路径残留），跑流程前确认环境没坏（v0.6，v0.10 扩）|
| `/auto-dev:multi-repo-worktree` | 多仓建隔离 worktree（共用分支/复用依赖/错开端口/起服务验证）；手工工具，与流水线无关 |
| `/auto-dev:retro` | 真实项目跑完做复盘：收集 docs/ 产物 + 症状→责任 spec 映射，产出可带回 harness 的改进清单（v0.8，只读不改 harness）|
| `/auto-dev:docs-consolidate` | 把 delivered 任务的增量需求规格整编进 `docs/00-需求/产品需求现状.md`（半自动真值层维护，v0.10）|
| `/auto-dev:migrate-docs` | 老布局（≤v0.9 固定路径）docs/ 一次性迁移到 v2 真值层+任务档案（v0.10）|

## 11 个 Agent 架构（0.5 起合并；v0.6 加 done-check；v0.8 加 verifier；v0.9 Run 波次并行 + 验收闭环；v0.9.3 验收验真实行为消灭"假绿"；v0.9.4 UX 拍板权前置；v0.10.1 Brief 单确认+例外升级）

```
主对话（用户在 Claude Code 里）
  │
  ├─ Brief 阶段（串行）
  │    ├─ topology-probe     sonnet/medium   ← 扫 repo 结构 + 8+2 项真值勘验（数据源/缓存/迁移/端口/profile/mock 漂移/登录加密/鉴权框架 + 环境可测性 env_gating/各环境迁移水位差 v0.9.3）
  │    ├─ requirements-analyst   opus/max        ← 读 PRD/原型，识别不确定项 + 输出原型功能清单 yaml（UX 决策必答 + 原始资料意图必答"照抄vs实现逻辑" + 验收环境三要素映射 v0.10.1）
  │    ├─ ⛳ 唯一常态 confirm（需求层，v0.10.1 前移：模型档/size/不确定项/验收环境三要素硬前置）
  │    ├─ architect       opus/max        ← 数据库+API契约（含 x-auth）+阶段切片+Phase-N-context/prompt（默认 auto-proceed；例外即升级 [必答][ARCH]：交互形态 UX/推翻需求假设/高风险面；技术假设标 [RECON-VERIFY] 交 recon 裁决 v0.10.1）
  │    └─ （[ARCH] 例外项 >0 才定向 AskUserQuestion，0 条直进 Run）
  │
  └─ Run 阶段（按波次并行 wave）
       │
       ├─ worktree-manager   sonnet/low      ← 建 git worktree（wave-setup：每 Phase×repo 一棵，波内并行隔离；顶层绝对路径 .worktrees/<task>/ v0.9.3）
       │
       ├─ fullstack-implementer ⭐  opus/xhigh      ← 一个 Phase 一次端到端写后端+单测+前端（波内多 Phase 并发，各自 worktree）
       │       │   （Step -1 前置检查 + Step 0 recon〔brownfield 加维度 9 目标表 schema 分叉〕 + Step 2.4 visual-verify）
       │       │
       │       └─ debugger opus/max  ← 测试/构建/视觉失败时回流
       │
       ├─ done-check    sonnet/medium   ← 每 Phase 完成判定闸（独立跑 done_criteria，FAIL 回流调试；file-scope 基线=Phase off-vertex 非 develop v0.9.3）
       │
       ├─ e2e-engineer    opus/max        ← Run 末尾 5 类集成回归（硬卡点 95%；Type3 brownfield 打真库克隆非空库 v0.9.3；Type2 邻接冒烟 v0.9.4 + 异步竞态用例 v0.10.1）
       │
       ├─ security-auditor   opus/max        ← OWASP Top 10 全代码扫
       │
       ├─ verifier ⭐      opus/max        ← 黑盒需求验收（产品经理/用户视角）：对着需求跑真实行为核验（持久化回真库查/抽取喂真实输入断言；未达标/疑问/通过/无法验证 v0.9.3；E 类不伪造横切断言逐生成路径注入 v0.10.1），不审代码
       │
       └─ delivery-manager     sonnet/medium   ← 汇总+commit+(可选)PR+完成把握度清单（逐需求 5 维%+证据类型，v0.10.1；仅在验收闭环通过后才收尾）
```

### 历史教训：为什么合并到「fullstack-implementer」单 agent

旧版（≤ 0.3）把 Phase 切成"后端实现 || 前端实现 || 单测工程师"3 个 agent 并行，结果：
- 跨 agent 信息丢失，前后端字段对不上
- 三个 agent 各自踩重复的坑（DB 方言、命名风格、UI 细节）
- 单测工程师写的红测试与实现路径不一致就废了
- UI 跑偏原型没人发现

0.5 合并为单 agent 端到端：**像人类工程师一样思考，前后端互相印证**。

## 9 个 Skill（agent 调用，可独立调用）

| Skill | 主要消费方 | 何时用 |
|---|---|---|
| **recon** ⭐ | fullstack-implementer Step 0 | 写代码前 grep 既有规范（DB 方言/命名/ORM/权限/前端栈/API 封装/i18n **+ 设计系统**），输出 RECON.md，**强制**（v0.9.2：brownfield 捕获既有设计系统供风格一致；**v0.9.3：brownfield 加维度 9——对真库探已存在目标表的列定义分叉，过窄 varchar/NOT NULL 无默认/类型不符提前抓，`CREATE TABLE IF NOT EXISTS` 对存量表是 no-op 不算建对**；**v0.9.4：维度 10——字典/下拉组件数据源归属，恒查主库的封装组件（如 JDictSelectTag）在 @DS 子库模块禁用**；**v0.10.1：维度 11——跨端写入校验一致性，前端将提交值域 ⊆ 后端 @Pattern/白名单用 grep 证据核实 + 裁决 architect 的 [RECON-VERIFY] 技术假设**）|
| **visual-verify** ⭐ | fullstack-implementer Step 2.4 | 前端 commit 前用 preview 截图对比原型，对齐度 < 80% 不许 commit，**强制**；v0.9.2 无原型分支加**设计质量软闸**（丑/不友好/brownfield 风格不一致 → 调）；v0.9.4 加**同页组件一致性对照**（同表单同类控件同源同款、下拉真点开）+ **D 类 UX 启发式清单**（空态/死胡同/入口可见/贴边遮挡/反馈，有无原型都跑）|
| **asset-archive** ⭐ | init 命令 Step 3.5 | 扫描项目根杂乱素材，按规则归到 `docs/<阶段>/`，必要时多模态识图 |
| **prototype-parse** | requirements-analyst | 把 PNG/Figma 转成组件级规格 |
| **context-budget** | architect | 估算总 token，决定 Phase 切片粒度 |
| **blocker-triage** | fullstack-implementer / debugger | L0/L1/L2 分级处理 |
| **model-routing** | 主对话 Brief 阶段 | 四档预设 quality/opus-run/glm-run/economy（段桶 + 4 钉死）|
| **code-tidy** | verify 段（E2E 前）| 精简 pass：复用/简化/抽象的安全清理，不查 bug（v0.6）|
| **multi-repo-worktree** | 用户手工调用 | 多仓建 worktree + 起隔离环境（hotfix/并行调试），与流水线无关 |

## 项目目录约定 v2（真值层 + 任务档案 + 英文机房）（v0.10）

```
<项目根>/
├── backend/ front/ …            # 业务代码（不动）
├── docs/                        # 中文 — 分两层
│   ├── README.md                # 导航 + <!-- auto-dev-layout: v2 --> 标记
│   ├── 00-需求/                 # ← 真值层（永远代表系统现状，累积演进）
│   │   ├── 产品需求现状.md      #    /auto-dev:docs-consolidate 按需整编
│   │   ├── 领域词表.md          #    每轮 delivery 机械追加
│   │   └── 参考/                #    （可选）收编的系统级文档
│   ├── 01-设计/
│   │   ├── API契约.yaml         #    锁存量+追加（机制不变）
│   │   ├── 数据库全貌.md        #    每轮 delivery 机械合并任务 DB 增量
│   │   └── 技术决策.md          #    追加式，条目带 [TASK_ID]
│   ├── 02-计划/仓库拓扑.yaml    #    topology-probe 维护
│   ├── 03-原型/ 07-沟通管理/ 08-验收与上线/ 09-项目收尾/   # 用户目录
│   └── tasks/                   # ← 任务档案层（一轮 = 一夹）
│       ├── README.md            #    任务索引（夹名|id|状态|日期|一句话|报告）
│       └── <YYYYMMDD-中文短名>/  #    = TASK_DIR
│           ├── 任务卡.md
│           ├── 需求/  增量需求规格.md · 不确定项.md · 原型功能清单.yaml · 需求截图/ · 现状基线/ · 领域词表增量.md
│           ├── 计划/  阶段切片.md · Phase-N-context/prompt.md · 风险登记.md · 数据库设计（增量）.md
│           ├── 测试/  视觉对比/ · E2E用例/ · E2E报告/ · 安全审计.md
│           └── 交付/  阻塞登记.md · 实施决策.md · 进度日志.md · 交付报告.md · 验收报告.md · 完成把握度清单.md
├── .auto-dev/                   # 英文机房
│   ├── tasks.yaml               # 任务注册表（取代 current-task）
│   ├── run.lock/                # Run 互斥锁（取代 RUNNING）：owner + taskdir + heartbeat
│   ├── queue/                   # Run 排队票
│   ├── tasks/<TASK_ID>/         # 每任务切点标志（IMPL-DONE 等）；logs/artifacts 仍全局可整删
│   └── state/credentials.yaml   # 验收凭据（唯一合法存放处，禁止进 docs）
└── .claude/                     # Claude Code 项目级配置（hooks/permissions）
```

**任务双名**：档案夹 `YYYYMMDD-<中文短名>`（给人）；`TASK_ID=YYYYMMDD-<english-slug>`（分支/机房）。主 agent Brief 起手铸名建档，dispatch prompt 一律显式带 `TASK_ID` + `TASK_DIR`。

**并发**：Brief 可并发（任务夹天然隔离）；Run 互斥——锁被占则写队列票轮询等待，锁释放且为队头时**自动接棒开跑**；owner 心跳超 30 min 判僵死，提示用户 `--force` 接管。

**docs 独立仓**（多仓项目）：项目根非 git 仓时 `git -C docs init`；Brief 建档完、delivery 回写完、consolidate 完各提交一次。

## blocker-triage（Run 阶段不打扰用户的关键）

| 等级 | 例子 | 处理 |
|---|---|---|
| **L0 致命** | 环境炸了、依赖装不上、编译器找不到 | 必须停下来问用户 |
| **L1 重要** | API key 缺失、字段类型决策、第三方库选型 | **不停** → 用 mock/默认假设继续 → 写 `${TASK_DIR}/交付/阻塞登记.md` |
| **L2 一般** | UI 库选型、命名风格 | **不停** → 选默认（沿用项目约定）→ 写 `${TASK_DIR}/交付/实施决策.md` |

> **L0 中断与锁**：L0 中断 Run → `.auto-dev/run.lock` 心跳停更 → 排队任务 30 min 后报"疑似僵死"提示接管；`/auto-dev:status` 从注册表如实显示 aborted/停滞。处理完 L0 后 `--force` 接管或 `/auto-dev:cleanup` 清锁。

> **验收闭环例外（v0.9）**：收尾验收（§2.45）不同于过程内 L1 的「记录后继续」——它由主agent 闭环判定：未达标就**自主循环修（不打扰用户）**，修不动（3 轮）才**升级交用户**，**绝不静默把未达标当「完成」交付**。这是 Run 唯一「过不了就不收尾」的硬门。

## model-routing + Effort 分级

4 档预设见 `templates/model-tiers.yaml`。模型档管"子 agent 怎么分模型/思考档"，与**主会话 ultracode 正交**（ultracode 管主会话推理、不下传子 agent，见下「ultracode 用法」）。`balanced`/opus-run 用各 agent frontmatter 的 `effort` 默认；其余档由 model-routing skill 覆盖。

| 档（key） | 特点 | 估算成本 |
|---|---|---|
| `quality` | 全 Opus + 全 max | ~100% 基线 |
| `opus-run`（=`balanced`）⭐默认 | 决策/实现/验收 Opus，扫描/收尾 Sonnet；effort 按段桶分 | ~45-50% |
| `glm-run`（=`glm`，Pattern A 跨会话）| Brief Opus / 实现 GLM / 收尾 Opus / 交付 Sonnet；实现走 GLM 额度 | 实现段走额度 |
| `economy` | 全 Sonnet，决策点 high 其余下调 | ~15% |

**段桶 + 4 钉死**（opus-run/glm-run）：Brief对齐=max · Run实现=xhigh · 收尾三镜=max · 交付=medium；**4 钉死**压过段桶 —— `topology=medium · worktree=low · done-check=medium · debugger=max`（防机械活空转 max、防 debugger 被实现段降到 xhigh）。

**为什么不用 Haiku**：用户偏好（除 Opus 全用 Sonnet，避免实现质量崩盘）。

### 三根正交的轴（v0.6 S0 起两根，v0.8 加第三根）

- **模型档 `--mode`**（上表）：用多贵的模型。新增 `glm` 档见下「GLM 实现会话」。
- **规模档 `--size large|medium|small`**：跑多重的流程（跑哪些 agent、开哪些门），见 `templates/model-tiers.yaml` 的 `sizes:`。默认 `large` = 现行全流程。**v0.7 起三档均实装**：medium = lite（塌缩 Brief + 单实现 + 轻 review），small = passthrough（不发 harness，出 `/goal` 条件）。没传 `--size` 时由复杂度闸建议一档。⭐ **v0.8：E2E 集成回归 + verifier 需求验收不再按 size 跳过**——medium 也跑、small 写进 `/goal` 条件（功能不管大小都验；medium 只省 Brief 重量 + 全量 OWASP）。
- **任务类型档 `--task-type greenfield|brownfield`**（v0.8）：0→1 全新 vs 1→N 增量（给已建好的项目加功能/补完/优化），见下「任务类型」节 + `templates/model-tiers.yaml` 的 `task_types:`。默认 `auto` 探测（有 `docs/01-设计/API契约.yaml` → 建议 brownfield）。
- 三轴可组合，如 `--task-type brownfield --size large --mode glm`。

模型 ID：`opus → claude-opus-4-8`（v0.6 S0.1 升级）、`sonnet → claude-sonnet-4-6`、`haiku → claude-haiku-4-5`（仅 GLM launcher 用，harness 不路由——见「为什么不用 Haiku」）、`glm → glm-5.2[1m]`。

> agent frontmatter 用 **token**（`model: opus`/`sonnet`），由上面的 model_ids 解析；Pattern A 下经 launcher 映射到 glm —— 所以 agent **不写死版本号**（v0.6 S0.1，根治模型 id 漂移）。

## 任务类型：greenfield (0→1) vs brownfield (1→N)（v0.8）

harness 不只做复杂项目的从零搭建；**给已建好/已运行的项目加功能、补完、优化**是一等场景。`--task-type` 是第三根正交轴：

> 📖 **实战一页**：怎么用一份 Word（描述+截图）跑通 brownfield（命令/确认/拆模块/并行/验收逐条），见 [docs/brownfield-怎么跑.md](docs/brownfield-怎么跑.md)。

| 类型 | 何时 | Brief 怎么跑 | Run |
|---|---|---|---|
| `greenfield` | 全新项目从零搭 | `full`：topology-probe + requirements-analyst + architect 全量从头设计（现行默认，向后兼容） | 按 size 全流程 |
| `brownfield` | 给已有项目加功能/补完/优化 | `extend`：topology-probe **复用**既有 `仓库拓扑.yaml`；requirements-analyst 产 **`增量需求规格.md`**（吃【新需求 + 既有 PRD + 当前 app 现状】，**只给新需求文字也行**）；architect **锁存量 API契约/表、只追加新的** | 按 size 全流程**不变**（大项目加功能默认 `--size large`，仍跑多 Phase + E2E 五类 + 全量安全 + 需求验收） |

**自动探测**：不传 `--task-type` 时，若 `docs/01-设计/API契约.yaml` + `docs/02-计划/仓库拓扑.yaml` 已存在（往轮 Brief 留下契约）→ 建议 brownfield；否则 greenfield。Brief confirm 拍板。

**⭐ brownfield 真值原则（关键）**：项目可能已运行一段时间，**老原型未必还对、甚至本就画错**。所以真值是 **新需求 + 当前运行的 app**，不是老原型：

```
裁决顺序：  新需求 / 验收标准   >   当前 app 的实际行为（现状基线）   >   老原型
```

- 实现前把要动的页面截当前 app → `${TASK_DIR}/需求/现状基线/`，visual-verify/verifier 拿它当回归参照（别改坏没要求改的地方）。
- 老原型 vs 现状冲突、且新需求没要求改这块 → 写 `不确定项.md`（[必答]）交用户，绝不默认信原型。
- **无原型**：requirements-analyst 产 `原型功能清单.yaml` 用 `prototypes: []` + 从需求派生功能点；visual-verify 跳过"原型 100%"硬门，改用现状基线 + 需求驱动。
- **verifier 黑盒验收对的是需求与真实 app**——所以"原型本身错了"在这一步会暴露，而不是带到交付。

## GLM 实现会话（Pattern A，v0.6 S0.3；v0.8 固化一条路）

**约束**：Claude Code 一个 session 只能一个 provider；订阅（Max OAuth）只认官方 endpoint，指向网关即失效 → **不能在一个 session 里混 Opus(Max)+GLM**。

**做法**：用 `scripts/claude-glm.sh` 起一个独立的、指向智谱 endpoint 的 Claude Code 会话：
- Brief（规划/审计）在桌面 App 的 Opus(Max) 跑；Run（实现）在 GLM 会话跑；靠 `docs/` + git 在同一仓库目录交接（`/auto-dev:brief` → `/auto-dev:run`）。
- launcher 按官方文档配：opus/sonnet→`glm-5.2[1m]`（1M，需 `CLAUDE_CODE_AUTO_COMPACT_WINDOW=1000000`）、haiku→`glm-4.7`、`API_TIMEOUT_MS=3000000`；`ANTHROPIC_BASE_URL=https://open.bigmodel.cn/api/anthropic`（仅此端点计入 GLM coding plan 额度），key 从 `ZHIPU_API_KEY` 读，不存 key。**实测 `claude -p` 经此返回成功**。
- 思考开满：进会话后 `/effort max`（会透传成 GLM reasoning_effort）。

### 实战：一条推荐路（Opus 规划 + GLM 实现，step-by-step）

> ⚠️ `--mode glm` 只是**记录/成本估算**用，**不会切端点**（一个 session 一个 provider）。真正切 GLM 靠下面的 launcher，不是这个 flag。别选了 `--mode glm` 就以为在跑 GLM。

```
# ── 第1步：Brief（桌面 App 的 Opus 会话，建议开 ultracode）──
/auto-dev:brief <需求或文档路径>
  · 模型档选 balanced（GLM 只用于 Run，不参与规划）
  · 看摘要 → confirm
  · 产出落到 docs/ 真值层（API契约 / 仓库拓扑 / 领域词表 / 技术决策…）+ ${TASK_DIR}/（需求·计划，含原型功能清单.yaml）

# ── 第2步：起 GLM 会话（新终端，项目目录下）──
export ZHIPU_API_KEY=<你的智谱 coding-plan key>
<插件目录>/scripts/claude-glm.sh <项目目录>      # 进入项目目录 + 指向智谱端点 + 打印下一步提示

# ── 第3步：Run 实现段（GLM 会话内）──
/effort max                    # 透传成 GLM reasoning_effort
/auto-dev:run --until impl     # 实现全程 GLM-5.2[1m]、波次并行；合并进集成分支后停在切点（先做 GLM 哨兵检查）

# ── 第4步：收尾验收（回桌面 Opus 会话，建议开 ultracode）──
/auto-dev:accept               # Opus 跑 tidy+集成回归+安全+验收闭环+交付（verifier 产品经理视角；GLM 视觉弱故回 Opus）
git diff  →  （满意后）git push
```

**成本逻辑**：Brief + 收尾验收(accept) 用 Opus（高杠杆、占比小，~25-35% 基线），Run 实现主体用 GLM（占 token 大头，走你的 coding-plan 额度）——既不浪费 GLM 额度，又用 Opus 守住规划/验收质量。交接全靠同一仓库目录的 `docs/` + git，无需手工搬运。

## ultracode 用法（v0.6 S0.4）

ultracode = **session 级**最高档深思（Opus 4.7/4.8），**只作用于主会话（orchestrator），不下传子代理**——它管"主会话怎么想"，不是"派谁干活"（派活是 §2.2 dispatch 逻辑）。子代理的用力由各自 frontmatter `effort` 定，主会话 ultracode 覆盖不到它们，所以两者**正交、不冲突、不双花**（给子代理开 ultracode 技术上也做不到，frontmatter 塞不进）。

**增益集中在两段主会话高杠杆推理**：
- ✅ **Brief 段**（对齐/切片/confirm）——最高杠杆，切错全盘崩。
- ✅ **收尾验收闭环段**（§2.45，主 agent 当裁判：综合 e2e/安全/verifier 三镜证据 → 判 pass/fail → 派修 → 只重跑失败镜 → 熔断升级）。
- ⚪ **Run 实现中段**（§2.2 波次执行期间）主会话主要在等子代理返回 + 机械合并 + done-check 闸 + 进度回传，高杠杆判断密度低（判合并冲突=矩阵漏标、done-check FAIL 派单、BLOCKER 评估仍要主会话判，但少）——这段开 ultracode 是**溢价**；好在主会话 token 占比远小于实现段，浪费上限有限。"全程开图省心" 或 "只 Brief+收尾两段开抠成本" 都行。
- ❌ 别给子代理开（已在 max/xhigh 天花板，frontmatter 塞不进）。

⚠️ **只在 Opus 会话生效**：`glm-run` 的 GLM 实现会话指向智谱端点，**根本开不了 Opus ultracode**——"全程 ultracode" 在 GLM 实现段是落空的，只有两头的 Opus 会话（Brief + 收尾验收）里才真生效。这与「`--mode glm` 只记录不切端点」是同类陷阱。

## Git 自动化策略

| 操作 | 默认 | 说明 |
|---|---|---|
| 建分支 `feat/<task>` | ✅ 自动 | Run 阶段开始时 |
| `git add` + `git commit` | ✅ 自动 | 每个子阶段完成后，conventional commit |
| `git push` | ❌ 需授权 | Brief 阶段勾 `--auto-push` 才开 |
| `gh pr create` | ❌ 需授权 | 同上 `--auto-pr` |
| `gh pr merge` | ❌ **永远不自动** | 必须人工 |

## 多仓 + worktree

`docs/02-计划/仓库拓扑.yaml` 声明所有相关 repo（前端/后端/AI 各自独立 git）。Run 阶段由 `@worktree-manager` agent 为每个 repo 建 worktree，`docs/01-设计/API契约.yaml` 协调跨仓接口对齐、delivery-manager做 PR cross-link。手动起隔离联调环境见 `skills/multi-repo-worktree/SKILL.md`。

## 0.5 关键设计决策（吸取的教训）

| 决策 | 起因 | 解决 |
|---|---|---|
| 合并「后端/前端/单测」→「fullstack-implementer」 | 三 agent 并行信息丢失，前后端不一致 | Phase 内单 agent 端到端 |
| 强制 Step 0「recon」 | 之前 agent 用 MySQL 语法写 PostgreSQL 项目 | 写代码前 grep 8 大维度（7 项基础 + 第 8 项原型隐式交互）生成 RECON.md |
| 强制 Step 2.4「visual-verify」 | 前端做出来的页面与原型相差很远，没人发现 | preview 截图 + 多模态对比，对齐度 < 80% 不许 commit |
| docs/ 中文 + .auto-dev/ 英文 | 全英文项目交付物 PM 看不懂；全中文机房又有 locale 风险 | 分而治之 |
| init 加「asset-archive」 | 用户开新项目时已有杂乱素材（需求初稿/原型/手册），init 只建空骨架不够友好 | 自动扫顶层 + 规则匹配 + 多模态兜底 + 用户 confirm |
| 移除 `effort: max` 一刀切 | 浪费成本 + 实际上简单任务不需要 max | 按 agent 任务复杂度分配 max/xhigh/high/medium/low |
| 加 `verifier` 黑盒验收（v0.8）| 一写一审拦不住"功能做偏"——需求理解偏差/UI 还原/连带回归，代码 review 全看不出 | Run 末尾独立黑盒验收：对着需求跑产品，输出未达标/疑问/通过，不审代码、禁改代码 |
| 加 brownfield 任务类型轴（v0.8）| harness 只擅长 0→1；给已建好的大项目加功能要被迫套全套从头设计 | 自动探测 + extend Brief（复用拓扑/锁契约只加 delta）+ 真值取"新需求+当前 app"而非可能过时的老原型 |
| Run 按波次并行（wave，v0.9）| 串行写死在规格里（"Phases 1..N in series"），architect 算好的并行 DAG 被 Run 丢弃 → 独立功能被迫一个个串、墙钟翻倍、几小时不出声（v0.8 实跑复盘）| architect 产机器可读 `waves:`；worktree-manager `wave-setup` 每 Phase×repo 独立 worktree；Run 波内并发 + 依赖序无冲突合并（冲突=矩阵漏标→L1）+ 进度回传 |
| 验收升级为主agent闭环（v0.9）| v0.8 验收"未达标→保留 L1→继续交付"，把功能做偏的东西静默发车 | 收尾三镜（e2e/安全/verifier 产品经理视角）由主agent 闭环判定：未达标自主循环修到过；真卡住才升级交用户，不静默交付 |
| 需求就绪闸（vague→切片前澄清，v0.9.2）| 模糊需求只有"假设+单轮 confirm"，architect 在猜上切片→做出精致但跑偏的东西，verifier 还对着猜测验收 | requirements-analyst(opus/max) 判就绪度 + 把关键模糊点做成选项式；NEEDS-CLARIFY 时主 agent 在切片**前**用 AskUserQuestion 主动澄清→折回 spec（含验收标准）→才切片 |
| UI 设计质量 + brownfield 风格一致（v0.9.2）| 无原型"自己发挥"的页没设计指导也没美学闸→丑；brownfield 新页跟既有系统风格不一致 | recon 捕既有设计系统；fullstack Step2 定风格基准（brownfield 沿用既有+现状基线 / greenfield 连贯设计）；visual-verify 无原型加设计质量软闸 + verifier 加设计维度；可选 ui-ux-pro-max/frontend-design 增强（装了就用） |
| **验收验真实行为、消灭"假绿"（v0.9.3）** ⭐ | 交付后用户实用中发现 3 条"验收报告判通过、实际未达标"：消息一条没落库/抽取退化成截前 6000 字/过滤开关没传到正文路径——都因验了**结构/接线/空库**没验**真实数据×真实目标环境的行为** | verifier 按需求类型验真实行为：**持久化类回真库查行**（msg_count>0）、**抽取/LLM 类喂真实输入断言产出内容**；e2e Type3 brownfield **打真实目标库的克隆**（空库 `CREATE TABLE IF NOT EXISTS` 会跳过存量旧表掩盖分叉）；recon brownfield 维度 9 **探目标表 schema 分叉**；报告一律区分"真实行为通过 vs 仅结构核验" |
| **环境可测性显式标注（v0.9.3）** | 关键功能依赖的外部开关/网关在 dev/uat 为空→该路径根本不跑，done-check/e2e/verifier 却把"没跑出错"当通过；dev 库落后多个迁移切过去就 500 | topology-probe 标 `env_gating`（开关空→该功能本环境不可测）+ `migration_watermark`（各环境迁移水位差预警）；verifier 命中即判**"无法验证（因环境缺 X 未验证 Y）"**，与"未达标"一样**挡交付**、绝不默认通过 |
| **verifier 看门狗 + 增量落盘（v0.9.3）** | verifier 浏览器自动化卡死 47 分钟（transcript 零增长空转）被主 agent 杀掉、验收全丢改人工 | 浏览器单步/整体超时即**自救降级到 API 级核验**；**验一条即时落盘**验收报告（`>>` 追加），卡死也留住已验的 N 条 |
| **done-check 波次 file-scope 基线（v0.9.3）** | done-check 用 `git diff develop` 判 file-scope，波次串行下 develop 还没上一波新建的文件→误报越界 | 基线改**该 Phase 的 off-vertex**（merge-base 集成分支×Phase 分支，从 manifest 取），绝不 develop/main；architect 模板同步禁写 `git diff develop` |
| **worktree 顶层绝对路径（v0.9.3）** | wave-setup 用相对路径 `git -C <repo> worktree add ".worktrees/..."`→落进 repo 内嵌套 `backend/.worktrees/`，污染父仓文件扫描 | 一律**绝对顶层路径** `${ROOT}/.worktrees/<task>/<repo>[-<phase>]`，用 `git -C` 不 `cd`，manifest 记绝对路径 |
| **活体验收凭据 Brief 前置（v0.9.3）** | 有登录的 brownfield，UAT admin 密码非默认→verifier/e2e 登录不了，卡到验收闸口才要凭据 | 有登录即在 Brief 把**可登录测试账号**作为 `[必答]` 问用户，纳入就绪度评估；没备好 auth.json 又没账号→相关项只能判"无法验证" |
| **UX 拍板权前置（v0.9.4）** ⭐ | 交付后用户三轮 UI 返工：折叠默认收起/紫竖条/自创"先预览后应用"草稿块全是 run 自主拍的**产品意图型 UX 板**；且下游 gate（visual-verify/verifier）拿实现者自己的决策当验收基准——**流水线自洽闭环，验得越认真越通不过用户**；"避免干扰老用户"的猜测与用户"推广 AI"真实意图恰好相反 | requirements-analyst 加**「UX 决策必答类」**（新功能曝光层级/模糊交互语句解读/新增强调色，做成选项式 Brief 问用户）；blocker-triage 把这几类**排除出 L2**——Run 中仍不打扰：查 Brief 答案→没问过则**不发明、取既有样板最保守等价物** + 记 `[UX-PENDING]`；delivery-manager **交付报告置顶「UX 决策待确认」**；architect 切片中禁发明新交互（无样板→回写不确定项） |
| **UX 可枚举核验 + 数据源归属（v0.9.4）** | 验收 12/12 功能真行为全过，UI 核验却止于"元素在+能点"：JDictSelectTag 跨库下拉恒空、必填零选项死胡同、字数统计压按钮全漏 | visual-verify 加**同页组件一致性对照**（同表单同类控件必须同源同款、每个下拉真点开看有没有选项）+ **Threshold 4「D 类 UX 启发式清单」**（空态引导/必填死胡同/入口≤1 击可见/配色纪律/贴边遮挡/操作反馈——可枚举非审美，有无原型都跑）；verifier 同清单逐项出 AC（D 类）；recon **维度 10** 探字典/下拉组件数据源归属（恒查主库的封装组件在 @DS 子库模块禁用）；PRD 验收标准强制含空态/死胡同/反馈三类边界项 |
| **邻接冒烟 + 环境兼容（v0.9.4）** | 被改造页面上带病的旧按钮（"输入即新建分类" @DS 穿透）没人点过就随交付上线；SSRF 纯 IP 黑名单在用户 fake-IP 真机误拦 OBS 合法域名（验收环境侥幸通过） | e2e Type2 加**邻接冒烟**——被改页面所有可点交互（**含未改动旧按钮**）各真实点击一次、断言无 5xx；security-auditor 红线**纯 IP 黑名单方案不过审**（须配可信域名白名单）；doctor check 17 **fake-IP 段检测**（公网域名解析落 198.18.0.0/15 即警告）；retro 加产物 mtime 过滤（防"零产物"误报）+ 同根 L2 提示 |
| **docs 真值分层 + 任务档案制（v0.10）** ⭐ | 真实项目 4 轮后审计：固定文件名互相覆盖、4 种临场归档命名并存、全量真值缺失、多仓 docs 无版本控制、双窗口并发相撞 | docs = 真值层（累积）+ docs/tasks/<任务>（隔离档案）；Run 锁+排队自动接棒；docs 独立仓；migrate-docs 迁移老项目 |
| **Brief 单确认 + architect 例外即升级（v0.10.1）** ⭐ | architect 完成后每轮都要用户 confirm，但本轮两个消费级误判用户在 confirm 里都判不动——PG-10"后端不校验"是深层技术假设、PG-15"抄文字 vs 做计算器"被写成惯例内落法；闸没兜住还打扰（用户建议②） | 唯一常态确认点前移到**需求层**（模型档/size/不确定项/验收环境三要素一起拍）；architect 默认 auto-proceed，仅三类例外 `[必答][ARCH]` 定向升级（交互形态 UX/推翻收窄需求假设/高风险面，禁自判"惯例内"）；**配闸 A**=requirements-analyst「原始资料意图必答」（给了 excel/公式/样本 → "照抄产物 vs 实现其逻辑"必答，PG-15 首因在需求层）；技术假设标 `[RECON-VERIFY]` 交 recon **维度 11 跨端写入校验一致性**用代码证据裁决（前端提交值域 ⊆ 后端 @Pattern 白名单），不问用户不拍死 |
| **完成把握度清单（v0.10.1）** | 交付报告只有二元判定+一句话总结，"逐需求把握度%"要用户在对话里追着要才生成，而它才是"哪条要继续盯"的地图（用户建议①） | delivery-manager 标准交付物 `交付/完成把握度清单.md`：逐需求 5 维（需求理解/开发质量/测试/UI-UX/体验）综合% + 证据类型标注（活体/单测/代码核/仅结构，仅结构不计通过）+ <80% 自动置顶"建议你重点看" + 环境限制诚实栏；与验收报告互补（二元判定 vs 连续信心刻度） |
| **不伪造横切断言 + 异步竞态回归（v0.10.1）** | delivered 后真机使用抓出：①"AI 汇总"无来源却编造具体成交额（58.8 万）并谎称"联网检索到"，R-04 被局部化、verifier 判通过没测这条；②用户"选用"候选未确认，切章回来被后台 generateOneSection 无条件覆盖（顺序脚本全绿抓不到竞态） | ①verifier 加 **E 类横切断言**逐生成/检索路径注入（无来源场景断言不含编造事实/不谎称来源 + 有来源抽样回溯）+ requirements-analyst 验收标准第④类边界项"不伪造"写进每个生成/检索功能；②e2e Type2 加**异步竞态用例**（正反两向）+ fullstack **异步回填红线**（后台写用户可编辑字段前查用户态；用户采纳/编辑即落库）；③验收环境三要素（账号/可写DB/外部key）升为 Brief confirm **硬前置**逐项核验，缺项红字预标「无法验证」（复盘 #6 白跑一轮） |

## Hook 列表（项目级 .claude/settings.json 启用）

| Hook | 触发 | 作用 |
|---|---|---|
| `progress-tracker.sh` | SessionStart/Stop | 写 `${TASK_DIR}/交付/进度日志.md`（任务夹从 `run.lock/taskdir` 取；无锁不动作） |
| `auto-commit.sh` | PostToolUse (Edit/Write) | 每个子阶段完成自动 conventional commit |
| `security-pretool.sh` | PreToolUse (Bash\|Write\|Edit) | 拦截 `rm -rf /`、`curl\|sh` 等高危命令 + 硬编码 secret（sk-/ghp_/AKIA/…） |
| `format-postedit.sh` | PostToolUse (Edit\|Write) | 按文件类型自动 prettier/gofmt/black |

