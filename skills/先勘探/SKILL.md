---
name: 先勘探
description: 在动键盘写代码前，先扫遍 worktree 找出项目的隐式约定（数据库方言、命名风格、ORM、权限模式、前端栈、API 封装、i18n），输出 RECON.md。专用于「全栈实现」agent 的 Step 0。当 Phase 进入实现阶段、agent 在陌生 repo 里第一次写代码时调用。
---

# 先勘探

> "动键盘前先看周围。"——之前那次实现 agent 用 MySQL 语法写 PostgreSQL 项目就是因为没勘探。

## 何时使用

- 全栈实现 agent 的 **Step 0 强制调用**
- 任何实现 agent 第一次进入一个 worktree 时
- 调试工程师定位"格式不对/方言错/路径错"类 bug 时

## 输入

- worktree 路径（前端 / 后端任一）
- 当前 Phase 描述（知道这次要写哪些模块）

## 7 大勘探维度（不可跳过）

### 1. 数据库与迁移

```bash
# 找方言
find . -path ./node_modules -prune -o -name "application*.yml" -print -o -name "application*.properties" -print 2>/dev/null
grep -rE "url:|jdbc:" --include="application*" . 2>/dev/null | head -5

# 找迁移路径与版本号
find . -type d -name "migration" -o -name "flyway" 2>/dev/null
find . -name "V*__*.sql" 2>/dev/null | sort -V | tail -5
```

输出到 RECON：
```
方言：postgresql / mysql / oracle / h2
迁移工具：Flyway / Liquibase / 手工
迁移路径：<相对路径>
版本号格式：V<x>.<y>.<z>__<desc>.sql
已有最大版本号：V<x>.<y>.<z>
命名风格：snake_case / camelCase
主键类型：bigint / int / uuid
时间字段命名：create_time / created_at / gmtCreate
```

### 2. 后端框架与 ORM

```bash
# pom.xml / build.gradle 看依赖
cat pom.xml 2>/dev/null | grep -E "spring-boot|mybatis|jpa|hibernate|lombok" | head -10
cat build.gradle 2>/dev/null | grep -E "spring-boot|mybatis|jpa|hibernate|lombok" | head -10

# 找 Controller 看注解风格
find . -name "*Controller.java" -path "*/src/main/*" 2>/dev/null | head -3 | xargs head -30 2>/dev/null
```

输出到 RECON：
```
Spring Boot 版本：<版本>
JDK：<版本>
ORM：MyBatis-Plus / JPA / MyBatis 原生
Lombok：是 / 否
Controller 注解：@RestController + @RequestMapping
统一响应：Result<T>（包路径：xxx）
Service 命名：xxxServiceImpl extends ServiceImpl
异常体系：xxx
```

### 3. 权限 / 鉴权模式

```bash
# 找权限相关
grep -rE "@PreAuthorize|@RequiresPermissions|RouterTransition|sys_permission" --include="*.java" --include="*.ts" --include="*.vue" -l . 2>/dev/null | head -5

# JeecgBoot 特殊：找路由模式
grep -rE "permissionMode|asyncRoutes|backendRoutes|staticRoutesList" --include="*.ts" --include="*.js" -l . 2>/dev/null | head -3

# 看现有菜单 SQL
find . -name "*.sql" -exec grep -l "sys_permission" {} \; 2>/dev/null | head -3 | xargs head -10 2>/dev/null
```

输出到 RECON：
```
权限模式：BACK（路由从 sys_permission 表加载）/ FRONT（前端静态）/ 混合
菜单 SQL component 字段格式：「不带 views/ 前缀」/ 「带 views/ 前缀」
权限注解：@RequiresPermissions / @PreAuthorize
前端权限指令：v-auth='xxx'

⚠️ 关键陷阱：
- BACK 模式下不要在 staticRoutesList 加路由（会重复注册）
- component 字段格式必须与现有数据保持一致
```

### 4. 前端栈

```bash
# package.json 看依赖
cat package.json 2>/dev/null | python3 -c "import json,sys; d=json.load(sys.stdin); print('deps:'); [print(' ', k, v) for k,v in {**d.get('dependencies',{}), **d.get('devDependencies',{})}.items() if any(x in k for x in ['vue','react','ant-design','element','naive','tailwind','vite','pinia','vuex','router'])]" 2>/dev/null

# 路由配置
find . -name "*.ts" -path "*router*" 2>/dev/null | head -3 | xargs head -30 2>/dev/null
```

输出到 RECON：
```
前端框架：Vue3 + Vite / React + Vite / Nuxt3 / Next.js
UI 库：Ant Design Vue 4 / Element Plus / Naive UI
状态库：Pinia / Vuex / Zustand / Redux
路由懒加载：() => import('/@/views/xxx.vue') / () => import('@/views/xxx.vue')
路径别名：/@/ → src/  或  @/ → src/
样式：less / scss / tailwind / unocss / css-in-js
```

### 5. API 客户端与拦截器

```bash
# 找 axios 实例
grep -rE "axios.create|defHttp|http\.create" --include="*.ts" -l . 2>/dev/null | head -5
# 看响应拦截器
find . -name "*.ts" -path "*api*" -exec grep -l "interceptor\|response\|success" {} \; 2>/dev/null | head -3
```

输出到 RECON：
```
axios 实例：defHttp（来自 /@/utils/http/axios）
统一响应字段：{ success: boolean, code: number, message: string, result: T }
（注意：result 不是 data！）
错误拦截：401 → 跳登录；403 → 提示无权限
请求函数命名：动词+对象，如 listPlans / createPlan / deletePlan
```

### 6. 国际化 (i18n)

```bash
# 找 i18n
find . -path ./node_modules -prune -o -name "*.ts" -path "*locale*" -print 2>/dev/null | head -5
grep -rE "useI18n|\$t\(|t\('" --include="*.vue" -l . 2>/dev/null | head -3
```

输出到 RECON：
```
i18n：是 / 否
如有：必须走 t('xxx.yyy') 不允许硬编码中文
locale 目录：src/locales/lang/zh-CN/<module>.ts
```

### 7. 测试栈

```bash
# 后端
grep -rE "junit|mockito|testcontainers" pom.xml build.gradle 2>/dev/null | head -3
find . -path "*/src/test/*" -name "*.java" 2>/dev/null | head -3

# 前端
cat package.json 2>/dev/null | grep -E "vitest|jest|playwright|@vue/test-utils" | head -5
```

输出到 RECON：
```
后端：JUnit 5 + Mockito（+ Testcontainers / + H2）
前端单测：Vitest / Jest（@vue/test-utils）
E2E：Playwright（已存在的 .auto-dev/e2e/playwright.config.ts）
```

## 输出文件

写入 `<worktree>/RECON.md`（每个 worktree 一个，前后端分开）：

```markdown
# 全栈实现-勘探结果（Phase <N>）

**勘探时间**：<ISO timestamp>
**worktree**：<path>
**当前任务**：<Phase 描述简版>

## 1. 数据库
[填上面 7 项]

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

## 约束

- **必须执行所有 7 个维度**，缺一个都不算合格的 RECON
- **不允许"看不出"作为答案**，看不出就 grep 现有相同类型代码再看
- **不假设**：项目可能用了非主流方案（自研 ORM / 自研路由），勘探到什么写什么
- **诚实**：找不到就写"未识别"，不要瞎填
- 输出**必须**是 markdown 文件，不能只在终端 echo

## 完成标志

```
✅ 先勘探完成
- worktree：<path>
- RECON.md：<path>/RECON.md
- 已识别陷阱：N 项
```
