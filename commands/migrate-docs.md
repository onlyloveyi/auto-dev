---
description: 把老布局（≤v0.9 固定路径）docs/ 一次性迁移到 v2（真值层+docs/tasks/ 档案）。Usage: /auto-dev:migrate-docs
---

# migrate-docs — 老布局一次性迁移

**前置**：无活动 Run（`.auto-dev/run.lock` 不存在，否则拒绝）；`docs/README.md` 已有 `auto-dev-layout: v2` 标记则直接退出。

1. **快照**：先判定是否要建仓——`git -C docs rev-parse --git-dir` 已命中（单仓项目 docs 由业务仓追踪，或 `docs/.git` 已存在）→ **绝不嵌套建仓，只做提交**；未命中且满足「多仓（≥2 个子仓）且项目根非 git 仓」→ `git -C docs init`。随后 `git -C docs add -A && git -C docs commit -m "migrate: v0.9 布局全量快照"`（先拍照再动手，误迁可回滚）。
2. **识别任务轮次**：证据源=已有归档夹/后缀名（`_archive*`、`*.archived.md`、`-<日期或任务名>` 后缀）、交付报告标题、`.auto-dev/tasks.yaml` 或 current-task 残留、文件 mtime 聚类。每轮重建 `<YYYYMMDD-中文短名>`（日期取该轮交付报告或文件 mtime）。
3. **列迁移清单给用户过目**（唯一确认点）：`老路径 → docs/tasks/<夹>/<子目录>/`，按文末「去向对照表」归位；当前未交付轮次的工作集 → 其任务夹（状态按实际标 running/confirmed）；**无法判归属的 → `docs/tasks/_未归档/`，绝不猜**。
4. **执行搬移** + 建 `docs/tasks/README.md` 索引（每轮一行，历史轮 status=delivered）+ 每个任务夹补 `任务卡.md`（可考据字段填上，不可考据留 `未知`）。
5. **真值层落位**：全量 PRD（如有）→ `产品需求现状.md`；API契约/仓库拓扑/领域词表/技术决策原地不动；老 `数据库设计.md` 若是某轮增量 → 该轮任务夹，同时以其为底稿生成初版 `数据库全貌.md`（仅迁移已知表行，来源标对应轮次）。
6. **机房迁移**：`current-task` 残留 → 转写为 `tasks.yaml` 条目后删除；`RUNNING`/`IMPL-DONE` 残留 → 按 aborted 处理后删除。
7. **收口**：`docs/README.md` 重写为 v2 导航 + `<!-- auto-dev-layout: v2 -->`；`git -C docs add -A && git -C docs commit -m "migrate: docs 布局 v2"`；输出迁移报告（轮次数/文件数/_未归档 数）。

## 去向对照表（老固定路径 → v2）

老布局的每类文件按此表归位；带后缀/归档夹里的历史版本归入其对应轮次的任务夹（子目录同表）。

| 老路径（≤v0.9） | v2 去向 |
|---|---|
| `docs/00-需求/产品需求文档.md`（全量 PRD） | 真值层 `docs/00-需求/产品需求现状.md` |
| `docs/00-需求/增量需求规格.md` | `docs/tasks/<夹>/需求/增量需求规格.md` |
| `docs/00-需求/不确定项.md` | `docs/tasks/<夹>/需求/不确定项.md` |
| `docs/00-需求/领域词表.md` | 真值层不动（`docs/00-需求/领域词表.md`） |
| `docs/00-需求/` 原始需求文件、需求截图/ | `docs/tasks/<夹>/需求/` |
| `docs/01-设计/API契约.yaml`、`技术决策.md` | 真值层不动 |
| `docs/01-设计/数据库设计.md`（某轮增量） | 该轮 `docs/tasks/<夹>/计划/数据库设计（增量）.md`；并以其为底稿生成初版 `docs/01-设计/数据库全貌.md` |
| `docs/02-计划/仓库拓扑.yaml` | 真值层不动 |
| `docs/02-计划/阶段切片.md`、`Phase-N-*.md`、`风险登记.md`、`lite-spec.md` | `docs/tasks/<夹>/计划/` |
| `docs/03-原型/原型功能清单.yaml`、`现状基线/` | `docs/tasks/<夹>/需求/` |
| `docs/03-原型/` 用户长期原型素材 | 原地不动 |
| `docs/04-测试/E2E用例/`、`E2E报告/`、`视觉对比/` | `docs/tasks/<夹>/测试/`（同名子目录） |
| `docs/04-测试/验收报告.md` | `docs/tasks/<夹>/交付/验收报告.md` |
| `docs/05-交付/阻塞登记.md`、`实施决策.md`、`进度日志.md`、`交付报告.md`、`复盘.md` | `docs/tasks/<夹>/交付/`（05 目录迁空后删除） |
| `docs/06-质量与安全/安全审计*.md` | `docs/tasks/<夹>/测试/安全审计.md`（06 目录迁空后删除） |
| docs 内任何明文凭据（账号/密码） | 摘出 → `.auto-dev/state/credentials.yaml`，原文替换为引用 |
| `.auto-dev/current-task` | 转写 `.auto-dev/tasks.yaml` 条目后删除 |
| `.auto-dev/RUNNING`、`IMPL-DONE` | 按 aborted 处理后删除 |
