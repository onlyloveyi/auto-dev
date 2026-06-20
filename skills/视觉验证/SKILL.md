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

## ⭐ Step -1：原型基线截图（首次跑视觉验证前必做一次）

⚠️ **0.5.9 起：原型基线截图跨 Phase 复用，不再每 Phase 重新截原型**。

```bash
# 首次跑视觉验证前，调一次基线截图脚本（init 已复制到 .auto-dev/e2e/）
cd .auto-dev/e2e
node baseline-screenshots.mjs "$(pwd)/../.."
# 输出：docs/04-测试/视觉对比/原型基线/<page_id>.png
```

后续 Phase N 视觉验证时，对比 `docs/04-测试/视觉对比/Phase${N}-真实截图/<page>.png` 与 `docs/04-测试/视觉对比/原型基线/<page>.png` —— 不再每次重启 Playwright + 跑原型 HTML 浪费时间。

**触发时机**：
- init 完成后（首次） / Phase 0 / 用户主动调"刷新原型基线"
- 已存在则跳过；用户改了原型 HTML 后手动重跑

## Step 0：技术路径选择

**核心原则**：登录用 **Playwright**（已端到端验证，0.5.7 起所有项目通用）；视觉对比可选 Preview 或 Playwright headless。

| 任务 | 推荐工具 | 为什么 |
|---|---|---|
| **登录 + 导出 storageState** | **Playwright**（必须）| `ctx.storageState()` 拿全 cookies（含 httpOnly）+ localStorage，对所有项目通用；Preview 路径用 `document.cookie` 拿不到 httpOnly cookies，只对 jeecg 这种 token-in-localStorage 项目能用 |
| 视觉验证截图 | Preview 优先，Playwright 兜底 | Preview 同步交互体验好；Playwright 不依赖 MCP |
| 调试探查"页面长啥样" | Preview | 一行一调像在浏览器 |

---

## ⚠️ 失败要吵闹，别静默降级（v0.6 S1.4）

preview 不可用 → 用 Playwright（设计内的正常双路，不算降级）。但**如果 preview 和 Playwright 都拿不到真实截图**，**绝不**退化成"读源码比对"假装验证过——那正是 0.5.6 的事故。此时：
- 不许声明视觉验证通过；
- 写 `docs/05-交付/阻塞登记.md` 标 **L1（harness 类）**：「视觉验证无法获得真实截图（preview + playwright 均不可用）」；
- 提示跑 `/auto-dev:doctor` 排查 MCP / 依赖。

## 标准流程（4 主步 + 2 共用步 = 6 步）

### Step 1：启动 dev server

```bash
cd <frontend-worktree>
pnpm dev > .auto-dev/logs/front-dev.log 2>&1 &
DEV_PID=$!
# 等端口 listening
until curl -sf http://localhost:3300 >/dev/null; do sleep 2; done
```

或用 Preview MCP（需要时）：
```javascript
preview_start({ command: "pnpm dev", cwd: "<frontend-worktree>", port: 3300, ready_timeout_seconds: 120 })
```

### Step 2：登录 + 导出 storageState（**统一用 Playwright，已验证**）

#### Step 2.1 检查 storageState 是否存在 + 有效

```bash
if [ -f .auto-dev/state/auth.json ]; then
  # 跑一次 1-行验证：访问受保护页，看是否跳 login
  node -e "import('playwright').then(async ({chromium}) => {
    const b = await chromium.launch({headless:true});
    const c = await b.newContext({storageState:'.auto-dev/state/auth.json'});
    const p = await c.newPage();
    await p.goto('http://localhost:3300/').catch(()=>{});
    await p.waitForTimeout(2000);
    console.log(p.url().includes('/login') ? 'EXPIRED' : 'VALID');
    await b.close();
  })"
fi
```

输出 `VALID` → 跳到 Step 3。
输出 `EXPIRED` 或文件不存在 → 走 Step 2.2 重建。

#### Step 2.2 全新登录（含验证码识别）

⭐ **直接用 0.5.7 已验证模板**：

```bash
# 1. （首次）写登录配置 .auto-dev/state/login.config.json
#    参考 .auto-dev/state/login.config.example.json（init 已复制）
#    typical：
#      url_base: http://localhost:3300
#      login_path: /login
#      input_order: [username, password, captcha]
#      username/password: 测试账号

# 2. 启动登录脚本（后台跑，等验证码输入）
cd .auto-dev/e2e
node playwright-login.mjs "$(pwd)/../.." > ../logs/login.log 2>&1 &
LOGIN_PID=$!

# 3. 等 captcha.png 出现（轮询）
until [ -f ../state/captcha.png ] && grep -q "WAITING_FOR_CAPTCHA_INPUT" ../logs/login.log; do sleep 2; done

# 4. ⭐ Read .auto-dev/state/captcha.png（你是多模态 Opus，看图识别字符）
#    例如识别出 "PnAj"

# 5. 写入识别结果 → 脚本继续
echo -n "PnAj" > ../state/captcha-input.txt

# 6. 等脚本完成
until grep -qE "DONE|LOGIN_FAILED|TIMEOUT" ../logs/login.log; do sleep 2; done

# 7. 看结果
grep -E "STORAGESTATE_VALID|COOKIE_COUNT|LOCAL_STORAGE_KEYS" ../logs/login.log
# 期望：STORAGESTATE_VALID: YES ✅
```

如果 `LOGIN_FAILED` → 看 `.auto-dev/state/after-login-page.png` debug；可能验证码识别错（重试整个 Step 2.2，最多 3 次）；或者账号密码不对（写到 docs/05-交付/阻塞登记.md L1 求人工）。

成功后 `.auto-dev/state/auth.json` 已就绪，含：
- 全部 cookies（包括 httpOnly，Spring Security 派项目的 session cookie 在这）
- 全部 localStorage（JeecgBoot 派项目的 token 在这）

### Step 3：跑到目标页面截图（Preview 优先 / Playwright 兜底）

#### Step 3.1 Preview MCP 路径（如果可用）

注入 storageState 给 preview（非 httpOnly cookies + localStorage）：

```javascript
const auth = /* Read .auto-dev/state/auth.json */;
preview_navigate({ url: "http://localhost:3300/" })
preview_eval({ code: `
  ${auth.cookies.filter(c => !c.httpOnly).map(c => `document.cookie = '${c.name}=${c.value}; path=${c.path}';`).join('\n')}
  ${(auth.origins[0]?.localStorage || []).map(o => `localStorage.setItem('${o.name}', \`${o.value}\`);`).join('\n')}
` })
preview_navigate({ url: "<目标 URL>" })

// ⚠️ 注意：preview 拿不到 httpOnly cookies。
//    如果项目用 Spring Security session（httpOnly），preview 注入后仍会跳登录！
//    这种情况降级到 Step 3.2

preview_screenshot({ path: "docs/04-测试/视觉对比/<page>.png", fullPage: true })
preview_console_logs()
preview_network()
preview_stop()
```

#### Step 3.2 Playwright 路径（推荐，最通用 — **0.5.9 起直接调通用脚本**）

⭐ **不要每个 Phase 自写 playwright 脚本** — 用 init 时已复制的 `.auto-dev/e2e/visual-check.mjs`：

```bash
# 通用调用（替代各 Phase 自己的 visualN.js）
cd .auto-dev/e2e
node visual-check.mjs "$(pwd)/../.." \
  --phase 2 \
  --routes "/procurement/plan/list,/procurement/plan/create,/procurement/plan/123/review" \
  --base-url http://localhost:3300

# 输出：
# - 截图：docs/04-测试/视觉对比/Phase2-真实截图/<route-slug>.png
# - stdout JSON：含 console_errors / network_errors 计数
```

脚本内置：
- 自动用 `.auto-dev/state/auth.json` 复用登录态（如有）
- 自动收集 console errors + 4xx/5xx network errors
- viewport 1440×900（按设计稿对齐）

⚠️ 不要再自己 `node screenshot.mjs` —— 用通用脚本能跨 Phase 复用 + 配置统一。

### Step 4：清理

```bash
kill $DEV_PID 2>/dev/null  # 如果是自己起的 pnpm dev
# 或 preview_stop()
```

---

## Step 5（共用）：⭐ 双重核对（**0.5.8 起：硬性逐项核对原型功能清单 + LLM 视觉对比**）

### Step 5.1 ⭐ 原型功能清单 yaml 逐项核对（**硬性，不容许跳**）

读 `docs/03-原型/原型功能清单.yaml`，找到当前页面对应的 component / interaction，**逐项实测**：

```bash
# 拿出本页面的所有 elements
# 优先 yq，没有就用 python
if command -v yq >/dev/null 2>&1; then
  yq '.prototypes[] | select(.page_id == "plan-review") | .components[]' docs/03-原型/原型功能清单.yaml
else
  python3 -c "
import yaml,sys,json
d = yaml.safe_load(open('docs/03-原型/原型功能清单.yaml'))
for p in d.get('prototypes', []):
    if p.get('page_id') == 'plan-review':
        print(json.dumps(p.get('components', []), ensure_ascii=False, indent=2))
"
fi
```

对每个 `element`，检查实际页面是否存在：

```javascript
// 路径 A（Preview）：preview_eval 检查 DOM
preview_eval({ code: `!!document.querySelector('[data-lucide="grip-vertical"]')` })

// 路径 B（Playwright）：page.locator(...).count() > 0
const gripCount = await page.locator('[data-lucide="grip-vertical"]').count();
```

对每个 `interaction`，**实测一次**（不是只看 DOM 存在）：

```javascript
// drag-reorder：模拟拖拽
await page.locator('.chapter-item').nth(0).dragTo(page.locator('.chapter-item').nth(2));
// 然后看顺序是否变了 + 看是否触发了 PUT /sections/order

// delete-chapter：点删除按钮
const before = await page.locator('.chapter-item').count();
await page.locator('.chapter-item').first().locator('[data-lucide="x"]').click();
await page.locator('button:has-text("确定")').click();
const after = await page.locator('.chapter-item').count();
console.log('CHAPTERS_BEFORE:', before, 'AFTER:', after);   // 应该 -1

// add-chapter：点添加 → 填表 → 提交
await page.locator('button:has-text("添加章节")').click();
await page.locator('input[placeholder*="章节标题"]').fill('测试章节');
await page.locator('button:has-text("生成")').click();
```

### Step 5.2 LLM 视觉对比（兜底，不能取代 5.1）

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

## Step 6（共用）：判定 + 决策（0.5.8 起双门槛）

**门槛 1（硬性）：原型功能清单 elements + interactions 必须 100% 实现**

```
elements 实现率 = 已实现元素数 / 原型清单 elements 总数
interactions 通过率 = 实测通过交互数 / 原型清单 interactions 总数

任一 < 100% → ❌ 不许 commit，写 L1 BLOCKER 让调试工程师介入
```

**门槛 2（软性）：LLM 视觉对齐度 ≥ 80%**

仅当门槛 1 通过后再看：
- ≥ 80%：通过
- 60-80%：可修小细节后通过
- < 60%：严重不一致，回 PRD

**0.5.8 起：原型清单元素缺失是 ❌ 不通过的硬条件**，不再用 80% 阈值粉饰。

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
| 截图全是登录页 | 登录态丢失，重走 Step 2.2（全新登录） |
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
