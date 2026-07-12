# Mock 契约（auto-dev 0.5.8+）

> 本文档由architect / fullstack-implementer共同维护，作为 mock 体系的**第一公民契约**。
> E2E 工程师在集成回归（类型 4 Mock 状态机完整性测试）会读本文档实测每条转移。
>
> 文件位置：`<frontend>/mock/MOCK_CONTRACT.md`

## 1. Mock Schema（数据结构）

列出 mock 文件里所有 fake 数据的形态：

```typescript
// FAKE_PLANS: PlanDTO[]
interface PlanDTO {
  id: string;
  name: string;
  status: 'draft' | 'generating' | 'editing' | 'pending_review' | 'archived';
  createBy: string;
  createTime: string; // ISO
  // ...
}
```

## 2. State Model（状态依赖）

哪些 endpoint 改 state、改什么、之间如何依赖：

| Endpoint | 影响的 state | 行为 |
|---|---|---|
| `POST /plan/create` | `FAKE_PLANS` | **必须 push 进数组**（不只是返回 newId！）|
| `GET /plan/{id}` | 只读 | 从 FAKE_PLANS 找；找不到 → 404 |
| `PUT /plan/{id}/section/{key}/content` | `FAKE_PLANS[id].sections[key].content` + status='editing' | 同步更新章节内容 + 整体状态 |
| `POST /plan/{id}/submit` | `FAKE_PLANS[id].status` | draft/editing → pending_review |
| `POST /plan/{id}/archive` | `FAKE_PLANS[id].status` | pending_review → archived |
| `DELETE /plan/{id}` | `FAKE_PLANS` | 从数组移除；archived 状态拒绝（403） |

## 3. Lifecycle（生命周期）

| 时机 | 行为 |
|---|---|
| vite 启动 | mock 数据从 `FAKE_PLANS_INITIAL` 初始化 |
| 热更新 | 状态保留（不重置）|
| 测试隔离 | 每个 spec 跑前 reset：`POST /__mock__/reset` 或 e2e 用 `beforeEach` |

## 4. 状态机合法 / 非法转移

```
draft → generating → editing → pending_review → archived
            ↓                       ↓
            └─ failed（生成失败）   └─ rejected（复核拒绝）回到 editing
```

| 转移 | 触发 | 期望响应 |
|---|---|---|
| draft → generating | POST /plan/{id}/generate | 200，状态变更 |
| generating → editing | 异步完成（mock 用 setTimeout 模拟）| 200 |
| editing → pending_review | POST /plan/{id}/submit | 200 |
| pending_review → archived | POST /plan/{id}/archive | 200 |
| **archived → 任何** | POST /plan/{id}/anything | **403**（已归档拒绝写）|
| **DELETE archived** | DELETE /plan/{id} | **403** |
| 删除不存在 | DELETE /plan/non-existent-id | 404 |

## 5. Mock 完整性自测（每次改 mock 都要跑）

```bash
# E2E 工程师集成回归会跑这段：
cd .auto-dev/e2e
export AUTODEV_TASK_DIR=docs/tasks/<YYYYMMDD-中文短名>   # playwright.config.ts 由此定位任务夹的 测试/E2E用例/
npx playwright test mock-state-machine.spec.ts
```

期望：所有合法转移成功 + 所有非法转移被正确拦截。

## 6. 历史教训（不要再犯）

- ❌ `createPlan` 返回 newId 但**不 push 进 FAKE_PLANS** → "创建后查不到"
- ❌ `updateContent` 修改了内容但**没改 status** → visual-verify看不出
- ❌ `submit` 把 archived 也接受 → 数据污染
- ❌ 用 `axios-mock-adapter` 但忘了在 dev 启用 → 前端永远命中真后端 → mock 形同虚设
