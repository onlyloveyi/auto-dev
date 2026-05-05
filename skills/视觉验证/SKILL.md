---
name: 视觉验证
description: 前端实现完成后，用 Claude Preview MCP 启动 dev server、跑到指定页面、截图，并与原型图做差异对比。用于「全栈实现」agent 完成前端后强制验证视觉对齐度。当 Phase 内有前端页面且原型图存在时使用。
---

# 视觉验证

前端写完不能只看自己满意，必须和原型对比，否则就会出现"自以为做对了，实际差很远"——这是 harness 历史最大教训。

## 何时使用

- 全栈实现 agent 完成前端 commit 之前
- 用户要求"看看做出来的页面"时
- 调试工程师发现 UI 差异性 bug 时

## 输入

- 前端 worktree 路径
- dev server 启动命令（一般 `pnpm dev` 或 `npm run dev`）
- dev server 端口（一般 3000 / 3300 / 5173）
- 原型图路径（`docs/prototypes/<page>.png`）
- 目标页面 URL（带路由）

## 工作流

### Step 1：启动 dev server

```javascript
// 用 preview_start
preview_start({
  command: "pnpm dev",
  cwd: "<frontend-worktree-path>",
  port: 3300,
  ready_timeout_seconds: 120
})
```

等 server ready。如果有 dev 用户登录态需求：
- 如果有验证码：preview_navigate 到登录页 → preview_screenshot → 多模态读取验证码 → preview_fill → preview_click 提交
- 验证码读不准就重试 3 次，超过就告诉调用者"验证码识别失败，请人工辅助登录"

### Step 2：跑到目标页面

```javascript
preview_eval({ code: "window.location.href = '<目标页面 URL>'" })
// 或
preview_navigate({ url: "<完整 URL>" })

// 等首屏渲染
preview_eval({ code: "new Promise(r => setTimeout(r, 2000))" })
```

### Step 3：截图

```javascript
preview_screenshot({
  path: "artifacts/visual/<page-name>.png",
  fullPage: true
})
```

### Step 4：检查控制台 + 网络

```javascript
preview_console_logs()  // 看有没有 [error] / [PAGE-ERR]
preview_network()        // 看有没有 4xx/5xx
```

任何 error 级日志或 4xx/5xx **必须**在 diff.md 里记一笔，不能假装没看见。

### Step 5：对比原型

直接 Read 两个文件（多模态视觉理解）：
1. 实际截图：`artifacts/visual/<page>.png`
2. 原型图：`docs/prototypes/<page>.png`

逐项对比，输出 `artifacts/visual/<page>.diff.md`：

```markdown
# 视觉差异报告：<page-name>

**页面**：<URL>
**原型**：docs/prototypes/<page>.png
**实际**：artifacts/visual/<page>.png

## 整体对齐度评分：<X>%

## 关键元素核对

| 元素 | 原型 | 实际 | 一致？ |
|---|---|---|---|
| 页面标题 | "采购项目列表" | "采购项目列表" | ✅ |
| 头部右上角按钮 | "+ 新建项目"（蓝色实心） | "+ 新建项目"（蓝色实心） | ✅ |
| 筛选栏字段 | 场景/状态/搜索框/重置 | 场景/状态/搜索框/重置 | ✅ |
| 表格列顺序 | 名称-场景-属性-方式-预算-状态-时间-操作 | 名称-场景-预算-状态-时间-操作 | ❌ 缺：属性、方式 |
| 操作列按钮 | 查看/编辑/生成文件/删除 | 查看/编辑/删除 | ❌ 缺：生成文件 |
| 状态标签颜色 | draft=灰，archived=绿 | draft=灰，archived=灰 | ❌ archived 颜色错 |

## 布局结构

- 整体布局：✅ 顶部 header + 筛选栏 + 表格 ← 一致
- 卡片间距：⚠️ 实际比原型紧 8px（可调）
- 表格行高：✅ 一致

## 颜色 / 字体

- 主色调：✅ 蓝（#1d4ed8）
- 字体：✅ 默认 SF Pro
- 链接色：✅ 蓝

## 控制台 / 网络

- console errors：0
- 4xx/5xx：1
  - GET /api/procurement/plan/list?status=archived → 500（后端问题）

## 结论

- 关键元素：6/9 一致（67%）
- 布局：通过
- 颜色：通过
- **未达 80% 阈值，需要修复**

## 推荐修复

1. 表格补齐"属性"和"采购方式"两列
2. "操作"列在 archived 状态时显示"生成文件"按钮
3. archived 状态标签改为绿色（status="success"）
4. 修后端 archived 筛选 500
```

### Step 6：判定 + 决策

- **整体一致度 ≥ 80%**：通过，告知调用者可 commit
- **60% ~ 80%**：可修，列具体修复项给调用者
- **< 60%**：严重不一致，建议回到 PRD 重新理解需求

### Step 7：清理

```javascript
preview_stop()
```

不要让 dev server 留着占端口。

## 约束

- **截图必须 fullPage**（看全），单屏截图会漏掉表格末尾、底部按钮等
- **必须看 console + network**，不能只看图（白屏页面截图也好看）
- **诚实**：80% 就 80%，不要为了过关说成 90%
- **原型图缺失时**：写到 BLOCKERS.md L2，跳过对比但仍然要截图做证据
- **登录验证码读 3 次失败**：标 L1，请求人工

## 失败处理

| 故障 | 处理 |
|---|---|
| dev server 起不来 | preview_logs 看错误，写到 BLOCKERS.md L0 |
| 页面白屏 | preview_console_logs 看 JS 报错，preview_network 看资源加载，定位根因 |
| 截图全是登录页 | 登录态丢失，重新登录 |
| 验证码识别错 | 重试 3 次，超过则人工介入 |
| 原型图找不到 | 在 docs/prototypes/ glob 一遍；找不到就 BLOCKERS.md L2 |

## 完成标志

输出一行：
```
✅ 视觉验证完成（<page>）
- 对齐度：<X>%
- 报告：artifacts/visual/<page>.diff.md
- console errors：0
- 网络异常：N
```
