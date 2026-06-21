---
name: recon
description: Before touching the keyboard to write code, scan the worktree to find the project's implicit conventions (database dialect, naming style, ORM, permission model, frontend stack, API wrapper, i18n), and output RECON.md. Dedicated to the Step 0 of the fullstack-implementer agent. Call it when a Phase enters the implementation stage and the agent is writing code in an unfamiliar repo for the first time.
---

# recon

> "Look around before touching the keyboard." — The previous implementation agent wrote a PostgreSQL project using MySQL syntax precisely because there was no recon.

## When to use

- **Step 0 mandatory call** of the fullstack-implementer agent
- Any implementation agent entering a worktree for the first time
- The debugger agent diagnosing bugs like "wrong format / wrong dialect / wrong path"

## Inputs

- worktree path (either frontend or backend)
- Current Phase description (to know which modules will be written this time)

## 8 recon dimensions (cannot be skipped)

> Items 1-7 are the baseline project-convention scan; item 8 is the static analysis of implicit interactions in the prototype HTML involved in this Phase (mandatory since 0.5.8).

### 1. Database and migration

```bash
# Find dialect
find . -path ./node_modules -prune -o -name "application*.yml" -print -o -name "application*.properties" -print 2>/dev/null
grep -rE "url:|jdbc:" --include="application*" . 2>/dev/null | head -5

# Find migration path and version numbers
find . -type d -name "migration" -o -name "flyway" 2>/dev/null
find . -name "V*__*.sql" 2>/dev/null | sort -V | tail -5
```

Output to RECON:
```
Dialect: postgresql / mysql / oracle / h2
Migration tool: Flyway / Liquibase / manual
Migration path: <relative path>
Version number format: V<x>.<y>.<z>__<desc>.sql
Existing maximum version number: V<x>.<y>.<z>
Naming style: snake_case / camelCase
Primary key type: bigint / int / uuid
Time field naming: create_time / created_at / gmtCreate
```

### 2. Backend framework and ORM

```bash
# Check dependencies in pom.xml / build.gradle
cat pom.xml 2>/dev/null | grep -E "spring-boot|mybatis|jpa|hibernate|lombok" | head -10
cat build.gradle 2>/dev/null | grep -E "spring-boot|mybatis|jpa|hibernate|lombok" | head -10

# Find Controller to check annotation style
find . -name "*Controller.java" -path "*/src/main/*" 2>/dev/null | head -3 | xargs head -30 2>/dev/null
```

Output to RECON:
```
Spring Boot version: <version>
JDK: <version>
ORM: MyBatis-Plus / JPA / native MyBatis
Lombok: yes / no
Controller annotations: @RestController + @RequestMapping
Unified response: Result<T> (package path: xxx)
Service naming: xxxServiceImpl extends ServiceImpl
Exception hierarchy: xxx
```

### 3. Permission / auth model

```bash
# Find permission-related items
grep -rE "@PreAuthorize|@RequiresPermissions|RouterTransition|sys_permission" --include="*.java" --include="*.ts" --include="*.vue" -l . 2>/dev/null | head -5

# JeecgBoot specific: find routing mode
grep -rE "permissionMode|asyncRoutes|backendRoutes|staticRoutesList" --include="*.ts" --include="*.js" -l . 2>/dev/null | head -3

# Inspect existing menu SQL
find . -name "*.sql" -exec grep -l "sys_permission" {} \; 2>/dev/null | head -3 | xargs head -10 2>/dev/null
```

Output to RECON:
```
Permission mode: BACK (routes loaded from sys_permission table) / FRONT (frontend static) / mixed
Menu SQL component field format: "without views/ prefix" / "with views/ prefix"
Permission annotation: @RequiresPermissions / @PreAuthorize
Frontend permission directive: v-auth='xxx'

⚠️ Key pitfalls:
- In BACK mode, do not add routes in staticRoutesList (it causes duplicate registration)
- The component field format must stay consistent with existing data
```

### 4. Frontend stack

```bash
# Check dependencies in package.json
cat package.json 2>/dev/null | python3 -c "import json,sys; d=json.load(sys.stdin); print('deps:'); [print(' ', k, v) for k,v in {**d.get('dependencies',{}), **d.get('devDependencies',{})}.items() if any(x in k for x in ['vue','react','ant-design','element','naive','tailwind','vite','pinia','vuex','router'])]" 2>/dev/null

# Router config
find . -name "*.ts" -path "*router*" 2>/dev/null | head -3 | xargs head -30 2>/dev/null
```

Output to RECON:
```
Frontend framework: Vue3 + Vite / React + Vite / Nuxt3 / Next.js
UI library: Ant Design Vue 4 / Element Plus / Naive UI
State library: Pinia / Vuex / Zustand / Redux
Lazy route loading: () => import('/@/views/xxx.vue') / () => import('@/views/xxx.vue')
Path alias: /@/ → src/  or  @/ → src/
Styles: less / scss / tailwind / unocss / css-in-js
```

### 5. API client and interceptors

```bash
# Find axios instance
grep -rE "axios.create|defHttp|http\.create" --include="*.ts" -l . 2>/dev/null | head -5
# Inspect response interceptor
find . -name "*.ts" -path "*api*" -exec grep -l "interceptor\|response\|success" {} \; 2>/dev/null | head -3
```

Output to RECON:
```
axios instance: defHttp (from /@/utils/http/axios)
Unified response fields: { success: boolean, code: number, message: string, result: T }
(Note: result, not data!)
Error interception: 401 → redirect to login; 403 → prompt no permission
Request function naming: verb + object, e.g. listPlans / createPlan / deletePlan
```

### 6. Internationalization (i18n)

```bash
# Find i18n
find . -path ./node_modules -prune -o -name "*.ts" -path "*locale*" -print 2>/dev/null | head -5
grep -rE "useI18n|\$t\(|t\('" --include="*.vue" -l . 2>/dev/null | head -3
```

Output to RECON:
```
i18n: yes / no
If yes: must go through t('xxx.yyy'); hardcoded Chinese is not allowed
locale directory: src/locales/lang/zh-CN/<module>.ts
```

### 7. Test stack

```bash
# Backend
grep -rE "junit|mockito|testcontainers" pom.xml build.gradle 2>/dev/null | head -3
find . -path "*/src/test/*" -name "*.java" 2>/dev/null | head -3

# Frontend
cat package.json 2>/dev/null | grep -E "vitest|jest|playwright|@vue/test-utils" | head -5
```

Output to RECON:
```
Backend: JUnit 5 + Mockito (+ Testcontainers / + H2)
Frontend unit test: Vitest / Jest (@vue/test-utils)
E2E: Playwright (existing .auto-dev/e2e/playwright.config.ts)
```

### 8. ⭐ Static analysis of "implicit interactions" in the prototypes involved in this Phase (mandatory)

⚠️ **Historical lesson**: The prototype HTML specified "drag handle + delete button" but the implementation agent missed it → the final product lost the feature.

Read `docs/03-原型/原型功能清单.yaml` (produced by the requirements-analyst), find the prototype HTML corresponding to the page involved in this Phase, then grep again to verify with evidence:

```bash
# Prefer yq; fall back to python if unavailable
if command -v yq >/dev/null 2>&1; then
  PHASE_PROTOTYPES=$(yq '.prototypes[] | select(.page_id == "<page_id>") | .file' docs/03-原型/原型功能清单.yaml)
else
  PHASE_PROTOTYPES=$(python3 -c "
import yaml,sys
d = yaml.safe_load(open('docs/03-原型/原型功能清单.yaml'))
for p in d.get('prototypes', []):
    if p.get('page_id') == '<page_id>':
        print(p.get('file', ''))
")
fi

for html in $PHASE_PROTOTYPES; do
  echo "=== $html ==="

  # Drag / sort
  grep -nE 'data-lucide="grip|drag-vertical"|class[^"]*"[^"]*sort|draggable="true"' "$html"

  # Delete button (icon or text)
  grep -nE 'class[^"]*"[^"]*del|data-lucide="x|trash"|<button[^>]*>.*删除' "$html"

  # Add / create
  grep -nE 'onclick.*toggle|onclick.*open.*Form|<button[^>]*>.*添加|<button[^>]*>.*新增|data-lucide="plus"' "$html"

  # Search / filter
  grep -nE '<input[^>]*type="search"|<select[^>]*>|placeholder="搜索|placeholder="筛选' "$html"

  # Tab switch / steps
  grep -nE 'class[^"]*"[^"]*tab|class[^"]*"[^"]*step|role="tab"' "$html"

  # Inline edit
  grep -nE 'contenteditable="true"|@dblclick|class[^"]*"[^"]*editable' "$html"

  # Status badge / corner mark
  grep -nE 'badge|tag-|status-dot|class[^"]*"[^"]*pulse' "$html"
done
```

**Output to the "prototype implicit interaction checklist" section of RECON**:

```markdown
## 8. Prototype implicit interaction checklist for this Phase (must implement)

### plan-review.html § chapter-sidebar

Source evidence:
- review-shared.js:48-54  `<i data-lucide="grip-vertical">` `<button class="chapter-del"><i data-lucide="x">`
- Prototype design prompt §"Chapter navigation sidebar": supports drag-sort handle, delete button shown on hover

Must implement:
- [ ] Drag handle (grip-vertical icon) + drag-sort interaction (vue.draggable / SortableJS)
- [ ] Row-end delete button (x icon, shown on hover) + confirm dialog + DELETE API call
- [ ] "Add chapter" button + input form + POST custom API call
- [ ] Progress bar + "confirmed X/Y" counter (dynamic update)
- [ ] Three-state status icon (confirmed=✓ / modified=✎ / pending=●)

⚠️ Missing any item → visual verification fails, cannot commit
```

**Never allowed**:
- Ignoring the interaction evidence grepped from the HTML **(claiming "I think it's unimportant" is not a reason)
- Using "the prototype is just a reference" as an excuse (what the prototype HTML specifies is the contract)

## Output file

Write to `<worktree>/RECON.md` (one per worktree, frontend and backend separate):

```markdown
# fullstack-implementer-勘探结果（Phase <N>）

**勘探时间**：<ISO timestamp>
**worktree**：<path>
**当前任务**：<Phase 描述简版>

## 1. 数据库
[fill in the 7 items above]

## 2. 后端
[...]

## 3. 权限
[...]

## 4. 前端
[...]

## 5. API 客户端
[...]

## 6. i18n
[...]

## 7. 测试
[...]

## ⚠️ 已识别陷阱（必须遵守）

- [ ] 用 PostgreSQL 语法（不用 MySQL ENGINE/tinyint/反引号）
- [ ] 菜单 SQL component 字段不带 'views/' 前缀
- [ ] BACK 模式不在 staticRoutesList 加路由
- [ ] 路径别名用 /@/ 而不是 @/
- [ ] axios 响应取 result 不取 data
- [ ] 文案走 i18n key（如有）

## 决策（DECISIONS）

- [ ] 本次 Phase 沿用 X 而不用 Y，因为：<理由>
```

## Constraints

- **Must execute all 8 dimensions**; missing any one does not count as a qualified RECON
- **"Cannot tell" is not an acceptable answer**; if you cannot tell, grep the existing code of the same type and look again
- **No assumptions**: the project may use non-mainstream solutions (in-house ORM / in-house router); write whatever the recon finds
- **Be honest**: if you cannot find it, write "unidentified"; do not fabricate
- The output **must** be a markdown file; merely echoing in the terminal is not acceptable

## Completion marker

```
✅ recon complete
- worktree：<path>
- RECON.md：<path>/RECON.md
- Identified pitfalls: N items
```
