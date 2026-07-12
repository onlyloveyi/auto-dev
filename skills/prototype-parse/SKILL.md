---
name: prototype-parse
description: Convert PNG/JPG screenshots or Figma-exported JSON into structured page + component-level specs. Use when a requirement contains a prototype image path, or when requirements-analyst needs to turn visuals into specs.
---

# prototype-parse

Turn visual/design assets into component-level specs that downstream agents can implement directly.

## 输入

- PNG/JPG screenshots (recognized directly via multimodal using the Read tool)
- Figma-exported JSON (parse the hierarchy using Read + Grep)
- User's verbal description (if any)

## 输出格式

Produce an intermediate representation (written to `${TASK_DIR}/需求/界面规格.md`，TASK_DIR = 任务档案夹，由调用方提供), which requirements-analyst merges into **`${TASK_DIR}/需求/原型功能清单.yaml`** (the downstream single source — architect / fullstack-implementer / visual-verify / E2E all read this yaml, not 界面规格.md directly):

```markdown
# UI 规格

## 页面: <页面名>

### 路由
- 路径：/xxx
- 鉴权：是 / 否

### 布局结构
<用 mermaid 或 ASCII 画区域划分>

### 组件清单
| ID | 类型 | 位置 | 数据源 | 交互 |
|---|---|---|---|---|
| C-001 | 表单 | 上方 | API: POST /api/login | 提交 → 跳转首页 |
| C-002 | 列表 | 中部 | API: GET /api/items | 点击行 → 详情 |

### 状态机
- 初始 → 加载中 → 数据展示
- 数据展示 → (用户操作) → 提交中 → 成功/失败

### 不确定项
- [ ] 表单 C-001 的"忘记密码"链接没显示，是否有该功能？
- [ ] 列表 C-002 是否分页？分页方式（客户端/服务端）？
- [ ] 错误状态的 UI 没看到，按通用样式处理？

### 视觉细节
- 主色：<从图片识别>
- 关键尺寸：<识别到的 px>
- 字体：<识别到的字号>
```

## 工作流

1. **If it is a PNG/JPG**:
   - Read directly, recognize via multimodal
   - Describe the layout (top / left / right / middle / bottom)
   - Identify the type of each component (button, form, list, card, modal)
   - Infer data sources ("should come from GET /api/users")
   - **If unsure, mark it with a question mark** — do not guess blindly

2. **If it is Figma JSON**:
   - Parse frames → pages
   - Parse children → component tree
   - Treat text nodes as copy, frame nodes as containers
   - Prefer real component names over auto-generated frame names

3. **Always output an "uncertainties" checklist** → let requirements-analyst aggregate it into ${TASK_DIR}/需求/不确定项.md

## 约束

- Do not output implementation code (that is the fullstack-implementer agent's job)
- Do not specify a UI library (that is a DECISION)
- For details you cannot see clearly, write explicitly "cannot see clearly, assume X" — do not force a guess
- If the prototype clearly contradicts the requirements doc, **list both sides** and let the user judge

## 何时调用

- requirements-analyst encounters images while reading the input
- The user says directly "understand this image"
- The main agent, during the Brief phase, finds unprocessed images in `docs/03-原型/`
