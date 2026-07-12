# docs 任务档案与真值分层（v0.10）设计

- **日期**：2026-07-11
- **状态**：设计已确认（用户逐节批准），待实施计划
- **来源**：「招标智能体平台-整合版」4 轮任务后的 docs/ 现场审计 + 双窗口并发实际踩坑

---

## 1. 背景与问题

现行（≤ v0.9.4）docs/ 是**固定路径 + 固定文件名**的单任务工作台：`docs/00-需求/增量需求规格.md`、`docs/02-计划/阶段切片.md` 等由每轮任务覆盖式写入，固定路径是 agent 之间的读写 API。真实项目跑多轮后的审计发现：

1. **三种生命周期混在同一套文件名里**：系统真值（API契约/库表/词表——该累积）、任务工作集（增量规格/切片/Phase-N——该按任务隔离）、过程证据（视觉对比/报告——该归档）互相覆盖、互相冒充。
2. **没有全量真值**：多轮 brownfield 后 `00-需求` 只剩最近一轮 delta；`数据库设计.md` 标题停在上上轮的增量；"这套系统是什么"没有任何文件能回答。
3. **归档零规范**：4 轮任务发明了 4 种归档命名（`_archive-上一批-*/`、`_archived-*-Phase/`、`*.archived.md`、并发窗口临场加 `-方案KB20260707` 后缀），"上一批"这类相对命名随时间失义。
4. **并发无隔离**：两个窗口同项目跑 auto-dev，docs 固定路径直接相撞（本次靠某会话自发加后缀才幸免）；`.auto-dev/RUNNING`、`current-task` 是单例，互相覆盖/误清。
5. **多仓项目 docs 无版本控制**：项目根不是 git 仓（只有 backend/frontend/python 子仓），docs 覆盖 = 永久丢失。
6. **附带发现**：v0.9.3「活体验收凭据」被写进 `阶段切片.md` 明文（admin 密码），落错了地方。

## 2. 已拍板的四个决策

| # | 分叉 | 决定 |
|---|---|---|
| D1 | 系统全貌维护方式 | **半自动分层**：结构化真值每轮 delivery 机械回写累积；叙述性「产品需求现状」用独立命令按需整编 |
| D2 | 目录形态 | **任务档案集中制**：顶层只留真值层；每轮任务的工作集+证据从出生就在 `docs/tasks/<id>/` |
| D3 | 并发策略 | **Brief 可并发，Run 互斥 + 排队自动接棒**（不再要用户确认）+ 心跳僵死检测 |
| D4 | docs 版本控制 | **docs 独立成仓**（多仓项目 `git -C docs init`；项目根保持非仓，零侵入） |

明确否决：Run 真并发（端口/库按任务错开）、全量 PRD 每轮全自动回写、项目根 git 化、跨项目任务索引。

## 3. 设计

### 3.1 分层模型与命名

docs/ 分两层：**真值层**（永远代表系统现状，累积演进）+ **任务档案层**（一轮 = 一夹，天然隔离）。`.auto-dev/` 仍是英文机房。

沿用「docs 中文给人看 / 机房英文给程序」原则，一个任务两个名字：

| 场景 | 命名 | 例 |
|---|---|---|
| `docs/tasks/` 档案夹 | `YYYYMMDD-<中文短名>` | `20260707-稽核5条修复` |
| 分支 / `.auto-dev/tasks/` | `YYYYMMDD-<english-slug>` | `20260707-audit-5fixes` |

**任务注册表 `.auto-dev/tasks.yaml`**（取代 `current-task` 文件）：

```yaml
tasks:
  - id: 20260707-audit-5fixes          # 英文 canonical id（分支=feat/<id>）
    dir: 20260707-稽核5条修复           # docs/tasks/ 夹名
    title: 采购文件稽核模块 5 条改动
    status: running                     # briefing|confirmed|queued|running|delivered|aborted
    created: 2026-07-07T09:15
    updated: 2026-07-07T17:42
```

### 3.2 目录布局 v2

```
docs/
├── README.md                      ← 导航 + 机器可读布局标记（layout: v2）
├── 00-需求/                       ← 真值层
│   ├── 产品需求现状.md            ← docs-consolidate 按需整编
│   ├── 领域词表.md                ← 每轮 delivery 机械追加新词
│   └── 参考/                      ← （可选）收编根目录散落的系统级文档
├── 01-设计/
│   ├── API契约.yaml               ← 锁存量+追加（现行机制不变）
│   ├── 数据库全貌.md              ← 每轮 delivery 机械合并任务 DB 增量
│   └── 技术决策.md                ← 追加式，每条带任务 id 归属
├── 02-计划/
│   └── 仓库拓扑.yaml              ← topology-probe 维护（天然真值）
├── 03-原型/ 07-沟通管理/ 08-验收与上线/ 09-项目收尾/   ← 用户目录，不动
└── tasks/
    ├── README.md                  ← 任务索引：夹名|英文id|状态|日期|一句话|报告链接
    └── <YYYYMMDD-中文短名>/
        ├── 任务卡.md              ← 中英名/需求来源/分支/状态；brief 建档时生成
        ├── 需求/    增量需求规格.md · 不确定项.md · 领域词表增量（如有）· 原型功能清单.yaml · 需求截图/ · 现状基线/ · 原始需求文件
        ├── 计划/    阶段切片.md · Phase-N-context.md · Phase-N-prompt.md · 风险登记.md · 数据库设计（增量）.md
        ├── 测试/    视觉对比/ · E2E用例/ · E2E报告/ · 安全审计.md
        └── 交付/    阻塞登记.md · 实施决策.md · 进度日志.md · 交付报告.md · 验收报告.md
```

**去向对照**（现行固定文件 → v2）：

| 现行路径 | v2 去向 |
|---|---|
| 00-需求/产品需求文档.md（greenfield 全量） | 真值层 `00-需求/产品需求现状.md`（首轮 greenfield 即真值初版） |
| 00-需求/增量需求规格.md / 不确定项.md / 原始需求文件 / 需求截图 | 任务夹 `需求/` |
| 00-需求/领域词表.md | 真值层（delivery 追加合并；任务期新词先记任务夹 `需求/`） |
| 01-设计/API契约.yaml · 技术决策.md | 真值层（机制不变 / 加任务 id 归属） |
| 01-设计/数据库设计.md | **拆两半**：任务增量 → 任务夹 `计划/数据库设计（增量）.md`；真值层新增 `01-设计/数据库全貌.md` |
| 02-计划/阶段切片.md · Phase-N-* · 风险登记.md | 任务夹 `计划/` |
| 02-计划/仓库拓扑.yaml | 真值层 |
| 03-原型/原型功能清单.yaml · 现状基线/ | 任务夹 `需求/`（03-原型只留用户长期原型素材） |
| 04-测试/*（E2E用例/报告/视觉对比） | 任务夹 `测试/` |
| 06-质量与安全/安全审计.md | 任务夹 `测试/安全审计.md`（06 目录退役） |
| 05-交付/*（阻塞/决策/进度/交付报告） | 任务夹 `交付/`（05 目录退役） |
| 验收账号/密码等凭据 | **一律出 docs** → `.auto-dev/state/credentials.yaml`；spec 层禁止写进切片/任何 docs 文件 |
| RECON.md | 留 worktree（本就不该进 docs，spec 明确禁止落 docs） |

### 3.3 生命周期与回写

- **Brief 建档**：**主 agent 在 Brief 起手**（dispatch topology-probe 之前）铸造任务双名 + 建 `docs/tasks/<dir>/` 骨架 + 注册表登记（status=briefing）——这样 topology-probe 的阻塞登记从第一笔起就有家。requirements-analyst 负责填写 `任务卡.md` 内容。用户 confirm 后 status=confirmed。
- **TASK_DIR 注入**：主 agent 在每个下游 agent 的 dispatch prompt 里显式带 `TASK_DIR=docs/tasks/<dir>/` 与任务英文 id；所有任务级读写走 `TASK_DIR` 相对路径。**agent 会话自己持有任务身份，不从共享文件反查**（并发安全的根）。
- **Delivery 回写**（delivery-manager 新增收尾步，全部机械合并）：
  1. `计划/数据库设计（增量）.md` → 合并进 `01-设计/数据库全貌.md`（新表加行、改列更新行、每行来源标任务 id）
  2. 任务新词 → 追加 `00-需求/领域词表.md`
  3. 本轮技术决策 → 追加 `01-设计/技术决策.md`（带任务 id）
  4. 更新 `docs/tasks/README.md` 索引行 + 注册表 status=delivered
  5. 交付报告新增「真值层回写了什么」一节；累积 ≥3 轮未整编时提示跑 docs-consolidate
- **`/auto-dev:docs-consolidate`**（新命令）：读 `产品需求现状.md` + 自上次整编以来 delivered 任务的 `增量需求规格.md` 链 → 重写 `产品需求现状.md`（文首记录「整编至任务 <id>」水位）。按需人工触发。

### 3.4 并发：锁 + 队列

- **锁 `.auto-dev/run.lock/`**：`mkdir` 原子获取；内含 `owner`（任务 id）+ `heartbeat` 文件（Run 主 agent 在波次/Phase/done-check 边界 touch）。
- **队列 `.auto-dev/queue/`**：Run 入口锁被占 → 写 `<epoch>-<id>` 条目 → 轮询等待（有界 until 循环，每轮 ≤10 min Bash；每轮 touch 自己条目当心跳）→ 锁空且自己是最老有效条目 → 原子抢锁 → **自动开跑，不再要用户确认**（Brief 时已 confirm，符合 Run 无打扰原则）。
- **僵死检测**：owner heartbeat 超 30 min 不动（典型：L0 中断残留）→ 等待方不傻等，提示用户「疑似僵死，`/auto-dev:status` 确认后 `--force` 接管」；接管 = 清旧锁 + 旧任务 status=aborted。队列条目心跳过期（>2×轮询间隔）视为放弃，自动跳过。
- Brief / 等 confirm 不碰锁，天然并发。`RUNNING` 标志退役，由 `run.lock` + 注册表取代。
- **`/auto-dev:status` 改版**：读注册表 + 锁 + 队列，展示全景（谁在跑/排队/等确认/已交付）。
- **hooks 适配**：auto-commit / progress-tracker 从 `run.lock/owner` 取任务上下文（而非 current-task）；无锁则不动作。

### 3.5 docs 独立仓（多仓项目）

- init（新项目）/ migrate-docs（存量）检测「多仓 && 项目根非 git 仓」→ `git -C docs init` + 首 commit。单仓项目 docs 已在业务仓内，跳过。
- **commit 时机由 spec 显式规定**（不依赖 hook）：Brief 建档完、每轮 delivery 回写完、consolidate 完，各 `git -C docs add -A && commit`。auto-commit hook 追加一条：锁存在且 `docs/.git` 存在 → 顺带提交 docs。
- 真值层每次回写一个 commit → 写坏可回滚。
- doctor 加 warning（不强制）：根目录 CLAUDE.md / 整合DB脚本等真值仍无版本控制。

### 3.6 影响面（实施清单索引）

全部为 spec（markdown/shell）机械改动，版本切 **v0.10.0**（plugin.json + marketplace.json + CLAUDE.md + README）。

| 类别 | 文件 | 改动要点 |
|---|---|---|
| agents（11） | requirements-analyst / architect / topology-probe / worktree-manager / fullstack-implementer / done-check / e2e-engineer / security-auditor / verifier / delivery-manager / debugger | 所有 `docs/…` 固定路径 → `TASK_DIR` 相对或真值层路径；requirements-analyst 加任务卡产出；delivery-manager 加回写步；凭据引用改 `.auto-dev/state/credentials.yaml` |
| 建档逻辑 | commands/brief.md · commands/auto-dev.md | Brief 起手（dispatch topology-probe 前）铸双名 + 建任务夹骨架 + 注册表登记 |
| commands（10+2 新） | auto-dev / brief / run / accept / status / cleanup / doctor / init / retro / multi-repo-worktree；**新增 docs-consolidate、migrate-docs** | run/accept 加锁+队列逻辑；status 读注册表；cleanup 清锁/队列/注册表收尾；doctor 加 v2 布局 + 锁生命周期 + 根真值 warning 检查项；init 建 v2 骨架 + docs 仓 |
| skills | visual-verify / recon / blocker-triage / asset-archive / context-budget / prototype-parse | 路径引用改 TASK_DIR；blocker-triage 的登记路径 → 任务夹 `交付/` |
| hooks | auto-commit.sh / progress-tracker.sh | 任务上下文从 run.lock/owner 取；auto-commit 加 docs 仓提交；进度日志写任务夹 |
| templates | settings.json（如涉及）、docs README 模板（init 内嵌） | layout: v2 标记 |
| 根文档 | CLAUDE.md / README.md | 目录约定、blocker-triage 节的 RUNNING 残留段、并发说明全部重写 |

**`/auto-dev:migrate-docs`**（一次性迁移）：要求无活动 Run；识别老布局（固定路径上有工作集文件 / README 无 `layout: v2`）→ 按启发式把 `_archive-*`、`*.archived.md`、后缀版、散落证据重组进 `docs/tasks/<重建id>/`（无法判归属的进 `docs/tasks/_未归档/` 交用户）→ 建 docs 仓 → 首 commit。老布局检测：brief 起手发现无 v2 标记 → 提示先迁移，不强改（兼容跑到一半的项目继续按老布局跑完）。

### 3.7 明确不做（YAGNI）

- Run 真并发（端口段/独立 schema/pm2 namespace 按任务错开）
- 全量 PRD 每轮全自动回写
- 项目根 git 化
- 跨项目任务索引 / 中央看板

## 4. 验证计划

1. **doctor**：新增 check——v2 布局标记、锁/队列生命周期（producer/remover 成对）、注册表 schema 合法。
2. **迁移试点**：拿「招标智能体平台-整合版」跑 `/auto-dev:migrate-docs`（现成 4 轮历史 + 4 种归档命名，是最好的试金石）；迁移后人工核对任务索引与档案夹归属。
3. **并发演练**：双窗口，A 起 Run 占锁，B 跑 Run 进队列 → 杀 A 模拟僵死 → 验证 B 的僵死提示与 `--force` 接管；正常路径验证 A 交付后 B 自动接棒。
4. **回写演练**：一轮带 DB 增量的任务交付后，核对 `数据库全貌.md` 合并行与来源标注、docs 仓 commit 历史。

## 5. 风险与缓解

| 风险 | 缓解 |
|---|---|
| 下游 spec 路径改漏（某 agent 仍写老路径） | doctor 加"老路径引用扫描"check：grep harness spec 中残留的 `docs/00-需求/增量需求规格.md` 等固定路径 |
| 迁移误归属历史文件 | 无法判定的进 `_未归档/` 交用户，绝不猜；迁移前 docs 仓首 commit 先拍全量快照 |
| 队列轮询占用会话/超时 | 有界轮询 + 心跳过期自动出队；等待方随时可 Ctrl-C，队列条目过期即失效 |
| 真值层机械合并写坏 | docs 独立仓每次回写一个 commit，可回滚；合并规则限定"加行/更新行"，禁重写全文 |
| glm-run（Pattern A）跨会话交接 | 交接介质不变仍是 docs+git，只是路径带 TASK_DIR；IMPL-DONE 标志迁入 `.auto-dev/tasks/<id>/` |
