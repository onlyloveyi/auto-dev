---
name: visual-verify
description: After frontend implementation is complete, start the dev server, navigate to the target page, take a screenshot, and diff it against the prototype. Prefer the Claude Preview MCP (multimodal auto image recognition after screenshot, including captcha login); when preview is unavailable, fall back to Playwright headless + Read multimodal. After a successful login, force-export storageState for the e2e-engineer to reuse. Use when the Phase contains a frontend page and a prototype exists.
---

# visual-verify

After the frontend is written, do not just judge it by whether you are satisfied — it must be compared against the prototype, otherwise you get "thought you did it right, actually far off" — this is the single biggest lesson from the harness history.

> **TASK_DIR 由调用方（fullstack-implementer 的 dispatch prompt）提供**（任务档案夹，如 `docs/tasks/20260711-xxx`）；本 skill 的任务级读写（截图 / diff 报告 / 原型功能清单 / 现状基线）一律落在 `${TASK_DIR}` 下。调用 `.auto-dev/e2e/` 下的通用脚本（baseline-screenshots.mjs / visual-check.mjs / playwright.config.ts）前，必须先 `export AUTODEV_TASK_DIR="${TASK_DIR}"` —— 模板从该环境变量读取输出目录，缺省会报错退出。

## When to use

- Before the fullstack-implementer agent commits the frontend
- When the user asks to "see the produced page"
- When the debugger finds a UI-divergence bug

## Inputs

- `TASK_DIR`（任务档案夹，由 dispatch prompt 提供）
- Frontend worktree path
- dev server launch command (typically `pnpm dev` or `npm run dev`)
- dev server port (typically 3000 / 3300 / 5173)
- Prototype image path (`docs/03-原型/<page>.png`)
- Target page URL (with route)
- Login credentials (if login is required: read the test account from `.auto-dev/state/credentials.yaml` — credentials never live in docs)

## ⭐ Step -1: Prototype baseline screenshot (must run once before the first visual verification)

⚠️ **From 0.5.9 onward: the prototype baseline screenshot is reused across Phases; prototypes are no longer re-shot every Phase**.

```bash
# Before the first visual verification, call the baseline screenshot script once (init has already copied it to .auto-dev/e2e/)
cd .auto-dev/e2e
export AUTODEV_TASK_DIR="${TASK_DIR}"   # 任务档案夹，如 docs/tasks/20260711-xxx
node baseline-screenshots.mjs "$(pwd)/../.."
# Output: ${TASK_DIR}/测试/视觉对比/原型基线/<page_id>.png
```

For subsequent Phase N visual verification, compare `${TASK_DIR}/测试/视觉对比/Phase${N}-真实截图/<page>.png` against `${TASK_DIR}/测试/视觉对比/原型基线/<page>.png` — no longer wasting time restarting Playwright + running the prototype HTML every time.

**Trigger timing**:
- After init completes (first time) / Phase 0 / user explicitly calls "refresh prototype baseline"
- Skip if it already exists; manually re-run after the user changes the prototype HTML

## Step 0: Choose the technical path

**Core principle**: use **Playwright** for login (end-to-end verified, universal for all projects since 0.5.7); for visual diff, Preview or Playwright headless are both acceptable.

| Task | Recommended tool | Why |
|---|---|---|
| **Login + export storageState** | **Playwright** (required)| `ctx.storageState()` grabs all cookies (including httpOnly) + localStorage, universal for all projects; the Preview path uses `document.cookie` and cannot get httpOnly cookies, so it only works for token-in-localStorage projects like jeecg |
| Visual verification screenshot | Preview preferred, Playwright fallback | Preview gives a better synchronous interactive experience; Playwright does not depend on MCP |
| Debug-inspect "what the page looks like" | Preview | One line to inspect, like in a browser |

---

## ⚠️ Fail loudly, never silently downgrade (v0.6 S1.4)

preview unavailable → use Playwright (a designed, normal dual path, not a downgrade). But **if both preview and Playwright cannot get a real screenshot**, **never** degrade to "read source code and diff" pretending to have verified — that was exactly the 0.5.6 incident. In this case:
- Do not declare visual verification passed;
- Write `${TASK_DIR}/交付/阻塞登记.md` and mark **L1 (harness category)**: "Visual verification cannot obtain a real screenshot (preview + playwright both unavailable)";
- Suggest running `/auto-dev:doctor` to troubleshoot MCP / dependencies.

## Standard flow (4 main steps + 2 shared steps = 6 steps)

### Step 1: Start the dev server

```bash
cd <frontend-worktree>
pnpm dev > .auto-dev/logs/front-dev.log 2>&1 &
DEV_PID=$!
# Wait for port listening
until curl -sf http://localhost:3300 >/dev/null; do sleep 2; done
```

Or use the Preview MCP (when needed):
```javascript
preview_start({ command: "pnpm dev", cwd: "<frontend-worktree>", port: 3300, ready_timeout_seconds: 120 })
```

### Step 2: Login + export storageState (**unified use of Playwright, verified**)

#### Step 2.1 Check whether storageState exists + is valid

```bash
if [ -f .auto-dev/state/auth.json ]; then
  # Run a 1-line verification: visit a protected page, see whether it redirects to login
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

Output `VALID` → jump to Step 3.
Output `EXPIRED` or the file does not exist → go to Step 2.2 to rebuild.

#### Step 2.2 Fresh login (including captcha recognition)

⭐ **Directly use the 0.5.7 verified template**:

```bash
# 1. (first time) Write the login config .auto-dev/state/login.config.json
#    Refer to .auto-dev/state/login.config.example.json (init has already copied it)
#    typical:
#      url_base: http://localhost:3300
#      login_path: /login
#      input_order: [username, password, captcha]
#      username/password: test account

# 2. Start the login script (run in background, wait for captcha input)
cd .auto-dev/e2e
node playwright-login.mjs "$(pwd)/../.." > ../logs/login.log 2>&1 &
LOGIN_PID=$!

# 3. Wait for captcha.png to appear (poll)
until [ -f ../state/captcha.png ] && grep -q "WAITING_FOR_CAPTCHA_INPUT" ../logs/login.log; do sleep 2; done

# 4. ⭐ Read .auto-dev/state/captcha.png (you are a multimodal Opus, read the image and recognize the characters)
#    For example, recognize "PnAj"

# 5. Write the recognized result → script continues
echo -n "PnAj" > ../state/captcha-input.txt

# 6. Wait for the script to finish
until grep -qE "DONE|LOGIN_FAILED|TIMEOUT" ../logs/login.log; do sleep 2; done

# 7. Check the result
grep -E "STORAGESTATE_VALID|COOKIE_COUNT|LOCAL_STORAGE_KEYS" ../logs/login.log
# Expected: STORAGESTATE_VALID: YES ✅
```

If `LOGIN_FAILED` → look at `.auto-dev/state/after-login-page.png` to debug; possibly the captcha was misrecognized (retry the entire Step 2.2, up to 3 times); or the account/password is wrong (write to `${TASK_DIR}/交付/阻塞登记.md` L1 and request human help).

On success `.auto-dev/state/auth.json` is ready, containing:
- All cookies (including httpOnly; the session cookie of Spring Security projects lives here)
- All localStorage (the token of JeecgBoot projects lives here)

### Step 3: Navigate to the target page and screenshot (Preview preferred / Playwright fallback)

#### Step 3.1 Preview MCP path (if available)

Inject storageState into preview (non-httpOnly cookies + localStorage):

```javascript
const auth = /* Read .auto-dev/state/auth.json */;
preview_navigate({ url: "http://localhost:3300/" })
preview_eval({ code: `
  ${auth.cookies.filter(c => !c.httpOnly).map(c => `document.cookie = '${c.name}=${c.value}; path=${c.path}';`).join('\n')}
  ${(auth.origins[0]?.localStorage || []).map(o => `localStorage.setItem('${o.name}', \`${o.value}\`);`).join('\n')}
` })
preview_navigate({ url: "<目标 URL>" })

// ⚠️ Note: preview cannot get httpOnly cookies.
//    If the project uses a Spring Security session (httpOnly), preview still redirects to login after injection!
//    In this case, downgrade to Step 3.2

preview_screenshot({ path: "${TASK_DIR}/测试/视觉对比/<page>.png", fullPage: true })
preview_console_logs()
preview_network()
preview_stop()
```

#### Step 3.2 Playwright path (recommended, most universal — **from 0.5.9 onward, directly call the generic script**)

⭐ **Do not hand-write a playwright script for each Phase** — use `.auto-dev/e2e/visual-check.mjs` which init has already copied:

```bash
# Generic invocation (replaces each Phase's own visualN.js)
cd .auto-dev/e2e
export AUTODEV_TASK_DIR="${TASK_DIR}"   # 任务档案夹，如 docs/tasks/20260711-xxx（脚本缺它会报错退出）
node visual-check.mjs "$(pwd)/../.." \
  --phase 2 \
  --routes "/procurement/plan/list,/procurement/plan/create,/procurement/plan/123/review" \
  --base-url http://localhost:3300

# Output:
# - Screenshots: ${TASK_DIR}/测试/视觉对比/Phase2-真实截图/<route-slug>.png
# - stdout JSON: contains console_errors / network_errors counts
```

Built into the script:
- Automatically reuses login state via `.auto-dev/state/auth.json` (if present)
- Automatically collects console errors + 4xx/5xx network errors
- Viewport 1440×900 (aligned with the design draft)

⚠️ Do not hand-write `node screenshot.mjs` anymore — the generic script is reusable across Phases + configuration is unified.

### Step 4: Cleanup

```bash
kill $DEV_PID 2>/dev/null  # If you started pnpm dev yourself
# or preview_stop()
```

---

## Step 5 (shared): ⭐ Double check (**from 0.5.8 onward: mandatory item-by-item check of the prototype checklist + LLM visual diff**)

### Step 5.1 ⭐ Item-by-item check of the prototype checklist yaml (**mandatory, no skipping allowed**)

Read `${TASK_DIR}/需求/原型功能清单.yaml`, find the component / interaction corresponding to the current page, and **test each item for real**:

```bash
# Get all elements of this page
# Prefer yq; if not available, use python
if command -v yq >/dev/null 2>&1; then
  yq '.prototypes[] | select(.page_id == "plan-review") | .components[]' "${TASK_DIR}/需求/原型功能清单.yaml"
else
  python3 -c "
import yaml,sys,json
d = yaml.safe_load(open('${TASK_DIR}/需求/原型功能清单.yaml'))
for p in d.get('prototypes', []):
    if p.get('page_id') == 'plan-review':
        print(json.dumps(p.get('components', []), ensure_ascii=False, indent=2))
"
fi
```

For each `element`, check whether it actually exists on the page:

```javascript
// Path A (Preview): preview_eval checks the DOM
preview_eval({ code: `!!document.querySelector('[data-lucide="grip-vertical"]')` })

// Path B (Playwright): page.locator(...).count() > 0
const gripCount = await page.locator('[data-lucide="grip-vertical"]').count();
```

For each `interaction`, **test it once for real** (not just check whether the DOM exists):

```javascript
// drag-reorder: simulate a drag
await page.locator('.chapter-item').nth(0).dragTo(page.locator('.chapter-item').nth(2));
// Then check whether the order changed + whether it triggered PUT /sections/order

// delete-chapter: click the delete button
const before = await page.locator('.chapter-item').count();
await page.locator('.chapter-item').first().locator('[data-lucide="x"]').click();
await page.locator('button:has-text("确定")').click();
const after = await page.locator('.chapter-item').count();
console.log('CHAPTERS_BEFORE:', before, 'AFTER:', after);   // should be -1

// add-chapter: click add → fill the form → submit
await page.locator('button:has-text("添加章节")').click();
await page.locator('input[placeholder*="章节标题"]').fill('测试章节');
await page.locator('button:has-text("生成")').click();
```

### Step 5.2 LLM visual diff (fallback, cannot replace 5.1)

Directly Read both files (multimodal visual understanding):
1. Actual screenshot: `${TASK_DIR}/测试/视觉对比/<page>.png`
2. Prototype image: `docs/03-原型/<page>.png`

Diff item by item, output `${TASK_DIR}/测试/视觉对比/<page>.diff.md`:

```markdown
# Visual diff report: <page-name>

**Page**: <URL>
**Prototype**: docs/03-原型/<page>.png
**Actual**: ${TASK_DIR}/测试/视觉对比/<page>.png
**Capture method**: Preview MCP / Playwright headless

## Overall alignment score: <X>%

## Key element check

| Element | Prototype | Actual | Consistent? |
|---|---|---|---|
| Page title | "采购项目列表" | "采购项目列表" | ✅ |
| Table column order | 名称-场景-属性-方式-预算-状态-时间-操作 | 名称-场景-预算-状态-时间-操作 | ❌ Missing: 属性, 方式 |
| Status tag color | draft=gray, archived=green | draft=gray, archived=gray | ❌ archived color wrong |

## Console / Network

- console errors: N
- 4xx/5xx: K
  - GET /api/xxx → 500 (backend issue)

## Conclusion

- Key elements: 6/9 consistent (67%)
- **Did not reach the 80% threshold, needs fixing**

## Recommended fixes
1. ...
```

## Step 6 (shared): Verdict + decision (dual threshold from 0.5.8 onward)

> ⭐ **v0.8 — when there is NO prototype (`${TASK_DIR}/需求/原型功能清单.yaml` has `prototypes: []`)**: Threshold 1 below does NOT apply (nothing to diff against). Verify against the **requirement-derived** checklist (`source: requirement`) instead, still take a full-page screenshot + check console/network, and (brownfield) compare against the **现状基线** `${TASK_DIR}/需求/现状基线/<page>.png` to ensure untouched areas didn't regress, **and run Threshold 3 (设计质量) below — 无原型 ≠ 可以丑**. Do not block the commit on a non-existent prototype.
>
> ⭐ **v0.8 — brownfield (增量任务)**: the old prototype may be stale. Truth order = `新需求 > 当前 app 现状(现状基线) > 老原型`. Diff the new requirement's intended changes against the result, and diff everything else against 现状基线 (no regression). A 原型-vs-现状 conflict not covered by the requirement → `${TASK_DIR}/需求/不确定项.md` ([必答]), not a fail.

**Threshold 1 (hard, only when the prototype checklist is non-empty): prototype checklist elements + interactions must be 100% implemented**

```
elements implementation rate = number of implemented elements / total elements in prototype checklist
interactions pass rate = number of tested-and-passed interactions / total interactions in prototype checklist

If either is < 100% → ❌ not allowed to commit, write an L1 BLOCKER and pull in the debugger
```

**Threshold 2 (soft): LLM visual alignment ≥ 80%**

Only checked after threshold 1 passes:
- ≥ 80%: pass
- 60-80%: can pass after fixing minor details
- < 60%: seriously inconsistent, go back to PRD

**From 0.5.8 onward: a missing prototype-checklist element is a ❌ not-passed hard condition**; no longer papering over it with the 80% threshold.

**Threshold 3 (soft, ⭐ v0.9.2 — applies ONLY when `prototypes: []`, i.e. model-improvised "自己发挥" UI): 设计质量**

无原型时没有原型可比，但**不等于可以丑**。对截图逐项核：
- **通用设计 checklist**：间距/留白一致（统一标尺，不是东一块西一块）· 视觉层级清晰（主次/字阶/权重）· 文字-背景对比度够（可读 + 可达性）· 元素对齐（网格/基线）· **空态/错误态/loading 态都有像样 UI**（不是裸"暂无数据"）· 响应式不破版。
- **⭐ brownfield 风格一致性（硬性）**：色/字/圆角/间距/组件用法与**既有系统一致**——对照 `RECON.md` 设计系统 + `${TASK_DIR}/需求/现状基线/` 同类样板页；**冒出新主色 / 换了组件库 / 间距圆角跟全站不一样 = 不通过**。这就是"与已有系统风格保持一致 + UIUX 友好"的那道闸。
- **判定**：明显不达标 → 回 fullstack-implementer 调 → 重截，达标才放行（软闸：不像"清单缺项"那样硬卡 commit，但必须**诚实记录分数 + 问题清单**，不许蒙混）。
- **⭐ 同页组件一致性对照（v0.9.4，无原型/brownfield 必做）**：同一表单/同一页面内的**同类控件逐对核对**——两个下拉/两个上传/两个日期选择器，数据源方式、组件封装、交互风格必须同源同款；**不同源/不同风格 = 告警**（复盘 #3：同一表单里"规则分类"用 a-select、"风险指标"用查主库的 JDictSelectTag → 子库项目下拉恒空，presence 级检查抓不到）。核对时**每个下拉都真点开看有没有选项**，空下拉不算实现。
- **装了 `ui-ux-pro-max` skill** → 跑它的 review/check 出更细评分与改进项（greenfield 选风格 / brownfield 查一致性都行）；没装则用上面的内置 checklist。
- ⚠️ **多模态判定建议 Opus**：打分要看截图，GLM 视觉弱——`glm-run` 实现段可先记录，**留待收尾 Opus（`/auto-dev:accept` 的 verifier）复核设计质量**。

**Threshold 4（⭐ v0.9.4 — D 类 UX 启发式清单，有无原型都跑；可枚举、非审美，逐项打钩）**

这些项原型对比和"元素在+能点"都抓不到，却是用户实用第一天就撞上的（v0.9.4 复盘 #4/#6 + 体验毛刺全属此类）：
- [ ] **空态引导**：列表/下拉/结果为空时有引导文案（下拉加 notFoundContent），不是空白
- [ ] **必填死胡同**：每个必填字段在"可选项为零"时用户有出路（引导创建/提示原因），不是保存永远点不动
- [ ] **主功能入口可见性**：本次新功能入口 ≤1 次点击可见（默认收起的折叠区内=不可见，需 Brief 用户拍过板）
- [ ] **配色纪律**：截图里出现的强调色都在既有 palette 内（新色需 Brief 用户拍过板）
- [ ] **贴边与遮挡**：控件不贴容器边缘；绝对定位元素（如 show-count 字数统计）不压住按钮/其他控件
- [ ] **操作反馈**：生成/提交等待有 loading 文案；影响已出结果的修改有"结果已过期"类提示

判定同 Threshold 3（软闸：不硬卡 commit，但**逐项打钩记进 `.diff.md`**，不达标项回调后重截；不许静默跳过）。

## Constraints

- **Screenshots must be fullPage** (see the whole thing); a single-viewport screenshot will miss the end of a table, bottom buttons, etc.
- **You must look at console + network**, not just the image (a white-screen page also looks fine in a screenshot)
- **Be honest**: 80% is 80%, do not claim 90% just to pass
- **After a successful login you must export `.auto-dev/state/auth.json`** (Preview path exports via preview_eval, Playwright path exports via ctx.storageState) — the e2e-engineer will reuse it later
- **When the prototype image is missing**: write to `${TASK_DIR}/交付/阻塞登记.md` L2, skip the prototype diff but still take a full-page screenshot as evidence + check console/network. **Brownfield**: capture/use `${TASK_DIR}/需求/现状基线/<page>.png` as the regression reference instead of the prototype.
- **If reading the login captcha fails 3 times**: mark L1, request human help

## Failure handling

| Failure | Handling |
|---|---|
| dev server cannot start | Check the launch log, write to `${TASK_DIR}/交付/阻塞登记.md` L0 |
| Page is white screen | Use console errors + network to locate the root cause |
| All screenshots are the login page | Login state lost, re-run Step 2.2 (fresh login) |
| Captcha misrecognized | Retry 3 times, beyond that raise an L1 BLOCKER requesting human help |
| Prototype image cannot be found | Glob once in docs/03-原型/; if not found, raise an L2 BLOCKER |
| Both Preview and Playwright are unavailable | L0 BLOCKER, request human help to configure MCP or install Playwright |

## Completion marker

```
✅ Visual verification complete (<page>)
- Capture method: Preview MCP / Playwright headless
- Alignment: <X>%
- Report: ${TASK_DIR}/测试/视觉对比/<page>.diff.md
- console errors: N
- Network anomalies: K
- Login state: ✅ saved to .auto-dev/state/auth.json (if logged in)
```
