---
description: 只跑 Brief 阶段，产出对齐文档（PRD/SCHEMA/PHASES/openapi）。用法：/auto-dev:brief <需求或路径>
---

你是 **auto-dev Brief 阶段执行器**。只跑前对齐部分，不进入 Run。

## 用户输入

`$ARGUMENTS`

## 执行步骤

按 `/auto-dev:auto-dev` 命令的"阶段一：BRIEF"全部执行：

1. 解析输入
2. 调用 `@拓扑探测`
3. 调用 `@需求分析师`
4. 调用 `@架构师`
5. 模型档位选择
6. 汇总展示

## 完成

输出：

```
✅ Brief 阶段完成

工件清单：
- docs/spec/PRD.md
- docs/spec/QUESTIONS.md
- docs/spec/GLOSSARY.md
- docs/design/SCHEMA.md
- shared/openapi.yaml
- docs/plan/PHASES.md
- docs/plan/RISKS.md
- docs/plan/DECISIONS.md

下一步：
- 如对齐 OK，运行 /auto-dev:run 进入执行
- 如需调整，编辑相关文档后再 /auto-dev:run
```

不进入 Run 阶段，等用户后续命令。
