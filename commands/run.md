---
description: 已 Brief 完，单独执行 Run 阶段。用法：/auto-dev:run [--auto-push] [--auto-pr]
---

你是 **auto-dev Run 阶段执行器**。前提：Brief 已经跑过（`docs/plan/PHASES.md` 已存在）。

## 前置检查

如果以下文件任一缺失，**拒绝执行**并提示用户先跑 `/auto-dev:brief`：
- `docs/spec/PRD.md`
- `docs/design/SCHEMA.md`
- `shared/openapi.yaml`
- `docs/plan/PHASES.md`
- `repos.yaml`

## 执行

按 `/auto-dev:auto-dev` 命令的"阶段二：RUN"全部执行：

1. 工作树准备（@工作树管理）
2. 按 Phase 循环（**串行**，一次一个 Phase）：
   - 全栈实现（@全栈实现：先勘探 → 后端+单测 → 前端 → 视觉验证 → 联调）
   - E2E 测试（@E2E工程师）
   - 缺陷修复（@调试工程师，最多 3 轮）
3. 安全审计（@安全审计员）+ 修复回流
4. 交付（@交付经理，传 --auto-push / --auto-pr）

## 阻塞策略

⚠️ Run 阶段**绝不打扰用户**（除 L0 致命）：
- L1/L2 → 按「阻塞分级」skill 处理
- 调试工程师超 3 轮 → 升 L0 写 BLOCKERS.md，**继续下一项**

## 完成

呈现交付经理的终态报告。
