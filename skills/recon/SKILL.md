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
- `TASK_DIR`（任务档案夹，由 fullstack-implementer 的 dispatch prompt 提供，任务级文档如 原型功能清单.yaml 从它下面读）

## 11 recon dimensions (cannot be skipped)

> Items 1-7 are the baseline project-convention scan; item 8 is the static analysis of implicit interactions in the prototype HTML involved in this Phase (mandatory since 0.5.8); item 9 is the brownfield target-table schema-divergence probe against the **real** datasource (mandatory in brownfield since v0.9.3 — it's what catches "new entity vs pre-existing divergent table" before the write silently fails); item 10 is the dict/dropdown component datasource-ownership probe (mandatory on multi-datasource projects since v0.9.4); item 11 is the cross-end write-validation consistency probe (mandatory whenever this Phase writes to pre-existing endpoints/entities, since v0.10.1 — it is also the adjudicator for the architect's `[RECON-VERIFY]` assumptions).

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

**⭐ 设计系统捕获（brownfield 改进/新增 UI 必须与既有系统一致的来源；greenfield 无既有系统则跳过）**:

```bash
# 主题色 / CSS 变量 / design token
grep -rhoE "\-\-[a-z-]*(primary|color|bg|text|border|radius|space|gap)[a-z-]*:[^;]+" --include="*.css" --include="*.scss" --include="*.less" --include="*.vue" . 2>/dev/null | sort -u | head -20
grep -rhoE "(primaryColor|colorPrimary|themeColor)[^,}]{0,40}" --include="*.ts" --include="*.js" --include="*.vue" . 2>/dev/null | head -10
# 字体 / 圆角
grep -rhoE "font-family:[^;]+|border-radius:[^;]+" --include="*.css" --include="*.scss" --include="*.less" . 2>/dev/null | sort -u | head -10
# 既有组件包裹/类名约定（如裸 a-modal 挂 wrapClassName、统一卡片/页面容器类）
grep -rhoE "wrapClassName=\"[^\"]+\"|class=\"[^\"]*(card|panel|page-|app-|container)[^\"]*\"" --include="*.vue" . 2>/dev/null | sort -u | head -15
```

Output to RECON:
```
设计系统（brownfield 必须沿用，别另起一套）：
- 主色 / 关键 token：如 var(--pda-primary) #4080FF
- 字体 / 圆角 / 间距标尺：<font-family> / <radius> / <spacing>
- 组件库主题定制：AntD/Element 改了哪些变量
- 包裹/类名约定：如 裸 a-modal 挂 wrapClassName="pda-modal"；卡片统一 .xxx-card
- 样板页（抄风格的现有同类页面）：<路径>
⚠️ brownfield 新增/改进 UI：色/字/间距/圆角/组件用法一律对齐上面 + 现状基线同类页；**不要引入新风格或新组件库**。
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

Read `${TASK_DIR}/需求/原型功能清单.yaml` (produced by the requirements-analyst), find the prototype HTML corresponding to the page involved in this Phase, then grep again to verify with evidence:

```bash
# Prefer yq; fall back to python if unavailable
if command -v yq >/dev/null 2>&1; then
  PHASE_PROTOTYPES=$(yq '.prototypes[] | select(.page_id == "<page_id>") | .file' "${TASK_DIR}/需求/原型功能清单.yaml")
else
  PHASE_PROTOTYPES=$(python3 -c "
import yaml,sys
d = yaml.safe_load(open('${TASK_DIR}/需求/原型功能清单.yaml'))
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

### 9. ⭐ Brownfield target-table schema divergence (mandatory in brownfield; skip in greenfield)

⚠️ **Historical lesson (v0.9.2 real-project retro, KB-05)**: a new entity persisted messages into an **existing** table `bid_kb_chat_message`, but the live table's `role varchar(8)` could not hold `"assistant"` (9 chars) and `bid_kb_chat_session.user_id NOT NULL` was never written by the new code → every `INSERT` failed, the exception was swallowed, and only `msg_count=0` betrayed it. The migration used `CREATE TABLE IF NOT EXISTS`, which **silently skips the pre-existing old table** and so masked the divergence. **A greenfield/empty-DB assumption is the enemy in brownfield: the old table's real column definitions ≠ your new entity's needs.**

For every table this Phase's new/changed entities will **write to** that may already exist, probe the **real, currently-running datasource** (from `docs/02-计划/仓库拓扑.yaml` `datasource:` — the active profile's host/port/db/schema/driver) and compare the live column definitions against what the new entity requires. Do **not** trust the migration file — `CREATE TABLE IF NOT EXISTS` / `ADD COLUMN IF NOT EXISTS` are no-ops against an existing divergent table.

```bash
# Read datasource from 仓库拓扑.yaml (active profile). Pick the client by datasource.type.
# postgres example (mysql: information_schema.columns via `mysql -h.. -e`; adjust to the real dialect):
PGPASSWORD=<pw> psql -h <host> -p <port> -U <user> -d <db> -Atc "
  SELECT table_name, column_name, data_type, character_maximum_length, is_nullable, column_default
  FROM information_schema.columns
  WHERE table_schema='<schema>' AND table_name IN ('<touched_table_1>','<touched_table_2>')
  ORDER BY table_name, ordinal_position;"
```

For each touched table found to **already exist**, check the divergence classes that silently break `INSERT`/`UPDATE`:

| Divergence | Example (KB-05) | Symptom |
|---|---|---|
| **varchar too narrow** for a value the new code writes | `role varchar(8)` vs writes `"assistant"` (9) | INSERT truncation/error |
| **NOT NULL column** the new entity never populates (no default) | `user_id NOT NULL` on a session the new flow creates | INSERT fails |
| **type mismatch** vs the entity field | `int` col vs entity `bigint`/enum | write/read error |
| **table absent here but referenced** (may exist only in another env) | table only in prod, empty in dev/uat | works locally, breaks in target |

**Output to RECON as pitfalls** (each becomes a mandatory fix for this Phase's migration):

```markdown
## 9. Brownfield target-table schema divergence (must reconcile before writing)

Probed datasource: postgresql @ <host>:<port>/<db> schema=<schema> (active profile: <profile>)

- ❌ `bid_kb_chat_message.role varchar(8)` — new code writes "assistant" (9 chars) → **add migration to widen (e.g. varchar(16))**, do NOT rely on `IF NOT EXISTS`
- ❌ `bid_kb_chat_session.user_id NOT NULL` — new session flow doesn't set it → **either make nullable or populate it**; a bare INSERT will fail
- ⚠️ `bid_kb_*` tables do NOT exist in the probed (dev) DB but the requirement targets prod → flag: **run Flyway round-trip against a clone of the real target DB** (see e2e-engineer Type 3), the empty dev DB won't expose this

⚠️ If the configured datasource is empty / behind the real target (cross-env migration-watermark gap, see topology-probe) → write a `[必答]`-worthy note: "本环境无法验证目标表真实结构，需对真库克隆核验" and hand it up rather than assuming the table is clean.
```

**Never allowed in brownfield**:
- Assuming the migration created the table cleanly because `CREATE TABLE IF NOT EXISTS` "ran fine" — against an existing table it did nothing.
- Skipping this because "the dev DB looks right" — the dev DB may be empty or several migrations behind the real target (see topology-probe cross-env watermark).

### 10. ⭐ 字典/下拉组件的数据源归属（v0.9.4；多数据源项目必查，单库项目写 N/A）

⚠️ **历史教训（v0.9.4 复盘 #3）**：子库（`@DS`）业务表单里，"风险指标"下拉用了 JeecgBoot 的 `JDictSelectTag`（表字典，**恒查主库**）→ 子库表在主库不存在 → 下拉永远为空，必填字段变死胡同；且与同表单相邻的 `a-select` 交互风格不一致。presence 级检查（"元素在"）完全抓不到。

项目为多数据源（拓扑 `datasource:` 多于一个 / 有 `@DS` 注解）时，勘探**封装型数据组件的隐式数据源假设**：

```bash
# 框架封装的字典/下拉组件（JeecgBoot 系为例；其他框架找等价物）
grep -rn "JDictSelectTag\|j-dict-select\|dictCode=" front/src --include=*.vue -l | head
# 后端多数据源注解分布（哪些模块在子库语境）
grep -rn "@DS(" backend --include=*.java | sed 's/:.*@DS(/ → @DS(/' | sort -u | head
```

**判据**：组件文档/实现里写死"查 sys_dict / 主库连接"的封装组件（表字典 select、字典标签、通用 code 翻译），**在子库业务模块中禁用**——子库表用「专用 API + 普通 select/options」替代。产出写进 RECON 陷阱清单：`❌ <组件> 恒查主库，本模块在 @DS 子库语境 → 用专用接口 + a-select`。**同理检查一切"链式查询/通用工具"是否跨数据源穿透**（同根问题：@AutoLog 字典噪音、lambdaQuery 穿透落主库——见 v0.9.4 复盘 #8"同根 L2"）。

### 11. ⭐ 跨端写入校验一致性（v0.10.1；本 Phase 写既有端点/实体时必查，**或** Phase-N-context 存在 `[RECON-VERIFY]` 条目时必查——两者都没有才写 N/A）

⚠️ **历史教训（v0.10.1 复盘 PG-10）**：architect 必答把"采购方式字段"定为"后端只存字符串、不校验"，实际后端 DTO 有 `@Pattern` 白名单 → 真登录建方案直接 400。这是**用户在 Brief confirm 里判不对的深层技术假设**——必须在写代码前用代码证据裁决，不猜、不问用户、也不信任何人拍的板。

```bash
# ① 本 Phase 要写入的既有 DTO/Entity 字段——枚举后端校验注解
grep -rn "@Pattern\|@NotNull\|@NotBlank\|@Size\|@Min\|@Max\|@Valid" \
  backend/**/<touched-dto-or-entity>*.java | head -20
# ② Controller/Service 入口的手写白名单/枚举校验
grep -rn "IllegalArgument\|白名单\|ALLOWED_\|VALID_\|Enum.valueOf" \
  backend/**/<touched-controller-or-service>*.java | head
# ③ 数据库层约束（CHECK/枚举列）——维度 9 探真库时顺带取
```

**判据与产出**：
- 前端本次将提交的**每个值**（枚举值/格式/长度）必须 ⊆ 后端校验白名单 ∩ DB 约束。发现"计划写入的值 ∉ 白名单" → 陷阱清单记 `❌ <字段>：前端将提交 <值>，后端 @Pattern 只允许 <集合> → 改前端取值 or 扩白名单（按需求判，扩白名单属契约变更要记实施决策）`。
- **`[RECON-VERIFY]` 裁决义务**：Phase-N-context.md「Key decision points」里 architect 标了 `[RECON-VERIFY]` 的假设，逐条给出代码/真库证据裁决（成立/推翻+证据行号）；被推翻的假设按 blocker-triage 记 L1/实施决策，**绝不带着错误假设写代码**。
- 把"新建一条真实数据走完整后端校验链"列入本 Phase Step 3 联调必测项（verifier 末尾还会真建数据兜底，但别把 400 留到那时才发现）。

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

## 4. 前端（含设计系统）
[...]

## 5. API 客户端
[...]

## 6. i18n
[...]

## 7. 测试
[...]

## 8. 原型隐式交互（本 Phase 涉及原型 HTML 时必填；无原型写 N/A）
[grep 出的拖拽/删除/新增/搜索/行内动作等隐式交互清单——逐条对应到本 Phase 实现项]

## 9. Brownfield 目标表 schema 分叉（brownfield 必填；greenfield 写 N/A）
[已存在的目标表 vs 新实体的列定义分叉：过窄 varchar / NOT NULL 无默认 / 类型不符 / 本环境缺表——每条给出必须补的迁移动作]

## 10. 字典/下拉组件数据源归属（多数据源项目必填；单库写 N/A）
[恒查主库的封装组件清单 + 本 Phase 所在数据源语境 → 禁用/替代方案；跨数据源穿透的链式查询/通用工具]

## 11. 跨端写入校验一致性（写既有端点/实体时必填；纯新增面写 N/A）
[本 Phase 写入的既有字段的后端校验注解/白名单清单 + 前端将提交值域比对结论；[RECON-VERIFY] 假设逐条裁决（成立/推翻+证据行号）]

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

- **Must execute all applicable dimensions**: 1-8 always; 9 in brownfield; 10 on multi-datasource projects; 11 whenever this Phase writes to pre-existing endpoints/entities (write N/A where not applicable) — missing any applicable one does not count as a qualified RECON
- **brownfield 必须捕获设计系统**（主色/字体/圆角/间距/组件用法/样板页，在维度 4 内）——它是"新增/改进 UI 与既有系统风格保持一致"的基准；greenfield 无既有系统则留待实现时定一套连贯的（见 `fullstack-implementer` Step 2）
- **brownfield 必须跑维度 9**（对真实 datasource 探已存在目标表的列定义分叉）——写代码/迁移前就要发现"旧表列装不下新值 / NOT NULL 没人填"，别等 INSERT 被 catch 吞掉才在交付后暴露；`CREATE TABLE IF NOT EXISTS` 对存量表是 no-op，**不能当作建对了表的证据**
- **写既有端点/实体、或 Phase-N-context 有 `[RECON-VERIFY]` 条目，必须跑维度 11**（v0.10.1）——前端将提交的值域 ⊆ 后端校验白名单要用 grep 证据核实；architect 标 `[RECON-VERIFY]` 的技术假设**无论本 Phase 是否写既有面都要逐条裁决**（不许因"纯新增面"写 N/A 跳过裁决），被推翻的假设绝不带进代码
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
