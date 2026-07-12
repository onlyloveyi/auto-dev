---
description: 把 delivered 任务的增量需求规格整编进 docs/00-需求/产品需求现状.md（半自动真值层维护）。Usage: /auto-dev:docs-consolidate
---

# docs-consolidate — 产品需求现状整编

1. **取水位**：读 `docs/00-需求/产品需求现状.md` 文首 `<!-- consolidated-through: <TASK_ID> -->`；文件不存在 → 以现有全量 PRD（如有）或空骨架起底，水位=无。
2. **收集增量**：按 `.auto-dev/tasks.yaml` 时间序，取所有 status=delivered 且晚于水位的任务的 `docs/tasks/<dir>/需求/增量需求规格.md`。无 → 报告"已是最新"结束。
3. **整编**（唯一允许重写真值层叙述文档的场景）：把每条增量按模块归并进现状文档对应章节——新增功能=加节；修改行为=改写该节并注 `（<TASK_ID> 变更）`；废弃=移入文末「已废弃」。保持章节结构稳定，禁止无关改写。
4. **更新水位**：文首标记改为最后一个整编任务的 TASK_ID。
5. **提交**：`git -C docs add -A && git -C docs commit -m "docs: consolidate through <TASK_ID>"`（docs/.git 存在时）。
6. 输出摘要：整编了哪些任务、动了哪些章节。
