# AgentScope EGM 分析手册（Pilot）

> 基于 **EGM（Elephant-Goldfish Model）** 工程方法分析 `agentscope` 仓库。
> 快照日期：2026-12-02。所有产物写在仓库外，**未改动 `agentscope/` 源码树**。

## 这套文档怎么用

这套文档分成三层，对应 EGM 的三种角色：

| 层 | 你什么时候看 | 入口 |
|---|---|---|
| **地图层（Peanuts / Hay）** | 想快速知道“这个模块负责什么、边界在哪、改它要守什么约束” | [00-repo-map.md](00-repo-map.md)、[contracts/](contracts/) |
| **手册层（Elephant）** | 想跑通、想理解一条完整调用链，或按场景做扩展 | [manual/00-quickstart.md](manual/00-quickstart.md)、[manual/](manual/) |
| **校验层（Goldfish）** | 想知道文档哪些地方被新鲜上下文评审挑出了问题 | [reviews/pilot-review.md](reviews/pilot-review.md) |

### 按目标选阅读路线

| 你的目标 | 建议顺序 |
|---|---|
| 第一次接触这个仓库 | [00-repo-map.md](00-repo-map.md) → [manual/00-quickstart.md](manual/00-quickstart.md) → [manual/01-agent-loop.md](manual/01-agent-loop.md) |
| 想改 Agent 的推理-行动循环 | [manual/01-agent-loop.md](manual/01-agent-loop.md) → [contracts/agent.md](contracts/agent.md) |
| 想加日志、预算、模型路由、记忆注入 | [manual/02-middleware.md](manual/02-middleware.md) → [contracts/middleware.md](contracts/middleware.md) |
| 想给 Agent 加领域技能 | [manual/03-skill.md](manual/03-skill.md) → [contracts/skill.md](contracts/skill.md) |
| 想接入 MCP Server | [manual/04-mcp.md](manual/04-mcp.md) → [contracts/mcp.md](contracts/mcp.md) |
| 想评估仓库短板 / 选型 | [00-repo-map.md](00-repo-map.md) §6–§7 |

## 术语表

| 术语 | 含义 |
|---|---|
| **Agent（智能体）** | 把模型、工具、中间件、状态、事件组合起来的运行时对象 |
| **ReAct** | Reasoning + Acting：模型先推理，框架执行工具，再基于结果继续推理 |
| **Tool（工具）** | 模型可调用的能力单元，暴露 `name` / `description` / `input_schema` / `call` |
| **Toolkit** | 工具、Skill、MCP 的注册与调用中心 |
| **Middleware（中间件）** | 在 Agent 生命周期 7 个点上的钩子，用来做日志、预算、路由、记忆等横切逻辑 |
| **Skill（技能）** | 一个 `SKILL.md` + 可选资源，按需展开的领域知识/流程 |
| **MCP** | Model Context Protocol，外部工具协议 |
| **SSE** | Server-Sent Events，服务器推送事件的长连接 HTTP 传输 |
| **Workspace（工作空间）** | 可执行/文件沙箱抽象，负责隔离工具与代码执行 |
| **HITL** | Human-in-the-Loop，人在回路确认/外部执行 |
| **Frontmatter** | 文件头部的 YAML 前置元数据，用 `---` 包围 |
| **Bypass** | 权限模式之一，跳过安全提示，仅保留用户 deny/ask 规则 |

## 当前覆盖范围（Pilot）

覆盖四个最能说明 AgentScope 2.0 工程思想的模块：

- `agent`：Agent / ReAct 循环 / 事件 / 状态 / HITL
- `middleware`：7 段钩子链与内置中间件
- `skill`：Skill 的发现、注入、按需展开与信任边界
- `mcp`：MCP 的连接、发现、工具包装、权限模式与信任边界

`tool` 没有单列章节，但 [00-quickstart.md](manual/00-quickstart.md) §6 和 [01-agent-loop.md](manual/01-agent-loop.md) §6.7 提供了 `ToolBase` / `FunctionTool` 的最小知识，足以支撑上述四章。

其余模块（`workspace`/沙箱、`rag`/长期记忆、`permission` 全量、`pipeline`、`app` 服务层）留到 Phase 1 / Phase 2。

## 文档约定

- **源码链接**：引用具体符号/行为时，链接文字写成 `文件名.py:行号`，例如
  [`_agent.py:1060`](../agentscope/src/agentscope/agent/_agent.py#L1060)。
- **文件级链接**：引用整个模块/示例时，可以省略行号，例如 [examples/console](../agentscope/examples/console/README.md)。
- 链接路径**相对于当前 Markdown 文件**；`manual/` 与 `contracts/` 下的文件到源码是 `../../agentscope/...`。
- 结论只写源码能直接支撑的内容；推断会标“推断”，尚未复核的选型判断会标“初步”。
- 行号以当前工作区快照为准，上游更新后可能漂移；可用 `egm-drift-report` 复查。
- 测试命令默认在仓库的 `agentscope/` 目录下执行（例如 `cd agentscope && pytest tests/...`）。

## EGM 方法映射

| EGM 概念 | 在本项目中的落地 |
|---|---|
| **DNC（Design is the New Code）** | 每个模块先写 `Interface / Invariants / Side Effects / Verification` 契约，再写叙述 |
| **Peanuts** | [contracts/agent.md](contracts/agent.md) 等叶子契约 |
| **Hay** | [00-repo-map.md](00-repo-map.md) 与各手册的编号标题 |
| **Elephant** | 带仓库上下文写手册，串联真实调用链 |
| **Goldfish** | 用新鲜上下文评审文档，避免“自己写、自己信” |
| **Drift Report** | 后续对契约与源码做一致性检查 |

## 目录结构

```text
_egm_docs/
├── README.md                  # 本文件：总索引与术语表
├── 00-repo-map.md             # 仓库全景：核心/文档/demo、场景、短板、范式、运行时约束
├── contracts/                 # EGM Peanuts：模块级 Interface / Invariants / Side Effects / Verification
│   ├── agent.md
│   ├── middleware.md
│   ├── skill.md
│   └── mcp.md
├── manual/                    # EGM Elephant：机制 + 开发配方
│   ├── 00-quickstart.md       # 最小可运行骨架
│   ├── 01-agent-loop.md
│   ├── 02-middleware.md
│   ├── 03-skill.md
│   └── 04-mcp.md
└── reviews/
    └── pilot-review.md        # EGM Goldfish：评审结论与修正记录
```

## 下一步（Phase 1 / Phase 2）

- **Phase 1：核心 SDK 补齐** —— `tool`（内置工具与 Tool 中间件）、`workspace` / 沙箱、`permission` / HITL 全量、`rag` / 长期记忆、`pipeline`。按同样的“机制 + 配方”模板写。
- **Phase 2：服务层与示例** —— `app` 单独处理（约 6.5 万行 / 226 文件），拆成 `router` / `service` / `channel` / `storage` / `message_bus` 五篇；补 `examples/` 场景映射，回答“每个 demo 对应哪条内核路径”。
- **Phase 3：一致性校验** —— 对全部契约跑 `egm-drift-report`，把“文档说的”和“代码做的”逐条对齐；再跑一轮 Goldfish 复审。
