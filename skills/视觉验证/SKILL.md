---
name: 视觉验证
description: 前端实现完成后，启动 dev server、跑到指定页面、截图并与原型图做差异对比。优先用 Claude Preview MCP（截图后多模态自动识图，含验证码登录）；preview 不可用时降级 Playwright headless + Read 多模态。登录成功后强制导出 storageState 给 E2E 工程师复用。当 Phase 内有前端页面且原型图存在时使用。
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
- 原型图路径（`docs/03-原型/<page>.png`）
- 目标页面 URL（带路由）
- 登录凭证（如需登录：从 `.env` 或 `docs/05-交付/实施决策.md` 取测试账号）

## Step 0：选择技术路径（强制）

```bash
# 检测 preview MCP 是否可用（你的 tools 里如果列了就可用）
# 实际判断：尝试调用 preview_list 看是否报错
```

| 情况 | 选哪条路径 |
|---|---|
| Preview MCP 可用 | ⭐ **路径 A：Preview**（首选 — 截图自动进视觉上下文，1 步识图）|
| Preview MCP 不可用（用户没装/sub-agent tools 没列）| **路径 B：Playwright + Read**（兜底）|

如果既没 Preview MCP 也没 Playwright（极少）→ 写 L0 BLOCKER 求人工。

---

## 路径 A：Preview MCP（首选）

### A.1 启动 dev server

```javascript
preview_start({
  command: "pnpm dev",
  cwd: "<frontend-worktree-path>",
  port: 3300,
  ready_timeout_seconds: 120
})
```

### A.2 登录（如果需要）

#### A.2.1 检查 storageState 是否存在

```bash
[ -f ".auto-dev/state/auth.json" ] && echo "已有登录态，可注入" || echo "需要新登录"
```

如果有，直接注入到 Preview：

```javascript
// 读取 storageState 并通过 preview_eval 注入 cookies + localStorage
const state = JSON.parse(/* read .auto-dev/state/auth.json */);
preview_navigate({ url: "http://localhost:3300/" });
preview_eval({ code: `
  ${state.cookies.map(c => `document.cookie = '${c.name}=${c.value}; path=${c.path}';`).join('\n')}
  ${state.origins[0]?.localStorage.map(({ name, value }) =>
    `localStorage.setItem('${name}', \`${value}\`);`).join('\n') || ''}
` });
preview_navigate({ url: "<目标页面 URL>" });  // 重新跳转，cookies 已生效
```

注入后访问目标页 → 检查是否仍跳登录（如跳了说明 storageState 过期，走 A.2.2 重新登录）。

#### A.2.2 全新登录（含验证码）

```javascript
preview_navigate({ url: "http://localhost:3300/login" })
preview_screenshot({ path: ".auto-dev/state/captcha.png", fullPage: false })

// 你是 Opus 多模态，截图自动进上下文 → 直接识别验证码字符
// 例如识别出 "K3F9"

preview_fill({ selector: "input[name=username]", value: "<admin>" })
preview_fill({ selector: "input[name=password]", value: "<password>" })
preview_fill({ selector: "input[name=captcha]", value: "K3F9" })
preview_click({ selector: "button[type=submit]" })

// 等登录成功（URL 跳转）
preview_eval({ code: "new Promise(r => setTimeout(r, 2000))" })

// ⭐ 强制导出 storageState 给 E2E 复用
const stateJson = await preview_eval({ code: `(() => {
  const cookies = document.cookie.split('; ').filter(Boolean).map(c => {
    const [name, ...v] = c.split('=');
    return { name, value: v.join('='), domain: location.hostname, path: '/', httpOnly: false, secure: location.protocol === 'https:', sameSite: 'Lax' };
  });
  const origins = [{
    origin: location.origin,
    localStorage: Object.entries(localStorage).map(([name, value]) => ({ name, value }))
  }];
  return JSON.stringify({ cookies, origins }, null, 2);
})()` });

// 用 Write 工具把 stateJson 存到 .auto-dev/state/auth.json
```

⚠️ 验证码识别失败重试 3 次 → 写 L1 BLOCKER：「需要人工辅助登录」

### A.3 跑到目标页面

```javascript
preview_navigate({ url: "<目标页面 URL>" })
preview_eval({ code: "new Promise(r => setTimeout(r, 2000))" })  // 等首屏渲染
```

### A.4 截图

```javascript
preview_screenshot({
  path: "docs/04-测试/视觉对比/<page-name>.png",
  fullPage: true   // ⭐ 必须 fullPage
})
```

### A.5 检查 console + network

```javascript
preview_console_logs()  // 看有没有 [error] / [PAGE-ERR]
preview_network()        // 看有没有 4xx/5xx
```

### A.6 清理

```javascript
preview_stop()
```

---

## 路径 B：Playwright + Read（兜底）

前提：项目根有 `.auto-dev/e2e/`（已含 playwright runtime + node_modules）。如果 init 时没复制，先：

```bash
cd .auto-dev/e2e && npm init -y && npm i -D @playwright/test && npx playwright install chromium
```

### B.1 启动 dev server

```bash
cd <frontend-worktree>
pnpm dev > /tmp/dev.log 2>&1 &
DEV_PID=$!
# 等端口 listening
for i in {1..60}; do
  curl -sf http://localhost:3300 >/dev/null && break
  sleep 2
done
```

### B.2 登录（如需要）

#### B.2.1 storageState 已存在
直接进 B.3，Playwright 起 context 时传 `storageState`。

#### B.2.2 全新登录（含验证码）

写脚本 `.auto-dev/e2e/login.mjs`：

```javascript
import { chromium } from 'playwright';

const url = 'http://localhost:3300/login';
const browser = await chromium.launch({ headless: true });
const ctx = await browser.newContext();
const page = await ctx.newPage();

await page.goto(url);
await page.locator('input[name=captcha]').first().scrollIntoViewIfNeeded();
// 截验证码图（精确到验证码 div）
await page.locator('img[alt*=captcha], img.captcha, #captcha').screenshot({
  path: '.auto-dev/state/captcha.png'
});

// 暂停脚本，等外部填入验证码
console.log('CAPTCHA_SAVED');
process.exit(0);
```

跑：
```bash
cd .auto-dev/e2e && node login.mjs
```

→ **Read** `.auto-dev/state/captcha.png`（多模态识别验证码字符）

写脚本 `.auto-dev/e2e/login-submit.mjs`：

```javascript
import { chromium } from 'playwright';
import fs from 'fs';

const CAPTCHA = '<识别出的字符>';   // 这一行由 sub-agent 替换
const USERNAME = process.env.E2E_USER || 'admin';
const PASSWORD = process.env.E2E_PASS || '';

const browser = await chromium.launch({ headless: true });
const ctx = await browser.newContext();
const page = await ctx.newPage();

await page.goto('http://localhost:3300/login');
await page.fill('input[name=username]', USERNAME);
await page.fill('input[name=password]', PASSWORD);
await page.fill('input[name=captcha]', CAPTCHA);
await Promise.all([
  page.waitForURL(url => !url.toString().includes('/login'), { timeout: 10000 }),
  page.click('button[type=submit]'),
]);

// ⭐ 导出 storageState
await ctx.storageState({ path: '.auto-dev/state/auth.json' });
console.log('AUTH_SAVED');

await browser.close();
```

跑：
```bash
cd .auto-dev/e2e && node login-submit.mjs
```

⚠️ 验证码识别失败重试 3 次 → L1 BLOCKER。

### B.3 截图（用 storageState 跳过登录）

写脚本 `.auto-dev/e2e/screenshot.mjs`：

```javascript
import { chromium } from 'playwright';

const browser = await chromium.launch({ headless: true });
const ctx = await browser.newContext({
  storageState: '.auto-dev/state/auth.json'   // 直接载入登录态
});
const page = await ctx.newPage();

const consoleErrors = [];
const networkErrors = [];
page.on('console', msg => msg.type() === 'error' && consoleErrors.push(msg.text()));
page.on('response', resp => resp.status() >= 400 && networkErrors.push(`${resp.status()} ${resp.url()}`));

await page.goto('<目标页面 URL>', { waitUntil: 'networkidle' });
await page.screenshot({ path: 'docs/04-测试/视觉对比/<page-name>.png', fullPage: true });

console.log('CONSOLE_ERRORS:', JSON.stringify(consoleErrors));
console.log('NETWORK_ERRORS:', JSON.stringify(networkErrors));

await browser.close();
```

跑后从 stdout 收集 errors 信息。

### B.4 清理

```bash
kill $DEV_PID 2>/dev/null
```

---

## Step 5（共用）：对比原型

无论走 A 还是 B，最后都要做这一步：

直接 Read 两个文件（多模态视觉理解）：
1. 实际截图：`docs/04-测试/视觉对比/<page>.png`
2. 原型图：`docs/03-原型/<page>.png`

逐项对比，输出 `docs/04-测试/视觉对比/<page>.diff.md`：

```markdown
# 视觉差异报告：<page-name>

**页面**：<URL>
**原型**：docs/03-原型/<page>.png
**实际**：docs/04-测试/视觉对比/<page>.png
**采集方式**：Preview MCP / Playwright headless

## 整体对齐度评分：<X>%

## 关键元素核对

| 元素 | 原型 | 实际 | 一致？ |
|---|---|---|---|
| 页面标题 | "采购项目列表" | "采购项目列表" | ✅ |
| 表格列顺序 | 名称-场景-属性-方式-预算-状态-时间-操作 | 名称-场景-预算-状态-时间-操作 | ❌ 缺：属性、方式 |
| 状态标签颜色 | draft=灰，archived=绿 | draft=灰，archived=灰 | ❌ archived 颜色错 |

## 控制台 / 网络

- console errors：N
- 4xx/5xx：K
  - GET /api/xxx → 500（后端问题）

## 结论

- 关键元素：6/9 一致（67%）
- **未达 80% 阈值，需要修复**

## 推荐修复
1. ...
```

## Step 6（共用）：判定 + 决策

- **整体一致度 ≥ 80%**：通过，告知调用者可 commit
- **60% ~ 80%**：可修，列具体修复项给调用者
- **< 60%**：严重不一致，建议回到 PRD 重新理解需求

## 约束

- **截图必须 fullPage**（看全），单屏截图会漏掉表格末尾、底部按钮等
- **必须看 console + network**，不能只看图（白屏页面截图也好看）
- **诚实**：80% 就 80%，不要为了过关说成 90%
- **登录成功后必须导出 `.auto-dev/state/auth.json`**（Preview 路径用 preview_eval 导出，Playwright 路径用 ctx.storageState）—— E2E 工程师后续会复用
- **原型图缺失时**：写到 docs/05-交付/阻塞登记.md L2，跳过对比但仍然要截图做证据
- **登录验证码读 3 次失败**：标 L1，请求人工

## 失败处理

| 故障 | 处理 |
|---|---|
| dev server 起不来 | 看启动日志，写到 docs/05-交付/阻塞登记.md L0 |
| 页面白屏 | console errors + network 定位根因 |
| 截图全是登录页 | 登录态丢失，重走 A.2.2 / B.2.2 |
| 验证码识别错 | 重试 3 次，超过则 L1 BLOCKER 求人工 |
| 原型图找不到 | 在 docs/03-原型/ glob 一遍；找不到就 L2 BLOCKER |
| Preview 和 Playwright 都不可用 | L0 BLOCKER，求人工配 MCP 或装 Playwright |

## 完成标志

```
✅ 视觉验证完成（<page>）
- 采集方式：Preview MCP / Playwright headless
- 对齐度：<X>%
- 报告：docs/04-测试/视觉对比/<page>.diff.md
- console errors：N
- 网络异常：K
- 登录态：✅ 已保存到 .auto-dev/state/auth.json（如登录过）
```
