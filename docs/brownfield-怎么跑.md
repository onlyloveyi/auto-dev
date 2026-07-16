# 已有项目怎么跑（brownfield 实战一页）

> 给**已上线/已建好**的项目加功能、补完、优化时，怎么用 auto-dev。
> 配套：流程总览见 [CLAUDE.md](../CLAUDE.md) 「任务类型：greenfield vs brownfield」+「Phase 2: RUN」。

## TL;DR 一条命令

```bash
/auto-dev:auto-dev "@~/Downloads/需求.docx 重点关注A模块的X；B先别动；C只优化性能不改UI" --task-type brownfield
```

- 路径 + 你的关注点**写在一起**（自由文本，规划 agent 都会读）。
- ⚠️ **第一次在某个老项目上跑，显式带 `--task-type brownfield`**：自动探测只有当项目里已有 `docs/01-设计/API契约.yaml`（往轮 Brief 留下的）时才会判 brownfield；纯净老项目会被判成 greenfield。

## 你只在两头出现

```
你给输入 → ⛳【confirm 需求理解】→ ……architect 切片 auto-proceed + 无人值守并行实现+测试+验收…… → ⛳【你只验收效果】
```

（v0.10.1 起）confirm 只有一次、且在**需求层**：你拍的是需求理解对不对、不确定项怎么答（含"照抄产物 vs 实现其逻辑"这类意图题）、验收环境三要素（账号/可写DB/外部key）齐不齐——这些你判得动。切片/依赖矩阵/波次由 architect 自检 + 在**摘要通报**里展示（可随时打断，但不再等你确认）；architect 遇三类例外（交互形态 UX / 推翻需求假设 / 高风险面）会**定向**问你那一两道题，而不是让你扫一整案。

## 完整流程

```mermaid
flowchart TD
    In([你: auto-dev '@需求.docx 关注点' --task-type brownfield]) --> Brief

    subgraph Brief["BRIEF · 对齐（串行 · 唯一 confirm 在需求层 v0.10.1）"]
        B1[topology-probe<br/>复用既有拓扑] --> B2[requirements-analyst<br/>多模态读 Word 截图+文字<br/>→ 增量需求规格 + 不确定项]
        B2 --> Cf{⛳ 你 confirm 需求理解?<br/>不确定项 + 验收环境三要素}
        Cf -->|改: xx / 答: xx| B2
        Cf -->|继续 或 '直接开干我只验收'| B3[architect<br/>锁存量·只加新<br/>切模块+依赖矩阵+waves<br/>默认 auto-proceed]
        B3 --> AE{"[ARCH] 例外?<br/>交互形态UX/推翻需求假设/高风险面"}
        AE -->|有 → 定向问你 1-2 题| B3
    end
    AE -->|无 · 摘要通报不等待| Run

    subgraph Run["RUN · 波次并行（无打扰）"]
        W0[worktree-manager wave-setup<br/>每 模块×仓 一棵独立 worktree] --> W1
        subgraph W1["Wave 1（互不重叠 → 并发）"]
            FA[fullstack ▸ 模块A]
            FB[fullstack ▸ 模块B]
            FC[fullstack ▸ 模块C]
        end
        W1 --> DC{done-check<br/>每模块客观闸}
        DC -->|FAIL| DBG[debugger ≤3轮 → L1]
        DBG --> DC
        DC -->|PASS| MG[按依赖序合并 → 集成分支]
        MG --> W2[Wave 2 ▸ 模块D 依赖A/C]
        W2 --> E2[e2e-engineer<br/>5类集成回归] --> SEC[security-auditor] --> VF[verifier<br/>产品经理视角黑盒验收]
        VF --> J{🧠 主agent 判<br/>e2e≥95% · 0 Critical · 0 未达标?}
        J -->|未达标| DBG2[debugger/全栈修] --> VF
        J -->|卡满3轮 / 存在疑问| Ask([⛳ 升级问你 · 不静默交付])
        J -->|全过| DM[delivery-manager<br/>合并+commit+报告]
    end
    DM --> End([⛳ 你只验收效果])
```

## 每个 agent 干什么

| 阶段 | Agent | 干什么 |
|---|---|---|
| **Brief 对齐** | topology-probe | 复用既有 `仓库拓扑.yaml` + 真值勘验（只在需要时探被动的那块） |
| | requirements-analyst | **多模态读 Word**（按顺序逐张抽截图 + 读旁边文字标注）→ `增量需求规格.md` + `[必答]不确定项`（含"照抄vs实现逻辑"意图题） |
| | ⛳ **你** | **唯一常态 confirm（需求层，v0.10.1）**：看需求理解/不确定项/验收环境三要素（可改 / 可答 / 可跳过） |
| | architect | **锁存量契约/表、只追加新的**；切模块(Phase) + 依赖矩阵 + 机器可读 `waves:` + 每模块 prompt。**默认 auto-proceed**——切片/矩阵在摘要通报里展示；仅三类例外（交互形态 UX/推翻需求假设/高风险面）定向问你 |
| **Run 实现** | worktree-manager | `wave-setup`：每"模块×仓"建独立 worktree（让同波模块互不踩） |
| | fullstack-implementer ×N | 一个模块端到端：recon → 后端+**单测** → 前端 → 视觉对比 → 自测（**同波并行**） |
| | debugger | 构建/测试/视觉失败时回流修（≤3 轮 → L1 不停） |
| | done-check | 每模块客观闸（跑 `done_criteria`），PASS 才允许合并 |
| **Run 收尾** | e2e-engineer | 5 类集成回归（全链路 + 跨模块契约 + 既有回归） |
| | security-auditor | OWASP 全代码扫 |
| | verifier | **产品经理/终端用户视角**黑盒需求验收（对着需求真跑产品） |
| | 🧠 **主agent** | 闭环判三镜：没问题才交付；不行**自主循环修**；卡满 3 轮/有疑问才**升级问你** |
| **交付** | delivery-manager | 合并集成分支 + commit +(可选)PR + 交付报告 |
| | ⛳ **你** | 只验收效果 |

## 常见疑问（先看清，别开盲盒）

- **给 Word（描述+截图）就够吗？** 够。命令不预转换 Word，requirements-analyst 多模态读它，图文对应保留。你的截图被当"要达到的目标/缺陷"。
- **能写我的关注点吗？** 能，和路径写一起即可（见 TL;DR），影响切片与取舍。
- **会先跟我确认吗？** 会，但只在**需求层一次**（v0.10.1）：requirements-analyst 产出需求理解后停在 ⛳ confirm（不确定项 + 验收环境三要素）；architect 切片之后**不再等你确认**，方案以摘要通报展示（可打断），只有三类例外会定向问你。也可以主动说"直接开干、我只验收"跳过。
- **会拆模块吗？** 会，architect 按"功能边界 + 同一文件不跨模块"切，并标依赖/共享文件矩阵。
- **不同模块不同全栈 agent 并行吗？** 是（v0.9）。互不重叠的模块编进同一波并发；有依赖的排下一波。
- **有独立测试工程师 agent 吗？** 没有 per-模块的。**单测由全栈 agent 自己边实现边写**（0.5 起刻意合并，避免测试与实现对不上）；测试/验收集中在收尾：done-check（每模块客观）→ e2e-engineer（集成）→ verifier（黑盒需求）。

## brownfield 三个要点（真值与边界）

1. **真值序：新需求 / 验收标准 > 当前 app 现状 > 老原型**。项目跑久了老原型未必还对；实现前会把要动的页面截"现状基线"做回归参照（别改坏没要求改的地方）。
2. **冲突不猜**：老原型 vs 现状冲突、且新需求没要求改这块 → 写 `[必答]不确定项` 交你拍板。
3. **过程不打扰、收尾不放水**：跑中 L1 记录后继续、只有 L0 才停；但**收尾验收是硬门** —— 没达到「e2e≥95% · 0 Critical · 0 未达标」就不收尾（自主循环修，真卡住才升级），绝不把未达标当"完成"交付。

## 想要更轻 / 更重

- 真·一个小改动（一句话级）：加 `--size medium`（塌缩重量级 Brief，但**仍保留 e2e + 验收**）。
- 大项目加功能：默认 `--size large` 即可（多模块 + 5 类集成 + 全量安全 + 需求验收）。
- 三轴可组合：`--task-type brownfield --size large --mode balanced`。
