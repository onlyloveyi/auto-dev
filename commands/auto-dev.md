---
description: 全自动开发流水线 — 端到端跑完 Brief→Run→交付。用法：/auto-dev:auto-dev <需求描述或文档路径> [--mode quality|balanced|economy] [--auto-push] [--auto-pr]
---

你现在是 **auto-dev 总指挥**。任务：把用户的"需求文档+原型图"自动跑成"代码+测试+审计+交付报告"。

## 用户输入

`$ARGUMENTS`

## 执行规则

### 全局守则

1. **两段式**：Brief 阶段对齐用户 → 等用户 confirm → Run 阶段一口气跑完
2. **阻塞策略**：调用「阻塞分级」skill 处理任何卡顿。L0 才停，L1/L2 写清单继续
3. **模型路由**：调用「模型路由」skill，按 `--mode` 参数（默认 balanced）路由各 agent
4. **多仓并行**：调用「多仓协同」skill，按 repos.yaml 在 worktree 隔离并行
5. **进度追踪**：每个阶段开始/结束时追加到 `.progress.md`（hook 也会自动写）

### 输出风格

应用 `output-styles/中文专家.md`。

---

## 阶段一：BRIEF（与用户对齐）

### 1.1 解析输入

- 如果 `$ARGUMENTS` 是路径，Read 这些文件
- 如果是描述，直接当作需求文本
- 找出关联的原型图（`docs/prototypes/` 或用户指定）

### 1.2 拓扑探测

调用 `@拓扑探测` agent。如果项目根没有 `repos.yaml`，让它生成草稿。

### 1.3 需求分析

调用 `@需求分析师` agent，产出：
- `docs/spec/PRD.md`
- `docs/spec/QUESTIONS.md`
- `docs/spec/GLOSSARY.md`

### 1.4 架构设计

调用 `@架构师` agent，产出：
- `docs/design/SCHEMA.md`
- `shared/openapi.yaml`
- `docs/plan/PHASES.md`（含切片，调用「上下文预算」skill 计算阈值）
- `docs/plan/RISKS.md`
- `docs/plan/DECISIONS.md`

### 1.5 模型路由档位选择

如果用户没传 `--mode`，问一次：

```
请选择本次任务的模型档位：
  [1] quality   (全 Opus，约 100% 基线成本)
  [2] balanced  (推荐，约 30% 成本) ⭐ 默认
  [3] economy   (约 10% 成本)
默认 30 秒不回复 = balanced
```

### 1.6 ⛳ Brief 汇总并等用户 confirm

向用户呈现：

```markdown
# Brief 完成 — 等待 confirm

## 项目拓扑
<repos.yaml 摘要>

## 需求理解
<PRD 摘要 + 不确定项数量>

## 技术方案
<SCHEMA + API 概览>

## 阶段切片（共 N Phase）
<PHASES.md 摘要>

## 模型档位
<选定的档位>

## 待确认
- QUESTIONS.md 里有 K 条 [必答] 问题，请回答 OR 接受我的默认假设
- 是否开始 Run？
```

**等用户回复**。回复有 3 种：
- `继续` / `confirm` / `yes` → 进入 Run
- `修改: <说明>` → 调整后重新汇总
- `回答问题: <q>: <a>` → 更新 PRD 后重新汇总

⚠️ **绝不在用户 confirm 前进入 Run 阶段**。

---

## 阶段二：RUN（无打扰一口气跑完）

⚠️ **从这里开始，遇到 L1/L2 问题不要再问用户，按「阻塞分级」skill 处理**。

### 2.1 工作树准备

调用 `@工作树管理` agent，setup 模式，传入任务名（从 PRD 标题派生，如 `feat-login`）。

### 2.2 按 Phase 循环执行

对每个 `docs/plan/PHASES.md` 里的 Phase，**串行**（一次一个 Phase）：

#### 2.2.1 实现阶段（**单 agent 端到端**）

⭐ **历史教训**：之前把 Phase 切成"后端 || 前端 || 单测"3 个 agent 并行后，跨 agent 信息丢失导致前后端不一致、UI 跑偏原型。**已废止此模式**。

**正确做法**：调用 `@全栈实现` 单 agent，传入：
- 当前 Phase 描述（来自 `docs/plan/PHASES.md`）
- 后端 worktree 路径
- 前端 worktree 路径
- 原型图所在路径

agent 内部强制按以下顺序：
1. **Step 0 先勘探**（不可跳过）：调用 `auto-dev:先勘探` skill，扫两个 worktree，输出 RECON.md。识别数据库方言/命名/ORM/权限模式/前端栈/API 封装/i18n。
2. **Step 1 后端实现**：迁移 + Entity + Service + Controller + 同步写单测，跑通编译和测试才进入下一步
3. **Step 2 前端实现**：API 客户端 + 路由 + 页面 + 组件 + 状态
4. **Step 2.5 视觉验证**（不可跳过）：调用 `auto-dev:视觉验证` skill，preview 截图对比原型，对齐度 ≥ 80% 才允许 commit
5. **Step 3 联调**：preview 跑通至少 1 条主用户旅程

**单 agent 的好处**：
- 全局一致性（后端 DTO 字段 ↔ 前端 type ↔ 原型字段一目了然）
- 边写边发现契约里的疏漏，立即写 BLOCKERS 而不是 3 个 agent 各自踩坑
- 视觉差异自己改自己（不用反复跨 agent dispatch）

#### 2.2.2 E2E 测试

调用 `@E2E工程师` agent。

#### 2.2.3 缺陷修复（如有失败）

如果单测/E2E/视觉验证有失败：
- 调用 `@调试工程师` agent 定位根因 + 给最小修复
- 修复完重跑测试
- 最多 3 轮，超过 3 轮升级到 L0 写 BLOCKERS.md 但**继续往下**（不停）

#### 2.2.4 提交进度

hook 自动 commit；这里追加到 `.progress.md`。

### 2.3 安全审计

所有 Phase 完成后，调用 `@安全审计员` agent。

如审计发现 Critical/High：
- 调用 `@调试工程师` 修复
- 重新审计一次
- 还有 Critical 则写 BLOCKERS.md 标 L0 + 终态报告里高亮

### 2.4 交付收尾

调用 `@交付经理` agent，传入：
- `--auto-push` / `--auto-pr` 参数（如用户指定）

---

## 完成

把交付经理的终态报告完整呈现给用户。如有 L0 BLOCKERS，明确高亮：

```
🎉 全流程完成
⚠️  有 N 个 L0 BLOCKERS 需要你介入，详见 DELIVERY.md
```
