---
name: 多仓协同
description: 多个独立 git repo（前后端 AI 等）协同开发的工程实践。当 docs/02-计划/仓库拓扑.yaml 声明 >1 个 repo 或拓扑探测发现多 repo 时使用。
---

# 多仓协同

让"前端 + 后端 + AI 服务"在各自独立 git 仓库的情况下能并行开发并保持接口对齐。

## 核心思想

```
单一真相源：docs/01-设计/API契约.yaml
       ↓
   各 repo 都从契约 codegen
       ↓
   并行实现（各自 worktree）
       ↓
   E2E 拉起所有服务串测
       ↓
   各 repo 独立 commit / push / PR，但 PR 互相 cross-link
```

## docs/02-计划/仓库拓扑.yaml 是什么

放在项目根目录，声明所有相关 repo：

```yaml
project: <项目名>
repos:
  - name: backend
    path: ./backend
    type: spring-boot
    git: independent       # 独立 git 仓库
    build: mvn clean compile
    test: mvn test
    run: mvn spring-boot:run
    health: http://localhost:8080/actuator/health
  - name: frontend
    path: ./front
    type: vue3
    git: independent
    build: npm run build
    test: npm run test:unit
    run: npm run dev
    health: http://localhost:5173
  - name: ai-service
    path: ./ai-service
    type: python
    git: independent
    build: pip install -r requirements.txt
    test: pytest
    run: python main.py
    health: http://localhost:9000/health

contracts:
  openapi: ./docs/01-设计/API契约.yaml

workflow:
  parallel: true
  worktree:
    enabled: true
    location: .worktrees/
```

## 跨 repo 协议

### 1. API 契约同步

- 架构师产出 `docs/01-设计/API契约.yaml` 后，**所有 repo 都从它 codegen**
- 后端：用 `openapi-generator-cli` 生成 server stub（或手写按契约）
- 前端：用 `openapi-typescript-codegen` 生成客户端
- AI 服务：同前端

如果实现中发现契约缺信息：
- **不擅自改 docs/01-设计/API契约.yaml**
- 写 BLOCKERS L1
- 用 mock + TODO 注释继续

### 2. Worktree 隔离

每个 repo 在 `.worktrees/<task>/` 建独立工作区，分支 `feat/<task>`。
- 同一 repo 不同任务并行：自动多 worktree
- 跨 repo 同一任务并行：每个 repo 有自己的 worktree

### 3. Commit message 规范（带 ticket ID 串联）

```
feat(api): add login endpoint [TICKET-001]
feat(ui): add login page [TICKET-001]
feat(ai): add captcha verification [TICKET-001]
```

→ 各 repo 通过 `[TICKET-XXX]` 在 git history 里能搜到关联 commit。

### 4. PR cross-link

各 repo 独立 PR，body 互相引用：

```markdown
## 关联 PR
- backend: https://github.com/org/backend/pull/123
- frontend: https://github.com/org/frontend/pull/456
- ai-service: https://github.com/org/ai-service/pull/789
```

### 5. E2E 跨 repo 启动

`scripts/up-all.sh`（auto-dev 提供）按依赖顺序启动：
```
1. 起数据库 (docker-compose)
2. 起 ai-service
3. 起 backend (依赖 db, ai)
4. 起 frontend (依赖 backend)
5. 等所有 health 端点 OK
```

E2E 工程师跑 Playwright，结束时调 `scripts/down-all.sh` 清理。

## 并行 dispatch 模式（关键）

主代理在 `/auto-dev:run` 执行 Phase 时：

⭐ **必须在同一个 message 里同时发出**：
- `Agent(后端实现, worktree=backend/.worktrees/<task>)`
- `Agent(前端实现, worktree=frontend/.worktrees/<task>)`
- `Agent(单测工程师, worktree=对应)`

→ 这才是真并行（耗时 = max 而非 sum）。

错误示例：
- ❌ 串行发 3 个 message（变成串行 sum）

## 失败隔离

某个 repo 的 agent 失败（如前端构建挂了）：
- **不影响**其他 repo 继续
- 主代理收齐所有 repo 结果后统一处理失败
- 失败的 repo 触发调试工程师（独立 worktree 内修）

## 约束

- 任何 agent **不允许跨 worktree 修代码**（隔离铁律）
- 契约改动**只能架构师做**（其他 agent 写 BLOCKERS L1）
- monorepo 项目（顶层 `.git`）不需要 worktree（按目录划分即可）
