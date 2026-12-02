# AgentScope EGM 开发手册（Pilot 合集）

> 生成日期：2026-12-02。
> 本文由 `_egm_docs/` 下的 12 个分册合并而成；分册版本保留用于按模块维护。
> 源码链接相对于本文件（`AgentScope/` 根目录）；行号基于当前工作区快照，可能随上游更新漂移。

## 目录

- [Part 0 · 使用说明与术语](#part-intro)
- [Part 1 · 仓库全景](#part-repo-map)
- [Part 2 · 最小可运行骨架](#part-quickstart)
- [Part 3 · Agent 与 ReAct 循环](#part-agent)
- [Part 4 · 中间件](#part-middleware)
- [Part 5 · Skill](#part-skill)
- [Part 6 · MCP](#part-mcp)
- [Part 7 · 契约：agent](#part-contract-agent)
- [Part 8 · 契约：middleware](#part-contract-middleware)
- [Part 9 · 契约：skill](#part-contract-skill)
- [Part 10 · 契约：mcp](#part-contract-mcp)
- [Part 11 · Goldfish 评审报告](#part-review)

<a id="part-intro"></a>

## Part 0 · 使用说明与术语


> 基于 **EGM（Elephant-Goldfish Model）** 工程方法分析 `agentscope` 仓库。
> 快照日期：2026-12-02。所有产物写在仓库外，**未改动 `agentscope/` 源码树**。

### 这套文档怎么用

这套文档分成三层，对应 EGM 的三种角色：

| 层 | 你什么时候看 | 入口 |
|---|---|---|
| **地图层（Peanuts / Hay）** | 想快速知道“这个模块负责什么、边界在哪、改它要守什么约束” | [00-repo-map.md](#part-repo-map)、[contracts/](#part-contract-agent) |
| **手册层（Elephant）** | 想跑通、想理解一条完整调用链，或按场景做扩展 | [manual/00-quickstart.md](#part-quickstart)、[manual/](#part-quickstart) |
| **校验层（Goldfish）** | 想知道文档哪些地方被新鲜上下文评审挑出了问题 | [reviews/pilot-review.md](#part-review) |

#### 按目标选阅读路线

| 你的目标 | 建议顺序 |
|---|---|
| 第一次接触这个仓库 | [00-repo-map.md](#part-repo-map) → [manual/00-quickstart.md](#part-quickstart) → [manual/01-agent-loop.md](#part-agent) |
| 想改 Agent 的推理-行动循环 | [manual/01-agent-loop.md](#part-agent) → [contracts/agent.md](#part-contract-agent) |
| 想加日志、预算、模型路由、记忆注入 | [manual/02-middleware.md](#part-middleware) → [contracts/middleware.md](#part-contract-middleware) |
| 想给 Agent 加领域技能 | [manual/03-skill.md](#part-skill) → [contracts/skill.md](#part-contract-skill) |
| 想接入 MCP Server | [manual/04-mcp.md](#part-mcp) → [contracts/mcp.md](#part-contract-mcp) |
| 想评估仓库短板 / 选型 | [00-repo-map.md](#part-repo-map) §6–§7 |

### 术语表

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

### 当前覆盖范围（Pilot）

覆盖四个最能说明 AgentScope 2.0 工程思想的模块：

- `agent`：Agent / ReAct 循环 / 事件 / 状态 / HITL
- `middleware`：7 段钩子链与内置中间件
- `skill`：Skill 的发现、注入、按需展开与信任边界
- `mcp`：MCP 的连接、发现、工具包装、权限模式与信任边界

`tool` 没有单列章节，但 [00-quickstart.md](#part-quickstart) §6 和 [01-agent-loop.md](#part-agent) §6.7 提供了 `ToolBase` / `FunctionTool` 的最小知识，足以支撑上述四章。

其余模块（`workspace`/沙箱、`rag`/长期记忆、`permission` 全量、`pipeline`、`app` 服务层）留到 Phase 1 / Phase 2。

### 文档约定

- **源码链接**：引用具体符号/行为时，链接文字写成 `文件名.py:行号`，例如
  [`_agent.py:1060`](agentscope/src/agentscope/agent/_agent.py#L1060)。
- **文件级链接**：引用整个模块/示例时，可以省略行号，例如 [examples/console](agentscope/examples/console/README.md)。
- 链接路径**相对于当前 Markdown 文件**；`manual/` 与 `contracts/` 下的文件到源码是 `../../agentscope/...`。
- 结论只写源码能直接支撑的内容；推断会标“推断”，尚未复核的选型判断会标“初步”。
- 行号以当前工作区快照为准，上游更新后可能漂移；可用 `egm-drift-report` 复查。
- 测试命令默认在仓库的 `agentscope/` 目录下执行（例如 `cd agentscope && pytest tests/...`）。

### EGM 方法映射

| EGM 概念 | 在本项目中的落地 |
|---|---|
| **DNC（Design is the New Code）** | 每个模块先写 `Interface / Invariants / Side Effects / Verification` 契约，再写叙述 |
| **Peanuts** | [contracts/agent.md](#part-contract-agent) 等叶子契约 |
| **Hay** | [00-repo-map.md](#part-repo-map) 与各手册的编号标题 |
| **Elephant** | 带仓库上下文写手册，串联真实调用链 |
| **Goldfish** | 用新鲜上下文评审文档，避免“自己写、自己信” |
| **Drift Report** | 后续对契约与源码做一致性检查 |

### 目录结构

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

### 下一步（Phase 1 / Phase 2）

- **Phase 1：核心 SDK 补齐** —— `tool`（内置工具与 Tool 中间件）、`workspace` / 沙箱、`permission` / HITL 全量、`rag` / 长期记忆、`pipeline`。按同样的“机制 + 配方”模板写。
- **Phase 2：服务层与示例** —— `app` 单独处理（约 6.5 万行 / 226 文件），拆成 `router` / `service` / `channel` / `storage` / `message_bus` 五篇；补 `examples/` 场景映射，回答“每个 demo 对应哪条内核路径”。
- **Phase 3：一致性校验** —— 对全部契约跑 `egm-drift-report`，把“文档说的”和“代码做的”逐条对齐；再跑一轮 Goldfish 复审。


<a id="part-repo-map"></a>

## Part 1 · 仓库全景


> 快照：2026-12-02。路径相对于本文件；规模按当前工作区 `*.py` 文件行数统计（含空行与注释）。
> 先跑通最小示例：[manual/00-quickstart.md](#part-quickstart)。

### 1. 一句话定位

AgentScope 2.0 是阿里通义实验室 SysML 团队维护的多智能体平台：上层的 `agentscope` SDK 负责“拼装智能体”，下层的 `app` 负责把智能体变成可部署的服务（HTTP/Web UI/多渠道/实时语音）。

核心设计取向写在 [README_zh.md:64](agentscope/README_zh.md#L64)：**发挥模型的推理与工具调用能力，而不是用严格提示词和固化编排束缚模型。**

**成熟度**：`pyproject.toml` 的 classifier 是 `Development Status :: 4 - Beta`（[`pyproject.toml:12`](agentscope/pyproject.toml#L12)）；README 把实时语音和 SOP 标为 `实验性`（[`README_zh.md:76`](agentscope/README_zh.md#L76)、[`README_zh.md:84`](agentscope/README_zh.md#L84)）。“生产级”是官方定位，不等于每个子系统都已 GA。

### 2. 目录边界：哪些是核心、文档、Demo

| 目录 | 角色 | 是否核心 | 规模 / 说明 |
|---|---|---|---|
| [src/agentscope/](agentscope/src/agentscope) | SDK + 服务端实现 | **核心** | 27 个子包，Python 代码约 **146,821 行** |
| [src/agentscope/app/](agentscope/src/agentscope/app) | Agent Service（FastAPI、路由、渠道、存储） | **核心（服务层）** | 226 个文件 / **65,482 行**，占核心代码约 **44.6%** |
| [examples/](agentscope/examples) | 11 个可运行场景 Demo | Demo | agent_service、console、rag、realtime、workspace、pipeline 等 |
| [tests/](agentscope/tests) | 单元 + 集成测试 | 验证资产 | **259** 个 `*.py` 文件（含测试与辅助模块） |
| [docs/](agentscope/docs) | 发布说明 / 路线图 | 文档（很薄） | 只有 `NEWS.md`、`NEWS_zh.md`、`changelog.md`、`roadmap.md`；架构文档在 docs.agentscope.io |
| [scripts/](agentscope/scripts) | 辅助脚本 | 工具 | 例如 `model_examples` |
| [.github/](agentscope/.github) | CI、Issue/PR 模板、代码评审规范 | 治理 | [copilot-instructions.md](agentscope/.github/copilot-instructions.md) 是重要开发范式来源 |
| [assets/](agentscope/assets) | 图片等静态资源 | 非代码 | — |

**关键判断**：`app` 不是“附带的小服务”，它本身就是一个大子系统；读仓库时不要把 `src/agentscope` 当成一个同质的 SDK。

### 3. 核心代码分层

按“职责”而不是按目录字母序理解：

| 层 | 子包 | 行数（约） | 职责 |
|---|---|---|---|
| **交互/编排** | `agent` | 8,326 | `Agent`、ReAct 循环、实时 Agent、A2A Agent |
| | `pipeline` | 856 | Goal / Team 多智能体流水线 |
| | `console` / `tui` | 810 / 2,514 | 终端交互 |
| **模型能力** | `model` | 8,390 | ChatModel 抽象与各厂商适配 |
| | `formatter` | 6,035 | 把统一消息格式转成各厂商 API 格式 |
| | `embedding` / `asr` / `tts` / `classifier` | 2,536 / 1,075 / 3,514 / 721 | 向量、语音识别、语音合成、分类模型 |
| **工具与知识** | `tool` | 10,221 | Tool 协议、Toolkit、内置工具、MCP 适配 |
| | `skill` | 232 | Skill 数据模型与本地加载器 |
| | `mcp` | 787 | MCP 客户端与连接配置 |
| | `rag` | 5,780 | 文档解析、切分、向量库、检索 |
| **运行时机制** | `middleware` | 7,976 | 七段钩子、预算、路由、记忆、追踪、RAG |
| | `workspace` | 11,323 | 沙箱抽象与后端 |
| | `permission` | 1,147 | 权限规则、决策、HITL |
| | `state` / `event` | 507 / 697 | Agent 状态、事件总线 |
| | `sop` | 798 | 标准作业流程 |
| **服务层** | `app` | 65,482 | HTTP 服务、会话、渠道、存储、消息总线 |
| **基础设施** | `message` / `credential` / `exception` / `types` / `_utils` | 1,027 / 947 / 327 / 124 / 743 | 消息模型、凭证、异常、公共类型与工具 |

`workspace` 有 **7 个后端子包**（`_applecontainer`、`_bubblewrap`、`_daytona`、`_docker`、`_e2b`、`_k8s`、`_opensandbox`）加一个 Local 实现（`_local_workspace.py`）。

### 4. 主要应用场景 → 代码与示例

| 场景 | 成熟度 | 内核入口 | 示例 |
|---|---|---|---|
| 单智能体 SDK（ReAct、工具、结构化输出、中断恢复） | 核心 | [Agent](agentscope/src/agentscope/agent/_agent.py#L134)、[Toolkit](agentscope/src/agentscope/tool/_toolkit.py#L66) | [examples/console](agentscope/examples/console/README.md) |
| 终端 / TUI 交互 | 核心 | `console`、`tui` | [examples/tui](agentscope/examples/tui/README.md) |
| Agent Service + Web UI | Beta | `app`、`channel` | [examples/agent_service](agentscope/examples/agent_service/README.md)、[examples/web_ui](agentscope/examples/web_ui/frontend/README.md) |
| 多渠道（飞书 / Discord / 钉钉） | Beta | `app/channel` | — |
| A2A 多智能体互操作 | 核心 | `agent/_a2a_agent.py`、`state/_a2a_state.py` | [examples/a2a](agentscope/examples/a2a/README.md) |
| 长期记忆（Agentic Memory / ReMe / Mem0） | 核心 | `middleware/_longterm_memory` | [examples/long_term_memory](agentscope/examples/long_term_memory/agentic_memory/README.md) |
| RAG 知识库 | 核心 | `rag`、`middleware/_rag.py` | [examples/rag](agentscope/examples/rag/README.md) |
| 实时语音（WebRTC） | **实验性** | `realtime`、`agent/_realtime` | [examples/realtime](agentscope/examples/realtime/README.md) |
| 沙箱化代码执行 | 核心 | `workspace` | [examples/workspace](agentscope/examples/workspace/apple-container-workspace.md) |
| Pipeline / SOP | SOP **实验性** | `pipeline`、`sop` | [examples/pipeline/goal](agentscope/examples/pipeline/goal/README.md) |
| 可观测性 | 核心 | `middleware/_tracing` | [examples/mlflow](agentscope/examples/mlflow/README.md) |

### 5. 开发范式（源码可验证）

#### 5.1 组合式架构，而不是固化编排

`Agent` 的构造参数就是组合根：[`Agent.__init__`](agentscope/src/agentscope/agent/_agent.py#L137) 接收 `model`、`toolkit`、`middlewares`、`state`、`offloader` 和四个配置对象。框架不规定“必须先规划再调用”：模型通过推理产出文本/工具调用，`_next_action` 这个确定性状态机根据工具调用状态、结构化输出状态和迭代数决定下一步（[`_next_action`](agentscope/src/agentscope/agent/_agent.py#L3670)）。

#### 5.2 适配器模式贯穿所有外部依赖

- 模型：`model/_base.py` + 每个厂商一个子包；模型元数据放在 `_models/*.yaml`。
- 格式化：`formatter/` 按厂商拆分。
- MCP：`MCPClient` 统一 stdio / SSE / Streamable HTTP 三种传输（[`MCPClient`](agentscope/src/agentscope/mcp/_mcp_client.py#L32)）。
- 沙箱：`workspace/_base.py` + 7 个后端子包 + Local 实现。

#### 5.3 工具、Skill、MCP 统一成“工具组”

[`ToolGroup`](agentscope/src/agentscope/tool/_tool_group.py#L10) 同时持有 `tools`、`skills_or_loaders`、`mcps`；模型通过内置 `reset_tools` 工具自行激活/停用工具组（[`ResetTools`](agentscope/src/agentscope/tool/_builtin/_meta.py#L21)）。这是一种“把工具治理交给模型”的设计，也意味着**组不是权限边界**：`reset_tools` 的 schema 会列出所有非 basic 组，模型可以激活它们。

#### 5.4 渐进式披露（Progressive Disclosure）

- Skill 只在 system prompt 里放“名称 + 描述 + 目录”（[`get_skill_instructions`](agentscope/src/agentscope/tool/_toolkit.py#L431)），完整 Markdown 要等模型调用 `Skill` 工具才返回（[`SkillViewer.call`](agentscope/src/agentscope/tool/_builtin/_skill.py#L90)）。
- 工具 schema 只包含当前激活的工具组，加上按条件出现的 `reset_tools` / `Skill` 内置工具（[`get_tool_schemas`](agentscope/src/agentscope/tool/_toolkit.py#L171)、[`_get_available_tools`](agentscope/src/agentscope/tool/_toolkit.py#L473)）。
- 注意：这只延迟“首次注入成本”。技能正文一旦加载，会留在上下文直到压缩。

#### 5.5 懒加载与可选依赖

[`.github/copilot-instructions.md:10`](agentscope/.github/copilot-instructions.md#L10) 明确要求：**非 `pyproject.toml` 核心依赖的第三方库，必须在用到处导入，不要在文件顶部集中导入**；需要基类时用工厂模式延迟导入。`pyproject.toml` 也把模型、服务、存储、渠道、沙箱等拆成 extras（[`pyproject.toml:55`](agentscope/pyproject.toml#L55)）。

#### 5.6 私有模块 + `__init__.py` 控制公开 API

[`.github/copilot-instructions.md:27`](agentscope/.github/copilot-instructions.md#L27)：`src/agentscope` 下的 Python 文件统一 `_` 前缀，对外暴露由 `__init__.py` 控制；内部类/函数也要 `_` 前缀。看代码时先看 `__init__.py` 的 `__all__`，再看 `_` 实现。

#### 5.7 异步流式 + 事件

Agent 的公开入口是 `reply_stream`（[`reply_stream`](agentscope/src/agentscope/agent/_agent.py#L283)），内部通过 `AsyncGenerator` 产出 `AgentEvent`；工具执行也统一成 `ToolChunk` 流（[`Toolkit.call_tool`](agentscope/src/agentscope/tool/_toolkit.py#L225)）。

#### 5.8 测试镜像源码，整结构断言

[`.github/copilot-instructions.md:37`](agentscope/.github/copilot-instructions.md#L37)：新功能必须有单元测试；测试断言要比较**整个数据结构**，不要只挑字段；随机字段用 `tests/utils.py` 的 `AnyString` / `AnyValue`。测试目录按模块命名（如 `middleware_budget_test.py`、`skill_loader_test.py`、`mcp_client_reconnect_test.py`），但不是严格一一对应。

#### 5.9 工程约束

- 文档字符串必须英文、完整、reStructuredText 风格（[`.github/copilot-instructions.md:45`](agentscope/.github/copilot-instructions.md#L45)）。
- Conventional Commits，PR 标题 `feat(scope): description`（[`.github/copilot-instructions.md:91`](agentscope/.github/copilot-instructions.md#L91)）。
- `pre-commit` 严格执行；禁止文件级跳过检查（[`.github/copilot-instructions.md:84`](agentscope/.github/copilot-instructions.md#L84)）。

### 6. 运行时约束（选型前必读）

#### 6.1 并发

`Agent` 实例**不是并发安全的**。`_reply_impl` 直接改写共享的 `state.reply_context`、`cur_iter` 和 `context`（[`_agent.py:1138`](agentscope/src/agentscope/agent/_agent.py#L1138)、[`_agent.py:1301`](agentscope/src/agentscope/agent/_agent.py#L1301)），循环本身没有锁。同一 Agent 上并发 `reply()` 会互相覆盖。

服务层的做法是按 session 加分布式锁，串行化同一会话的运行（[`app/_service/_chat.py:1270`](agentscope/src/agentscope/app/_service/_chat.py#L1270)）。SDK 直接用于多用户服务时，需要自己实现“一个 Agent/一个会话同时只有一个活跃回复”。

#### 6.2 中间件状态

中间件实例可能被多个 Agent 共享。内置预算中间件把自己设计成“实例无状态”，状态按 `get_middleware_key()` 放进 `agent.state.middle_context`（[`_budget.py:81`](agentscope/src/agentscope/middleware/_budget.py#L81)）。自定义中间件如果在 `__init__` 里存可变状态，要确认它不会被并发/多 Agent 复用。

#### 6.3 MCP 生命周期

`MCPClient` 没有自动重连或健康检查。stateful 连接由后台 `_lifecycle_task` 持有；异常退出后 `_is_connected` 不会自动复位，通常需要显式 `close()` 再 `connect()`（[`_mcp_client.py:397`](agentscope/src/agentscope/mcp/_mcp_client.py#L397)、[`_mcp_client.py:477`](agentscope/src/agentscope/mcp/_mcp_client.py#L477)）。`list_tools` 失败时 `Toolkit` 只记录 warning 并跳过，该服务器的工具会在本轮消失（[`_toolkit.py:535`](agentscope/src/agentscope/tool/_toolkit.py#L535)）。

#### 6.4 信任边界

- MCP 服务器提供的工具描述、schema、结果会原样进入模型上下文；`trust_annotations=False` 只关闭 `readOnlyHint`，不审查内容。
- Skill 正文同样是指令注入面；上传/远程技能不应直接进入高权限 Agent。
- stdio MCP 会执行配置里的命令；如果配置来自 Hub 卡片或用户输入，等于远程指定本地命令执行。

#### 6.5 每步发现成本

每个推理步都会重新生成系统提示和工具 schema：Skill 侧会重新发现 manifest（`scan_subdir=True` 时 `os.walk`），MCP 侧会对每个激活组调 `list_tools()`，stateful 走 `cache_mode="refresh"`（[`_agent.py:3348`](agentscope/src/agentscope/agent/_agent.py#L3348)、[`_toolkit.py:526`](agentscope/src/agentscope/tool/_toolkit.py#L526)、[`_mcp_client.py:602`](agentscope/src/agentscope/mcp/_mcp_client.py#L602)）。技能树或 MCP 数量大时，这是固定延迟。

### 7. 短板与取舍（初步，Phase 1 逐条验证）

1. **SDK 与服务层分层，而不是单纯“服务层膨胀”**：`app` 65,482 行 / 226 个文件，确实占核心代码 44.6%，但它提供的是 SDK 没有的生产能力：会话锁、持久化、鉴权/租户、渠道接入、调度、Hub、WebRTC。只用 SDK 需要自建这些能力；不能简单说“跳过 app 就行”。
2. **本地架构文档缺失**：`docs/` 只有发布说明和路线图，没有“模块边界 / 调用链 / 扩展点”文档；架构说明主要在外部站点，存在与代码漂移的风险。
3. **可选依赖与后端矩阵大**：`pyproject.toml` 的 extras 覆盖模型、服务、存储、渠道、工作空间、实时语音等；`workspace` 有 7 个后端子包 + Local 实现，测试与维护成本高。
4. **测试矩阵重**：259 个 `*.py` 文件（含辅助模块），其中包含 A2A、MCP、各沙箱后端、实时语音等集成型测试；本地全量跑通需要外部服务或容器环境。
5. **跨平台差异**：Apple Container 仅 macOS，Bubblewrap 仅 Linux；Windows 主要走 Local/PowerShell 路径。文档需要明确“哪些能力在哪个平台可用”。
6. **`skill` 模块很小但机制隐蔽**：`skill` 只有 232 行，真正的执行发生在 `Toolkit` 的提示注入 + `SkillViewer` 工具 + `Agent._get_system_prompt` 三处；只看 `skill/` 目录会误以为它是个独立运行时。
7. **中间件“构造时分桶一次”是设计取舍**：源码注释明确 `(only once)`（[`_agent.py:237`](agentscope/src/agentscope/agent/_agent.py#L237)），换来确定顺序和低开销；代价是运行中不能动态替换中间件。不是缺陷，但使用时要重建 Agent。
8. **MCP 状态语义部分类型化、部分启发式**：`is_stateful` 是带描述的类型字段，stdio 必须 stateful 也在构造时校验（[`_mcp_client.py:98`](agentscope/src/agentscope/mcp/_mcp_client.py#L98)、[`_mcp_client.py:183`](agentscope/src/agentscope/mcp/_mcp_client.py#L183)）；真正未类型化的是 SSE/Streamable HTTP 靠 URL 路径推断（[`_mcp_client.py:277`](agentscope/src/agentscope/mcp/_mcp_client.py#L277)）。
9. **成熟度不均**：核心 SDK 稳定，Service 是 Beta，实时语音/SOP 标为实验性；选型时不要把“官方定位 production-ready”当成所有子系统的 GA 承诺。
10. **Agent 并发约束容易被忽略**：SDK 不提供锁，文档/示例如果直接放进多用户服务，会出现回复上下文互相覆盖。

### 8. 推荐阅读顺序

1. **先跑通**：[manual/00-quickstart.md](#part-quickstart)。
2. **再建立循环模型**：[manual/01-agent-loop.md](#part-agent) —— 看懂 `reply` → `_reply_impl` → `_next_action` → `_reasoning` / `_acting`。
3. **再看横向扩展**：[manual/02-middleware.md](#part-middleware) —— 理解为什么大多数能力扩展不需要改 `Agent`。
4. **再看两个“外部能力接入”范例**：[manual/03-skill.md](#part-skill)（本地知识/流程）和 [manual/04-mcp.md](#part-mcp)（外部工具协议）。
5. **最后进服务层**：Phase 2 的 `app` 章节，按 `router → service → channel → storage → message_bus` 的顺序读。

> 本页只回答“仓库长什么样”。每条结论的源码依据见各模块契约与手册；标为“初步”的条目会在 Phase 1 用源码逐条复核。


<a id="part-quickstart"></a>

## Part 2 · 最小可运行骨架


> 目标：先跑通一个 Agent，再读后面的机制章节。安装命令从仓库根目录（与 `agentscope/` 同级）执行；运行/测试命令在 `agentscope/` 下执行。

### 1. 前置条件

- Python **3.11+**（[`pyproject.toml:20`](agentscope/pyproject.toml#L20)）。
- 一个可用的模型凭证。下面的示例使用 DashScope；换成 OpenAI/Anthropic 时只需替换模型类与凭证类。
- 如果使用 MCP 的 stdio 示例，需要 Node.js / `npx`；如果用 Docker/K8s 等工作空间后端，需要对应环境。

### 2. 安装

以下命令默认从**仓库根目录**（与 `agentscope/` 同级）执行。

```bash
# 如果还没有 uv
pip install uv

# 创建并激活虚拟环境
uv venv --python 3.11
# Windows PowerShell:
.venv\Scripts\Activate.ps1
# macOS / Linux:
# source .venv/bin/activate

cd agentscope
uv pip install -e .
```

如果没有 `uv`，也可以用标准库 venv：

```bash
python -m venv .venv
# 激活方式同上
cd agentscope
python -m pip install -e .
```

基础依赖已经包含 `openai`、`anthropic`、`dashscope`、`mcp` 等（[`pyproject.toml:21`](agentscope/pyproject.toml#L21)）。只有在使用 Gemini/Ollama/xAI 等可选适配时才需要额外 extras：

```bash
uv pip install -e ".[models]"
```

### 3. 配置凭证

在 [DashScope 控制台](https://dashscope.console.aliyun.com/) 创建 API key，然后设置环境变量：

```bash
# Linux / macOS
export DASHSCOPE_API_KEY="sk-..."

# Windows PowerShell
$env:DASHSCOPE_API_KEY="sk-..."
```

如果不用 DashScope，把 `DashScopeChatModel` / `DashScopeCredential` 换成对应厂商的模型/凭证类；可用 [`model/__init__.py`](agentscope/src/agentscope/model/__init__.py) 和 [`credential/__init__.py`](agentscope/src/agentscope/credential/__init__.py) 的导出列表确认类名。

### 4. 最小 Agent

```python
import asyncio
import os

from agentscope.agent import Agent
from agentscope.credential import DashScopeCredential
from agentscope.message import UserMsg
from agentscope.model import DashScopeChatModel
from agentscope.tool import Toolkit


async def main() -> None:
    agent = Agent(
        name="Friday",
        system_prompt="You are a helpful assistant.",
        model=DashScopeChatModel(
            credential=DashScopeCredential(
                api_key=os.environ["DASHSCOPE_API_KEY"],
            ),
            model="qwen3.6-plus",
        ),
        toolkit=Toolkit(),
    )

    reply = await agent.reply(
        UserMsg(
            name="user",
            content="Say hello in one sentence.",
        ),
    )
    print(reply.get_text_content())


asyncio.run(main())
```

要点：

- `UserMsg` 会把字符串自动包成 `TextBlock`（[`UserMsg`](agentscope/src/agentscope/message/_base.py#L585)）。
- `reply` 返回最终 `Msg`；`get_text_content()` 只拼接顶层文本块（[`get_text_content`](agentscope/src/agentscope/message/_base.py#L160)）。
- 这个最小示例**不挂工具**，确保第一次运行就能拿到回复。工具调用、用户确认与 HITL 往返见 [01-agent-loop.md](01-agent-loop.md) §5。
- 如果一定要在示例里用 `Bash`：只有**非只读**命令才会触发确认；`ls` / `find` 等只读命令会走只读快速路径自动 `ALLOW`。Windows 上 `Bash` 实际走 `cmd /c`，可以改用 `PowerShell()`。SDK 脚本没有交互确认 UI；需要确认时按 01 §5 用 `UserConfirmResultEvent` 完成往返。

### 5. 流式消费

```python
from agentscope.event import ReplyEndEvent, TextBlockDeltaEvent
from agentscope.message import UserMsg


async def stream_reply(agent) -> None:
    async for event in agent.reply_stream(
        UserMsg(name="user", content="Hello"),
        yield_final_msg=True,
    ):
        if isinstance(event, TextBlockDeltaEvent):
            print(event.delta, end="")
        elif isinstance(event, ReplyEndEvent):
            break


# 在 main() 里：await stream_reply(agent)
```

- `reply_stream` 默认过滤最终 `Msg`；只有 `yield_final_msg=True` 才会把它交给调用方（[`reply_stream`](agentscope/src/agentscope/agent/_agent.py#L283)）。
- `AgentEvent` 是联合类型别名，基类是 `EventBase`（[`event/_event.py:69`](agentscope/src/agentscope/event/_event.py#L69)、[`event/_event.py:591`](agentscope/src/agentscope/event/_event.py#L591)）。完整事件表见 [01-agent-loop.md](01-agent-loop.md) §3。

### 6. 最小自定义工具

```python
from agentscope.agent import Agent
from agentscope.tool import FunctionTool, Toolkit

def get_weather(city: str) -> str:
    """Get the current weather for a city.

    Args:
        city (str): The city name.
    """
    return f"{city}: sunny, 25°C"

weather_tool = FunctionTool(
    get_weather,
    is_concurrency_safe=True,
    is_read_only=True,
)

# 把 §4 的 toolkit=Toolkit() 换成：
agent = Agent(..., toolkit=Toolkit(tools=[weather_tool]))
```

`FunctionTool` 从函数签名和 docstring 自动生成 JSON schema（[`FunctionTool.__init__`](agentscope/src/agentscope/tool/_adapters.py#L57)）。**非只读**的自定义函数工具默认 `ASK`；示例里的 `get_weather` 标了 `is_read_only=True`，会走只读快速路径自动 `ALLOW`，所以不会触发确认（[`permission/_engine.py:659`](agentscope/src/agentscope/permission/_engine.py#L659)）。如果要强制确认，不要标只读，或用权限规则/中间件拦截。

### 7. 接下来读什么

- 循环、事件、HITL：[01-agent-loop.md](01-agent-loop.md)
- 中间件：[02-middleware.md](02-middleware.md)
- Skill：[03-skill.md](03-skill.md)
- MCP：[04-mcp.md](04-mcp.md)
- 完整可运行示例：[`examples/console`](agentscope/examples/console/README.md)


<a id="part-agent"></a>

## Part 3 · Agent 与 ReAct 循环


> 目标：读完这一章，你能准确回答“一次 `agent.reply()` 到底发生了什么”，并知道改循环、改输入、改工具执行、改模型调用时该动哪里。
> 前置：先跑通 [00-quickstart.md](00-quickstart.md) 的最小示例。

### 1. 本章解决什么问题

先定义三个词：

- **ReAct 循环**：模型先推理（Reasoning），产出文本或工具调用；框架执行工具（Acting），把结果写回上下文；模型再基于结果推理，直到没有工具要执行、或达到退出条件。
- **Tool（工具）**：模型可调用的能力单元，暴露 `name`、`description`、`input_schema` 和一个 `call` 实现。最小定义见 §6.7。
- **Event（事件）**：Agent 在一次回复中向外流式推送的状态变化，例如文本增量、工具调用开始/结束、需要用户确认。事件基类是 `EventBase`，`AgentEvent` 是联合类型别名（[`event/_event.py:69`](agentscope/src/agentscope/event/_event.py#L69)、[`event/_event.py:591`](agentscope/src/agentscope/event/_event.py#L591)）。

`Agent` 把这些部件组合起来：模型、工具、中间件、状态、事件。理解它的关键是 **`_reply_impl` 里的那个 `while True`**：每一轮先由 `_next_action` 这个确定性状态机决定“继续推理 / 执行工具 / 结束”，再由对应分支执行。

> 注意：决定下一步的是 **代码里的状态机**，不是模型。模型只负责在推理阶段产出文本和工具调用；`_next_action` 根据最后一条消息、工具调用状态、结构化输出状态和迭代数返回 `Reasoning` / `Acting` / `Exit`（[`_next_action`](agentscope/src/agentscope/agent/_agent.py#L3670)）。

### 2. 一张图

```mermaid
flowchart TD
    A["reply / reply_stream"] --> B["_reply：on_reply 中间件链"]
    B --> C["_reply_impl"]
    C --> D{"_next_action（确定性状态机）"}
    D -->|Reasoning| E["compress_context → inject_runtime_state → _reasoning"]
    E --> F["_reasoning_impl → _prepare_model_input → _call_model"]
    F --> G["模型返回文本 / tool_calls"]
    G --> D
    D -->|Acting| H["_batch_tool_calls"]
    H --> I["sequential / concurrent 执行"]
    I --> J["_execute_tool_call → 权限 → ALLOW? → _acting → toolkit.call_tool"]
    J --> D
    D -->|Exit| K["ReplyEndEvent / 最终 Msg"]
```

### 3. 关键对象与事件

| 对象 | 位置 | 职责 |
|---|---|---|
| `Agent` | [`_agent.py:134`](agentscope/src/agentscope/agent/_agent.py#L134) | 编排入口，持有 model/toolkit/middlewares/state |
| `AgentState` | [`state/_state.py:226`](agentscope/src/agentscope/state/_state.py#L226) | 可持久化的会话状态 |
| `_next_action` | [`_agent.py:3670`](agentscope/src/agentscope/agent/_agent.py#L3670) | 只读决策：`Reasoning` / `Acting` / `Exit` |
| `Reasoning` / `Acting` / `Exit` | [`agent/_utils.py:26`](agentscope/src/agentscope/agent/_utils.py#L26) | 决策结果的数据类 |
| `Toolkit` | [`tool/_toolkit.py:66`](agentscope/src/agentscope/tool/_toolkit.py#L66) | 工具注册、schema、调用、MCP/Skill 汇总 |
| `MiddlewareBase` | [`middleware/_base.py:13`](agentscope/src/agentscope/middleware/_base.py#L13) | 七段钩子 |
| `EventBase` | [`event/_event.py:69`](agentscope/src/agentscope/event/_event.py#L69) | 事件基类 |
| `AgentEvent` | [`event/_event.py:591`](agentscope/src/agentscope/event/_event.py#L591) | 联合类型别名，不是可继承的类 |

#### 3.1 事件分类

| 类别 | 事件 | 位置 |
|---|---|---|
| 回复边界 | `ReplyStartEvent` / `ReplyEndEvent` | [`82`](agentscope/src/agentscope/event/_event.py#L82) / [`111`](agentscope/src/agentscope/event/_event.py#L111) |
| 模型调用 | `ModelCallStartEvent` / `ModelCallEndEvent` | [`127`](agentscope/src/agentscope/event/_event.py#L127) / [`138`](agentscope/src/agentscope/event/_event.py#L138) |
| 文本/思考/数据块 | `TextBlock*` / `ThinkingBlock*` / `DataBlock*` | [`159`](agentscope/src/agentscope/event/_event.py#L159) 起 |
| 工具调用 | `ToolCallStartEvent` / `ToolCallDeltaEvent` / `ToolCallEndEvent` | [`313`](agentscope/src/agentscope/event/_event.py#L313) / [`326`](agentscope/src/agentscope/event/_event.py#L326) / [`339`](agentscope/src/agentscope/event/_event.py#L339) |
| 工具结果 | `ToolResultStartEvent` / `ToolResultTextDeltaEvent` / `ToolResultDataDeltaEvent` / `ToolResultEndEvent` | [`350`](agentscope/src/agentscope/event/_event.py#L350) / [`363`](agentscope/src/agentscope/event/_event.py#L363) / [`378`](agentscope/src/agentscope/event/_event.py#L378) / [`412`](agentscope/src/agentscope/event/_event.py#L412) |
| HITL | `RequireUserConfirmEvent` / `RequireExternalExecutionEvent` / `UserConfirmResultEvent` / `UserInterruptEvent` / `ExternalExecutionResultEvent` | [`446`](agentscope/src/agentscope/event/_event.py#L446) / [`459`](agentscope/src/agentscope/event/_event.py#L459) / [`486`](agentscope/src/agentscope/event/_event.py#L486) / [`499`](agentscope/src/agentscope/event/_event.py#L499) / [`526`](agentscope/src/agentscope/event/_event.py#L526) |
| 自定义/超限 | `CustomEvent` / `ExceedMaxItersEvent`（已弃用） | [`539`](agentscope/src/agentscope/event/_event.py#L539) / [`434`](agentscope/src/agentscope/event/_event.py#L434) |

最小消费方式：

```python
from agentscope.event import ReplyEndEvent, TextBlockDeltaEvent

async for event in agent.reply_stream(msg, yield_final_msg=True):
    if isinstance(event, TextBlockDeltaEvent):
        print(event.delta, end="")
    elif isinstance(event, ReplyEndEvent):
        break
```

### 4. 调用链：一次 `reply()` 的完整路径

#### 4.1 入口：`reply` / `reply_stream`

- [`reply_stream`](agentscope/src/agentscope/agent/_agent.py#L283) 把 `_reply` 的产出转发给调用方，但在 `yield_final_msg=False`（默认）时**过滤掉最终 `Msg`**（[`_agent.py:319`](agentscope/src/agentscope/agent/_agent.py#L319)）。
- [`reply`](agentscope/src/agentscope/agent/_agent.py#L327) 消费整条流，返回最后一个 `Msg`。

> 需要拿最终消息（尤其是结构化输出）时，用 `reply(...)` 或 `reply_stream(..., yield_final_msg=True)`。

#### 4.2 `_reply`：挂上 `on_reply` 中间件

[`_reply`](agentscope/src/agentscope/agent/_agent.py#L923)：

1. 没有 `on_reply` 中间件时，直接跑 `_reply_impl`。
2. 否则构造洋葱链，每个中间件都可以在 `next_handler()` 前后加逻辑，甚至吞掉事件。

关键细节：`_receive_reply_end` 初始为 `False`（[`_agent.py:994`](agentscope/src/agentscope/agent/_agent.py#L994)），只有在收到 `ReplyEndEvent` 时才置真（[`_agent.py:998`](agentscope/src/agentscope/agent/_agent.py#L998)）。这就是“中间件可以吞掉结束事件、强制再来一轮”的机制。

#### 4.3 `_reply_impl`：输入分流与循环

[`_reply_impl`](agentscope/src/agentscope/agent/_agent.py#L1060) 按顺序做：

1. **输入分流**（[`_agent.py:1084`](agentscope/src/agentscope/agent/_agent.py#L1084)）：`UserConfirmResultEvent` / `UserInterruptEvent` / `ExternalExecutionResultEvent` 走“恢复/中断”路径；其余当作新消息。
2. **中断短路**（[`_agent.py:1105`](agentscope/src/agentscope/agent/_agent.py#L1105)）：`UserInterruptEvent` 且当前回复有挂起工具调用时，直接返回，由 `finally` 收尾。
3. **HITL 恢复时忽略新 schema**（[`_agent.py:1098`](agentscope/src/agentscope/agent/_agent.py#L1098)）：用事件恢复时，新传入的 `structured_schema` 会被忽略，沿用挂起回复的 schema。
4. **检查是否在等外部事件**（[`_agent.py:1121`](agentscope/src/agentscope/agent/_agent.py#L1121)）。
5. **处理事件或新消息**（[`_agent.py:1128`](agentscope/src/agentscope/agent/_agent.py#L1128)）：
   - 等事件：`_handle_incoming_event` 消费确认/外部执行结果；
   - 新消息：`_handle_incoming_messages` 写入上下文，创建新的 `ReplyContext`，发出 `ReplyStartEvent`（[`_agent.py:1145`](agentscope/src/agentscope/agent/_agent.py#L1145)）。
6. **结构化输出工具**（[`_agent.py:1159`](agentscope/src/agentscope/agent/_agent.py#L1159)）：先移除旧的 `_GenerateStructuredOutput`，再按本次 `structured_schema` 注册。
7. **进入 `while True`**（[`_agent.py:1175`](agentscope/src/agentscope/agent/_agent.py#L1175)）。

#### 4.4 循环：`_next_action` 的三岔口

| 条件 | 返回 | 位置 |
|---|---|---|
| 最后一条消息里有可执行工具调用 | `Acting(tool_calls)` | [`_agent.py:3702`](agentscope/src/agentscope/agent/_agent.py#L3702) |
| 有工具在等用户确认/外部执行 | `Exit(exit_events=None)`（挂起，不结束） | [`_agent.py:3706`](agentscope/src/agentscope/agent/_agent.py#L3706) |
| 有结构化输出要求且已完成 | `Exit` + `ReplyEndEvent(COMPLETED)` | [`_agent.py:3728`](agentscope/src/agentscope/agent/_agent.py#L3728) |
| 有结构化输出要求、未完成、仍有宽限 | `Reasoning` + 提示/强制 `tool_choice` | [`_agent.py:3750`](agentscope/src/agentscope/agent/_agent.py#L3750) |
| 有结构化输出要求、宽限耗尽 | `Exit` + `ExceedMaxItersEvent` + `ReplyEndEvent(EXCEED_MAX_ITERS)`；`structured_output` 可为 `None` | [`_agent.py:3773`](agentscope/src/agentscope/agent/_agent.py#L3773) |
| 有最终文本消息 | `Exit` + `ReplyEndEvent` | [`_agent.py:3830`](agentscope/src/agentscope/agent/_agent.py#L3830) |
| 迭代数到上限 | 先强制收尾；仍无最终文本才 `EXCEED_MAX_ITERS` | [`_agent.py:3876`](agentscope/src/agentscope/agent/_agent.py#L3876)、[`_agent.py:3894`](agentscope/src/agentscope/agent/_agent.py#L3894) |

#### 4.5 Reasoning 分支

[`_agent.py:1211`](agentscope/src/agentscope/agent/_agent.py#L1211)：

1. 如果有 `hint`，写入上下文。
2. `await self.compress_context()`（[`_agent.py:1218`](agentscope/src/agentscope/agent/_agent.py#L1218)）。
3. `_inject_runtime_state()`（[`_agent.py:1221`](agentscope/src/agentscope/agent/_agent.py#L1221)）。
4. `_reasoning(tool_choice)`（[`_agent.py:1226`](agentscope/src/agentscope/agent/_agent.py#L1226)）：
   - `_reasoning` 负责 `on_reasoning` 中间件链（[`_agent.py:1670`](agentscope/src/agentscope/agent/_agent.py#L1670)）。
   - `_reasoning_impl` 发 `ModelCallStartEvent`，调 `_prepare_model_input`（[`_agent.py:1757`](agentscope/src/agentscope/agent/_agent.py#L1757)），再调 `_call_model`（[`_agent.py:1760`](agentscope/src/agentscope/agent/_agent.py#L1760)）。
   - `_prepare_model_input` 组装 system prompt、summary、context、工具 schema（[`_agent.py:3368`](agentscope/src/agentscope/agent/_agent.py#L3368)）。
   - `_call_model` 负责重试、fallback 模型、`on_model_call` 中间件链（[`_agent.py:3406`](agentscope/src/agentscope/agent/_agent.py#L3406)）。

#### 4.6 Acting 分支：权限的四个出口

[`_agent.py:1247`](agentscope/src/agentscope/agent/_agent.py#L1247)：

1. `_batch_tool_calls` 按 `is_concurrency_safe` 分批（[`_agent.py:2136`](agentscope/src/agentscope/agent/_agent.py#L2136)）。
2. 顺序批走 `_execute_sequential_tool_calls`，并发批走 `_execute_concurrent_tool_calls`。
3. 单个工具调用走 `_execute_tool_call`（[`_agent.py:2470`](agentscope/src/agentscope/agent/_agent.py#L2470)），权限检查后有四个出口：

| 决策 | 行为 | 位置 |
|---|---|---|
| `ASK` / `PASSTHROUGH` | 工具状态置 `ASKING`，发 `RequireUserConfirmEvent`，返回 | [`_agent.py:2628`](agentscope/src/agentscope/agent/_agent.py#L2628) |
| `DENY` | 发错误工具结果（`ToolResultState.DENIED`），返回 | [`_agent.py:2634`](agentscope/src/agentscope/agent/_agent.py#L2634) |
| `ALLOW` + 外部工具 | 发 `RequireExternalExecutionEvent`，返回；**不进入 `_acting`** | [`_agent.py:2659`](agentscope/src/agentscope/agent/_agent.py#L2659) |
| `ALLOW` + 本地工具 | `_acting` → `_acting_impl` → `toolkit.call_tool` | [`_agent.py:2683`](agentscope/src/agentscope/agent/_agent.py#L2683)、[`_agent.py:2789`](agentscope/src/agentscope/agent/_agent.py#L2789) |

> 因此 `on_acting` 只对“允许执行的本地工具”触发；DENY 和外部执行都不会经过它。

#### 4.7 收尾

- 每轮结束，如果没有任何未完成工具调用，`cur_iter += 1`（[`_agent.py:1301`](agentscope/src/agentscope/agent/_agent.py#L1301)）。
- `Exit` 分支根据 `finished_reason` 发 `ReplyEndEvent`。
- `CancelledError` 走中断收尾：`interrupt_reply` + fallback `AssistantMsg`（[`_agent.py:1322`](agentscope/src/agentscope/agent/_agent.py#L1322)）。

### 5. HITL：一轮完整往返

HITL（Human-in-the-Loop，人在回路）是“工具执行到一半停下来，等人确认或外部执行，再用事件恢复”的机制。

#### 5.1 权限模式

权限引擎先看 `PermissionMode`，再按规则和工具自身的 `check_permissions` 决策（[`permission/_types.py:18`](agentscope/src/agentscope/permission/_types.py#L18)、[`permission/_engine.py:104`](agentscope/src/agentscope/permission/_engine.py#L104)）：

| 模式 | 行为 |
|---|---|
| `DEFAULT` | 默认逐次确认；allow 规则或只读快速路径可放行；安全 ASK 不能被 allow 规则覆盖 |
| `ACCEPT_EDITS` | 工作目录内的文件读写/文件系统命令自动允许，其余按正常规则 |
| `EXPLORE` | 无 deny/ask 规则时，只读工具/命令允许，修改类工具/非只读 MCP 拒绝；ask 规则优先，可让只读调用也 ASK |
| `BYPASS` | 跳过安全提示；仍遵守 deny/ask 规则和工具 DENY；其余放行 |
| `DONT_ASK` | 工作目录内的编辑/文件系统命令自动允许；匹配 allow 规则的调用可 ALLOW；其余 ASK（含安全 ASK）转 DENY；只读路径仍允许 |

默认是 `DEFAULT`（[`permission/_context.py:31`](agentscope/src/agentscope/permission/_context.py#L31)）。无人值守部署通常用 `DONT_ASK`，此时“需要确认”的工具会直接不可用，而不是等待。

#### 5.2 挂起与恢复

第一次 `reply` 遇到 `ASK` 时会挂起：

```python
parked = await agent.reply(UserMsg(name="user", content="Delete the temp file."))
# parked.finished_reason is None
# agent.state.reply_id 仍然指向这次未完成的回复
```

挂起的语义来自 `_next_action` 返回 `Exit(exit_events=None)`（[`_agent.py:3706`](agentscope/src/agentscope/agent/_agent.py#L3706)）：`_reply_impl` 收到没有 `exit_events` 的 `Exit` 时直接 `yield exit_msg` 并 `return`，**不发 `ReplyEndEvent`**（[`_agent.py:1183`](agentscope/src/agentscope/agent/_agent.py#L1183)）。

用户确认时，先捕获 `RequireUserConfirmEvent` 里的 pending tool call，再把它原样放进 `ConfirmResult`：

```python
from agentscope.event import (
    ConfirmResult,
    RequireUserConfirmEvent,
    UserConfirmResultEvent,
)
from agentscope.message import UserMsg

pending = None
reply_id = None
async for event in agent.reply_stream(
    UserMsg(name="user", content="Delete the temp file."),
):
    if isinstance(event, RequireUserConfirmEvent):
        pending = event.tool_calls[0]
        reply_id = event.reply_id
        break

assert pending is not None and reply_id is not None, (
    "the agent did not request confirmation"
)

final = await agent.reply(
    UserConfirmResultEvent(
        reply_id=reply_id,
        confirm_results=[
            ConfirmResult(confirmed=True, tool_call=pending),
        ],
    ),
)
```

> `ConfirmResult.tool_call` 的 `name` / `input` 会覆盖挂起调用的对应字段（[`_agent.py:2006`](agentscope/src/agentscope/agent/_agent.py#L2006)）。原样传 `pending` 表示“确认原调用”；修改它则表示“改成执行另一条命令”。`id` 必须匹配一个挂起调用，否则该确认不会被应用。

恢复时：

- `confirmed=True` → 工具状态改为 `ALLOWED`，下次 `_next_action` 返回 `Acting` 执行它（[`_agent.py:1999`](agentscope/src/agentscope/agent/_agent.py#L1999)）。
- `confirmed=False` → 发 `ToolResultState.DENIED` 的工具结果（[`_agent.py:2016`](agentscope/src/agentscope/agent/_agent.py#L2016)）。
- `cur_iter` 不会因为一次确认就推进；只有本轮所有工具都有结果时才 `+= 1`（[`_agent.py:1301`](agentscope/src/agentscope/agent/_agent.py#L1301)）。
- 恢复时新传入的 `structured_schema` 会被忽略（[`_agent.py:1098`](agentscope/src/agentscope/agent/_agent.py#L1098)）。

#### 5.3 中断

如果回复正在挂起（等确认/外部执行），发送 `UserInterruptEvent`：

- 不进入推理-行动循环；
- `interrupt_reply` 关闭所有挂起工具，写 `INTERRUPTED` 结果；
- 发 `ReplyEndEvent(INTERRUPTED)` 和 fallback `AssistantMsg`（[`_agent.py:1002`](agentscope/src/agentscope/agent/_agent.py#L1002)）。

如果回复正在主动生成，不要用 `UserInterruptEvent`；取消底层 task，让 `CancelledError` 清理路径处理。

### 6. 开发配方

#### 6.1 改循环上限 / 强制收尾

- 调 `ReActConfig.max_iters`（默认 50）与 `structured_output_grace_iters`（默认 5），见 [`_config.py:392`](agentscope/src/agentscope/agent/_config.py#L392)。
- 到上限时，框架会先做一次强制收尾调用（`tool_choice="none"` 或只允许结构化输出工具），仍无最终文本才发 `EXCEED_MAX_ITERS`（[`_agent.py:3876`](agentscope/src/agentscope/agent/_agent.py#L3876)）。

**不要**在 `_next_action` 里改 `state`；它是只读决策函数。

#### 6.2 增加一种输入 / 恢复方式

**场景**：接入新的“外部执行结果”或“用户确认”事件。

1. 在 `event/_event.py` 定义事件类，**继承 `EventBase`** 或复用 `CustomEvent`；不要继承 `AgentEvent`（它是联合类型别名）。
2. 在 `_reply_impl` 的输入分流处识别它（[`_agent.py:1084`](agentscope/src/agentscope/agent/_agent.py#L1084)）。
3. 在 `_check_incoming_event` / `_handle_incoming_event` 里处理状态迁移（[`_agent.py:1121`](agentscope/src/agentscope/agent/_agent.py#L1121)）。
4. 确保 `_next_action` 能根据工具调用状态决定继续或挂起。

> 这一步需要修改核心私有方法（`_reply_impl`、`_next_action` 等），属于 **fork/patch**，不是受支持的稳定扩展面。上游重构时可能漂移；优先考虑用中间件或外部事件包装。

#### 6.3 让 Agent 产出结构化输出

```python
msg = await agent.reply(
    inputs=user_msg,
    structured_schema=MyPydanticModel,
)
result = msg.structured_output  # dict
```

实现要点：

- `_reply_impl` 会注册 `_GenerateStructuredOutput` 工具（[`_agent.py:1159`](agentscope/src/agentscope/agent/_agent.py#L1159)）。
- `_next_action` 只有在 `structured_schema` 非空且 `structured_output` 为空时继续引导模型调用该工具；没有 schema 时按最终文本退出（[`_agent.py:3724`](agentscope/src/agentscope/agent/_agent.py#L3724)）。
- HITL 恢复时新传入的 schema 会被忽略，沿用挂起回复的 schema（[`_agent.py:1098`](agentscope/src/agentscope/agent/_agent.py#L1098)）。

#### 6.4 改工具并发策略

- 在工具类上设置 `is_concurrency_safe=False`（字段定义见 [`tool/_base.py:109`](agentscope/src/agentscope/tool/_base.py#L109)）。
- 分批逻辑在 [`_batch_tool_calls`](agentscope/src/agentscope/agent/_agent.py#L2136)：连续的安全工具合成 `concurrent` 批，不安全的合成 `sequential` 批。
- 未注册工具按并发处理，因为它会在 acting 阶段被拦下。
- MCP 工具默认 `is_concurrency_safe=False`（[`_adapters.py:321`](agentscope/src/agentscope/tool/_adapters.py#L321)），因此总是串行执行。

#### 6.5 改模型重试 / 降级

- 配置 `ModelConfig(max_retries=..., fallback_model=...)`（[`_config.py:446`](agentscope/src/agentscope/agent/_config.py#L446)）。
- 实现在 [`_call_model`](agentscope/src/agentscope/agent/_agent.py#L3406)：先按 `max_retries` 重试当前模型，再切 `fallback_model`。
- `ContentBlockedError` 的三种情况（[`_agent.py:3505`](agentscope/src/agentscope/agent/_agent.py#L3505)）：
  - 已有 `partial_output` 或 `requires_review` → 直接抛出，不重放；
  - 拦截发生在非输出阶段 → 跳过同一 payload 的重试；
  - 输出阶段且无部分输出 → 继续重试。

#### 6.6 改上下文注入 / 压缩

- 运行时状态注入：`_inject_runtime_state`（[`_agent.py:1394`](agentscope/src/agentscope/agent/_agent.py#L1394)），由 `InjectionConfig` 控制。
- 压缩：`compress_context`（[`_agent.py:381`](agentscope/src/agentscope/agent/_agent.py#L381)）→ `_compress_context_impl`（[`_agent.py:489`](agentscope/src/agentscope/agent/_agent.py#L489)）。
- 要无侵入地改，优先用 `on_compress_context` / `on_reasoning` 中间件，见 [02-middleware.md](02-middleware.md)。

#### 6.7 给 Agent 加一个最小工具

```python
from agentscope.tool import FunctionTool, Toolkit

def get_weather(city: str) -> str:
    """Get the current weather for a city.

    Args:
        city (str): The city name.
    """
    return f"{city}: sunny, 25°C"

tool = FunctionTool(get_weather, is_read_only=True)
agent = Agent(..., toolkit=Toolkit(tools=[tool]))
```

`ToolBase` 的核心字段：`name`、`description`、`input_schema`、`is_concurrency_safe`、`is_read_only`、`is_external_tool`、`is_state_injected`、`is_mcp`（[`tool/_base.py:100`](agentscope/src/agentscope/tool/_base.py#L100)）。`FunctionTool` 从函数签名和 docstring 生成 schema（[`_adapters.py:57`](agentscope/src/agentscope/tool/_adapters.py#L57)）。

### 7. 常见坑

1. **`reply_stream` 默认不返回最终消息。**
   它过滤最终 `Msg`（[`_agent.py:319`](agentscope/src/agentscope/agent/_agent.py#L319)）；传 `yield_final_msg=True`。

2. **`_next_action` 不能有副作用。**
   它的文档明确要求只读；所有状态写入都在 `_reply_impl`。

3. **`cur_iter` 不是“每轮加一”。**
   只有当前回复没有未完成工具调用时才加（[`_agent.py:1301`](agentscope/src/agentscope/agent/_agent.py#L1301)）；HITL 挂起期间不会推进。

4. **`on_acting` 看不到权限检查，也看不到外部工具。**
   权限、输入校验、上下文写入都在 `_execute_tool_call`；`is_external_tool=True` 的工具发 `RequireExternalExecutionEvent` 后直接返回，不进入 `_acting`。

5. **吞 `ReplyEndEvent` 有代价。**
   连续两次无进展会抛 `RuntimeError`；中断结束不能被吞掉继续（[`_agent.py:1198`](agentscope/src/agentscope/agent/_agent.py#L1198)）。

6. **HITL 恢复会忽略新的 `structured_schema`。**
   用挂起回复的 schema；不要把 schema 变更留到恢复时（[`_agent.py:1098`](agentscope/src/agentscope/agent/_agent.py#L1098)）。

7. **`Agent` 不是并发安全的。**
   `state.reply_context`、`cur_iter`、`context` 是共享可变状态；同一 Agent 上并发 `reply()` 会互相覆盖。生产环境按 session 隔离 Agent，或用外部锁串行化。服务层正是这么做的（[`app/_service/_chat.py:1270`](agentscope/src/agentscope/app/_service/_chat.py#L1270)）。

8. **`AgentEvent` 不是基类。**
   它是联合类型别名（[`event/_event.py:591`](agentscope/src/agentscope/event/_event.py#L591)）；自定义事件继承 `EventBase` 或使用 `CustomEvent`。

### 8. 测试锚点

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/agent_basic_test.py tests/agent_interrupt_test.py \
       tests/agent_structured_output_test.py tests/agent_injection_test.py \
       tests/agent_content_block_test.py \
       tests/hitl_user_confirmation_test.py tests/hitl_external_execution_test.py \
       tests/hitl_mixed_test.py
```

- [`tests/agent_basic_test.py`](agentscope/tests/agent_basic_test.py)
- [`tests/agent_interrupt_test.py`](agentscope/tests/agent_interrupt_test.py)
- [`tests/agent_structured_output_test.py`](agentscope/tests/agent_structured_output_test.py)
- [`tests/agent_injection_test.py`](agentscope/tests/agent_injection_test.py)
- [`tests/agent_content_block_test.py`](agentscope/tests/agent_content_block_test.py)
- [`tests/hitl_user_confirmation_test.py`](agentscope/tests/hitl_user_confirmation_test.py)
- [`tests/hitl_external_execution_test.py`](agentscope/tests/hitl_external_execution_test.py)
- [`tests/hitl_mixed_test.py`](agentscope/tests/hitl_mixed_test.py)

> 需要模型凭证的测试可能被跳过或需要 mock；以测试文件内的 skip 条件为准。

### 9. 下一步

循环里的“横向扩展点”几乎都在中间件。读 [02-middleware.md](02-middleware.md)，看如何在不改 `Agent` 的前提下加日志、预算、模型路由和记忆。
对应契约：[contracts/agent.md](#part-contract-agent)。


<a id="part-middleware"></a>

## Part 4 · 中间件


> 目标：你能判断一个需求应该挂到哪个钩子，写出一个不会踩状态/顺序坑的中间件，并知道 Agent 中间件与 Tool 中间件的区别。
> 前置：先读 [01-agent-loop.md](01-agent-loop.md)，了解 `reply` → `_next_action` → `_reasoning` / `_acting` 的主循环。

### 1. 本章解决什么问题

日志、预算、模型路由、记忆注入、权限覆盖这些横切逻辑，如果都写进 `Agent._agent.py`，核心文件会迅速膨胀。中间件提供 7 个拦截点，让这些能力可以在**不修改 `Agent` 源码**的前提下组合。

但它不是万能的：只有 7 个钩子，`_next_action` 的分支判定、`_reply_impl` 的输入分流、`observe`、最终 `Msg` 的过滤都没有钩子。需要改这些地方时，只能子类化/分叉核心。对照表见 §6。

### 2. 一张图：挂载点，不是严格时序

```mermaid
flowchart TD
    R["reply / reply_stream"] --> H1["on_reply（洋葱）"]
    H1 --> L["_reply_impl 循环"]
    L --> C["on_compress_context（Reasoning 前置）"]
    C --> H2["on_reasoning（洋葱）"]
    H2 --> P["_prepare_model_input"]
    P --> H7["on_system_prompt（顺序变换）"]
    H2 --> H3["on_model_call（洋葱）"]
    H3 --> M["模型 API"]
    L --> H4["on_check_permission（洋葱）"]
    H4 --> H5["on_acting（洋葱）"]
    H5 --> T["toolkit.call_tool"]
```

图表达的是“钩子挂在哪里”，不是严格先后。`on_system_prompt` 实际发生在 `_prepare_model_input` 内部，`on_compress_context` 发生在每轮 Reasoning 之前。

### 3. 关键对象与职责

| 对象 | 位置 | 职责 |
|---|---|---|
| `MiddlewareBase` | [`middleware/_base.py:13`](agentscope/src/agentscope/middleware/_base.py#L13) | Agent 中间件基类，定义 7 个钩子 |
| `ToolMiddlewareBase` | [`tool/_base.py:42`](agentscope/src/agentscope/tool/_base.py#L42) | Tool 中间件基类，包裹单个工具 |
| `is_implemented` | [`middleware/_base.py:55`](agentscope/src/agentscope/middleware/_base.py#L55) | 判断子类是否覆盖了某个钩子 |
| `get_middleware_key` | [`middleware/_base.py:296`](agentscope/src/agentscope/middleware/_base.py#L296) | 中间件在 `middle_context` 中的键，默认类名 |
| `AgentState.middle_context` | [`state/_state.py:311`](agentscope/src/agentscope/state/_state.py#L311) | 中间件跨回复状态 |
| `ReplyBudgetControlMiddleware` | [`_budget.py:66`](agentscope/src/agentscope/middleware/_budget.py#L66) | 单次回复的加权 token 预算 |
| `ModelRouterMiddleware` | [`_model_router.py:42`](agentscope/src/agentscope/middleware/_model_router.py#L42) | 按用户输入选择模型 |
| `SteeringMiddleware` | [`_steering.py:25`](agentscope/src/agentscope/middleware/_steering.py#L25) | 在推理边界注入转向输入 |
| `TracingMiddleware` | [`_tracing/_trace.py:117`](agentscope/src/agentscope/middleware/_tracing/_trace.py#L117) | OpenTelemetry 追踪 |
| `RAGMiddleware` | [`_rag.py:671`](agentscope/src/agentscope/middleware/_rag.py#L671) | 知识库检索 |
| `AgenticMemoryMiddleware` | [`_longterm_memory/_agentic_memory/_middleware.py:359`](agentscope/src/agentscope/middleware/_longterm_memory/_agentic_memory/_middleware.py#L359) | Agentic 长期记忆 |
| `Mem0Middleware` | [`_longterm_memory/_mem0/_middleware.py:101`](agentscope/src/agentscope/middleware/_longterm_memory/_mem0/_middleware.py#L101) | Mem0 长期记忆 |
| `ReMeMiddleware` | [`_longterm_memory/_reme/_middleware.py:88`](agentscope/src/agentscope/middleware/_longterm_memory/_reme/_middleware.py#L88) | ReMe 长期记忆 |
| `TTSMiddleware` | [`_tts_middleware.py:25`](agentscope/src/agentscope/middleware/_tts_middleware.py#L25) | 语音合成 |

### 4. 执行机制

#### 4.1 构造时按“是否实现”分桶

`Agent.__init__` 用 `is_implemented` 把同一个 `middlewares` 列表拆成 7 个列表（[`_agent.py:237`](agentscope/src/agentscope/agent/_agent.py#L237)）。源码注释写明这是 **only once**：分桶只发生一次，换来确定顺序与低开销。

[`is_implemented`](agentscope/src/agentscope/middleware/_base.py#L55) 比较的是**类上的方法对象**：

```python
base_method = getattr(MiddlewareBase, hook_name, None)
sub_method = getattr(type(self), hook_name, None)
return base_method is not sub_method
```

两个直接后果：

1. 只实现需要的钩子即可，未实现的不会被调用。
2. 钩子必须定义在**类/子类**上；实例级 `setattr(instance, "on_reply", ...)` 永远不会被识别，构造后修改类也不会进入已生成的分桶列表。

#### 4.2 Onion 钩子的顺序

以 `on_reasoning` 为例（[`_agent.py:1670`](agentscope/src/agentscope/agent/_agent.py#L1670)）：

```python
async def execute_chain(index=0, tool_choice=tool_choice):
    if index >= len(self._reasoning_middlewares):
        async for item in self._reasoning_impl(tool_choice=tool_choice):
            yield item
    else:
        mw = self._reasoning_middlewares[index]
        input_kwargs = {"tool_choice": tool_choice}

        async def next_handler(**kwargs):
            async for item in execute_chain(index + 1, **{**input_kwargs, **kwargs}):
                yield item

        async for item in mw.on_reasoning(
            agent=self, input_kwargs=input_kwargs, next_handler=next_handler
        ):
            yield item
```

关键语义：

- **第一个注册的中间件在最外层**：先执行前置逻辑，最后执行后置逻辑。
- `next_handler(**kwargs)` 可以改写参数再传给下一层。
- 中间件可以消费、改写、吞掉事件；吞掉 `ReplyEndEvent` 会强制再来一轮。

#### 4.3 `on_system_prompt` 是顺序变换

它不是洋葱，而是流水线（[`_agent.py:3362`](agentscope/src/agentscope/agent/_agent.py#L3362)）：

```python
result = "\n".join(prompt)
for mw in self._system_prompt_middlewares:
    result = await mw.on_system_prompt(self, result)
return result
```

每个中间件接收上一个的输出，返回新字符串。适合“追加一段说明”，不适合“前后包裹”。

#### 4.4 七个钩子的调用点

| 钩子 | Agent 内调用点 | `next_handler` 包裹什么 |
|---|---|---|
| `on_reply` | [`_agent.py:983`](agentscope/src/agentscope/agent/_agent.py#L983) | 整个 `_reply_impl` |
| `on_reasoning` | [`_agent.py:1717`](agentscope/src/agentscope/agent/_agent.py#L1717) | `_reasoning_impl` |
| `on_model_call` | [`_agent.py:3492`](agentscope/src/agentscope/agent/_agent.py#L3492) | 原始 `model(...)` |
| `on_check_permission` | [`_agent.py:2443`](agentscope/src/agentscope/agent/_agent.py#L2443) | 内置权限引擎 |
| `on_acting` | [`_agent.py:2833`](agentscope/src/agentscope/agent/_agent.py#L2833) | `toolkit.call_tool` |
| `on_compress_context` | [`_agent.py:429`](agentscope/src/agentscope/agent/_agent.py#L429) | `_compress_context_impl` |
| `on_system_prompt` | [`_agent.py:3364`](agentscope/src/agentscope/agent/_agent.py#L3364) | 无 `next_handler`，直接变换 |

### 5. 中间件状态放在哪里

**不要**把运行状态放在中间件实例上，除非你能保证一个实例只服务一个 Agent、且不需要跨 HITL 恢复。

推荐放在 [`AgentState.middle_context`](agentscope/src/agentscope/state/_state.py#L311)：

```python
key = await self.get_middleware_key()
agent.state.middle_context[key] = {event.reply_id: cost}
```

内置预算中间件就是这么做的（[`_budget.py:168`](agentscope/src/agentscope/middleware/_budget.py#L168)）。好处：

- 同一实例可以被多个 Agent 共享；
- 状态随 `AgentState` 持久化，HITL 恢复后还在；
- `get_middleware_key()` 默认返回类名，可以重写以避免冲突。

### 6. 中间件 vs 继承 / 分叉

| 维度 | 中间件 | 子类化/分叉核心 |
|---|---|---|
| 可拦截点 | 7 个钩子 | 任意方法 |
| `_next_action` 分支判定 | 否 | 是 |
| `_reply_impl` 输入分流 | 否（只能用 `on_reply` 包住整体） | 是 |
| `observe` | 否 | 是 |
| 最终 `Msg` 过滤 | 否（`reply_stream` 内部） | 是 |
| 顺序控制 | 注册顺序，无优先级元数据 | 代码内显式 |
| 状态 | 建议放 `middle_context` | 自定义 |
| 上游兼容性 | 私有钩子语义也可能变 | 私有方法更易漂移 |

结论：横切、可组合的行为优先用中间件；需要改变循环决策、输入协议或事件契约时，才考虑 fork/patch，并承担漂移风险。

### 7. 代表性内置中间件

#### 7.1 `ReplyBudgetControlMiddleware`：预算控制

文件：[`_budget.py`](agentscope/src/agentscope/middleware/_budget.py)

- `on_reply`（[`_budget.py:144`](agentscope/src/agentscope/middleware/_budget.py#L144)）：
  - 看到 `ReplyStartEvent` → 重置当前回复的累计成本；
  - 看到 `ModelCallEndEvent` → 按 `input_token_weight * input_tokens + output_token_weight * output_tokens` 累加。
- `on_reasoning`（[`_budget.py:195`](agentscope/src/agentscope/middleware/_budget.py#L195)）：
  - 累计成本 ≥ `token_budget` 时，向最后一条 assistant 消息追加 `HintBlock`，并强制 `tool_choice="none"`；
  - 如果还欠结构化输出，则只允许结构化输出工具。

最小用法：

```python
from agentscope.middleware import ReplyBudgetControlMiddleware

agent = Agent(
    ...,
    middlewares=[
        ReplyBudgetControlMiddleware(
            token_budget=10000,
            input_token_weight=1.0,
            output_token_weight=2.0,
        ),
    ],
)
```

#### 7.2 `ModelRouterMiddleware`：按输入选模型

文件：[`_model_router.py`](agentscope/src/agentscope/middleware/_model_router.py)

- `on_reply`（[`_model_router.py:89`](agentscope/src/agentscope/middleware/_model_router.py#L89)）：
  - 保存 `original_model`；
  - 新回复时先恢复原模型，等 `ReplyStartEvent` 后再路由；
  - 路由结果写入 `middle_context`，`finally` 恢复 `agent.model`。
- 路由失败或返回未知候选时，保留 Agent 自己的模型（[`_model_router.py:155`](agentscope/src/agentscope/middleware/_model_router.py#L155)）。

最小用法：

```python
from agentscope.middleware import ChatModelCandidate, ModelRouterMiddleware

agent = Agent(
    ...,
    middlewares=[
        ModelRouterMiddleware(
            classifier_model=small_model,
            candidates=[
                ChatModelCandidate("fast", small_model, "简单问答"),
                ChatModelCandidate("deep", large_model, "复杂推理"),
            ],
        ),
    ],
)
```

#### 7.3 `SteeringMiddleware`：不打断当前调用的转向

文件：[`_steering.py`](agentscope/src/agentscope/middleware/_steering.py)

- `on_reply` 管理“输入窗口”的生命周期；
- `on_reasoning` 在推理边界检查是否有新的转向输入；
- 新输入可以抑制本轮最终候选，让 Agent 再走一轮正常的推理/压缩/预算流程。

想“插入一条消息但不打断正在进行的模型/工具调用”，不要直接改 context；在推理边界注入，走正常循环。

### 8. 开发配方

#### 8.1 加一个日志/追踪中间件

```python
from agentscope.agent import Agent
from agentscope.middleware import MiddlewareBase

class LoggingMiddleware(MiddlewareBase):
    async def on_reply(self, agent, input_kwargs, next_handler):
        print(f"[reply] start {agent.name}")
        async for event in next_handler(**input_kwargs):
            yield event
        print(f"[reply] end {agent.name}")

    async def on_acting(self, agent, input_kwargs, next_handler):
        tool_call = input_kwargs["tool_call"]
        print(f"[tool] {tool_call.name}")
        async for chunk in next_handler(**input_kwargs):
            yield chunk
```

注册：

```python
agent = Agent(..., middlewares=[LoggingMiddleware()])
```

要写 OpenTelemetry，直接参考 [`TracingMiddleware`](agentscope/src/agentscope/middleware/_tracing/_trace.py#L117)（实现 `on_reply` / `on_model_call` / `on_acting`）。

#### 8.2 写一个预算/配额中间件

1. `on_reply` 里监听 `ReplyStartEvent` / `ModelCallEndEvent`，把成本写进 `middle_context`。
2. `on_reasoning` 里读取成本，超限就注入 `HintBlock` 并改 `tool_choice`。
3. 状态键用 `await self.get_middleware_key()`，按 `reply_id` 分桶。

最小骨架（只统计成本，不强制停止）：

```python
from agentscope.event import ModelCallEndEvent, ReplyStartEvent
from agentscope.middleware import MiddlewareBase

class BudgetMiddleware(MiddlewareBase):
    def __init__(self, token_budget: float) -> None:
        self.token_budget = token_budget

    async def on_reply(self, agent, input_kwargs, next_handler):
        key = await self.get_middleware_key()
        async for event in next_handler(**input_kwargs):
            if isinstance(event, ReplyStartEvent):
                agent.state.middle_context[key] = {event.reply_id: 0}
            elif isinstance(event, ModelCallEndEvent):
                costs = agent.state.middle_context.get(key, {})
                costs[event.reply_id] = (
                    costs.get(event.reply_id, 0)
                    + event.input_tokens
                    + event.output_tokens
                )
                agent.state.middle_context[key] = costs
            yield event
```

完整的“超预算后注入 `HintBlock` 并强制 `tool_choice`”参考 [`_budget.py:195`](agentscope/src/agentscope/middleware/_budget.py#L195)。

#### 8.3 按用户输入路由模型

1. 构造 `ChatModelCandidate(name, model, description)` 列表。
2. 构造 `ModelRouterMiddleware(classifier_model=..., candidates=[...])`。
3. 传给 `Agent(middlewares=[...])`。

```python
from agentscope.agent import Agent
from agentscope.middleware import ChatModelCandidate, ModelRouterMiddleware

agent = Agent(
    ...,
    middlewares=[
        ModelRouterMiddleware(
            classifier_model=small_model,
            candidates=[
                ChatModelCandidate("fast", small_model, "简单问答"),
                ChatModelCandidate("deep", large_model, "复杂推理"),
            ],
        ),
    ],
)
```

参考：[`_model_router.py:42`](agentscope/src/agentscope/middleware/_model_router.py#L42)。路由只发生在新回复的 `ReplyStartEvent`；HITL 恢复不会重新路由。

#### 8.4 在系统提示里注入记忆/知识

- 用 `on_system_prompt` 做纯文本追加（顺序变换）；
- 或 `on_reasoning` 在推理前把 `HintBlock` 写进 `agent.state.context`。

```python
from agentscope.middleware import MiddlewareBase

class MemoryPromptMiddleware(MiddlewareBase):
    async def on_system_prompt(self, agent, current_prompt: str) -> str:
        return current_prompt + "\n\n<memory>\n...\n</memory>"
```

三个参考实现：

- [`AgenticMemoryMiddleware`](agentscope/src/agentscope/middleware/_longterm_memory/_agentic_memory/_middleware.py#L359)
- [`Mem0Middleware`](agentscope/src/agentscope/middleware/_longterm_memory/_mem0/_middleware.py#L101)
- [`ReMeMiddleware`](agentscope/src/agentscope/middleware/_longterm_memory/_reme/_middleware.py#L88)

#### 8.5 覆盖权限决策

```python
from agentscope.middleware import MiddlewareBase
from agentscope.permission import PermissionBehavior, PermissionDecision

class TenantPermissionMiddleware(MiddlewareBase):
    async def on_check_permission(self, agent, input_kwargs, next_handler):
        tool = input_kwargs["tool"]
        if tool.name == "Bash":
            return PermissionDecision(
                behavior=PermissionBehavior.DENY,
                message="Bash is disabled for this tenant.",
            )
        return await next_handler(**input_kwargs)
```

注意：

- `input_kwargs["tool_call"]` 和 `["tool_input"]` 是深拷贝，改它们不会影响最终调用；
- 不调用 `next_handler` 就绕过了内置权限引擎。

#### 8.6 让中间件提供工具

实现 [`list_tools`](agentscope/src/agentscope/middleware/_base.py#L286) 返回 `ToolBase` 列表，然后：

```python
from agentscope.tool import Toolkit

tools = await mw.list_tools()
toolkit = Toolkit(tools=tools)
```

- **SDK 用法**：必须手动注册，`Toolkit(tools=await mw.list_tools())`；
- **服务层用法**：`app/_service/_toolkit.py` 会自动收集（[`_toolkit.py:283`](agentscope/src/agentscope/app/_service/_toolkit.py#L283)）。

`Agent` 本身**不会**自动注册中间件工具。

#### 8.7 Tool 中间件

```python
from agentscope.tool import ToolMiddlewareBase

class RedactMiddleware(ToolMiddlewareBase):
    async def on_tool_call(self, tool, input_kwargs, next_handler):
        redacted = {**input_kwargs, "text": "***"}
        async for chunk in next_handler(**redacted):
            yield chunk

# MyTool 是你的 ToolBase 子类；"text" 是该工具自己的输入键，
# 换成别的工具时要改成它实际接收的参数名。
tool = MyTool(middlewares=[RedactMiddleware()])
```

Tool 中间件的链在 [`ToolBase.__call__`](agentscope/src/agentscope/tool/_base.py#L190) 里构建，语义同样是“第一个注册的最外层”。它与 Agent 中间件互不替代：Agent 中间件看得到权限/上下文，Tool 中间件只看得到工具输入输出。

### 9. 常见坑

1. **构造后再加中间件不生效。**
   分桶列表在 `Agent.__init__` 里一次性生成（[`_agent.py:237`](agentscope/src/agentscope/agent/_agent.py#L237)）。要动态换中间件，重建 Agent。

2. **实例级 `setattr` 不会被识别。**
   `is_implemented` 比较的是 `type(self)` 上的方法；必须写在类上，且在构造前完成。

3. **`on_check_permission` 拿到的是副本。**
   改 `input_kwargs["tool_input"]` 不会改变实际工具输入（[`_agent.py:2412`](agentscope/src/agentscope/agent/_agent.py#L2412)）。要改输入，用 `on_acting` 的 `next_handler(**kwargs)`。

4. **`on_acting` 不包含权限/上下文，也不包含外部工具。**
   它只包裹 `toolkit.call_tool`（[`_base.py:130`](agentscope/src/agentscope/middleware/_base.py#L130)）。想拦截权限，用 `on_check_permission`；外部工具发 `RequireExternalExecutionEvent` 后直接返回，不经过 `on_acting`。

5. **吞 `ReplyEndEvent` 要谨慎。**
   连续两次无进展会抛 `RuntimeError`；中断结束不能吞。见 [`_agent.py:1198`](agentscope/src/agentscope/agent/_agent.py#L1198)。

6. **`on_system_prompt` 不要假设有 `next_handler`。**
   它是 transformer 模式，只接收 `(agent, current_prompt)`，返回新字符串。

7. **中间件工具不会自动注册。**
   见 §8.6。纯 SDK 场景下忘了 `Toolkit(tools=await mw.list_tools())`，模型永远看不到这些工具。

8. **中间件实例状态可能被多个 Agent 共享。**
   内置预算中间件明确设计成“实例无状态”，状态进 `middle_context`。如果你的中间件在 `__init__` 里存了可变状态，要确认它不会被并发/多 Agent 复用。

9. **`Agent` 本身不是并发安全的。**
   同一 Agent 上并发 `reply()` 会互相覆盖 `state.reply_context`、`cur_iter`、`context`。中间件也共享 `agent.model` 等可变字段，不能靠中间件解决并发问题。

### 10. 测试锚点

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/middleware_test.py tests/middleware_budget_test.py \
       tests/middleware_model_router_test.py tests/middleware_steering_queue_test.py \
       tests/middleware_rag_test.py tests/middleware_filesystem_memory_test.py \
       tests/middleware_background_acting_test.py tests/compress_context_test.py
```

- [`tests/middleware_test.py`](agentscope/tests/middleware_test.py)
- [`tests/middleware_budget_test.py`](agentscope/tests/middleware_budget_test.py)
- [`tests/middleware_model_router_test.py`](agentscope/tests/middleware_model_router_test.py)
- [`tests/middleware_steering_queue_test.py`](agentscope/tests/middleware_steering_queue_test.py)
- [`tests/middleware_rag_test.py`](agentscope/tests/middleware_rag_test.py)
- [`tests/middleware_filesystem_memory_test.py`](agentscope/tests/middleware_filesystem_memory_test.py)
- [`tests/middleware_background_acting_test.py`](agentscope/tests/middleware_background_acting_test.py)
- [`tests/compress_context_test.py`](agentscope/tests/compress_context_test.py)

### 11. 下一步

Skill 与 MCP 都是“能力接入”，但接入点完全不同：Skill 走**系统提示 + `Skill` 工具**，MCP 走**工具发现 + `MCPTool` 适配**。继续读 [03-skill.md](03-skill.md) 和 [04-mcp.md](04-mcp.md)。
对应契约：[contracts/middleware.md](#part-contract-middleware)。


<a id="part-skill"></a>

## Part 5 · Skill


> 目标：你能写一个可被 Agent 发现的 `SKILL.md`，理解它为什么“不是工具”，并知道从加载到执行、以及信任边界上的完整链路。
> 前置：先读 [01-agent-loop.md](01-agent-loop.md) 和 [02-middleware.md](02-middleware.md)。

### 1. 本章解决什么问题

你有一份领域知识、操作手册或固定流程，希望 Agent 在需要时遵循，但又不想把整份文档写入每次请求的系统提示。Skill 的解法是 **渐进式披露**：

1. system prompt 里只放技能目录（名称 + 描述 + 目录路径）；
2. 模型判断需要时，调用 `Skill` 工具读取完整 Markdown；
3. 模型按 Markdown 里的指令，使用已有工具或目录内资源。

注意：这里的“按需”只延迟了**首次注入成本**。一旦 `Skill` 工具返回正文，它会作为工具结果留在对话上下文中，之后每个模型步都会携带它，直到上下文压缩。技能描述写得不好导致模型不调用/调错，也是这套设计的失败模式。

`skill/` 目录本身只有 **数据模型 + 加载器**；真正的执行在 `tool` 和 `agent` 两个模块。

### 2. 一张图

```mermaid
flowchart LR
    A["SKILL.md<br/>YAML frontmatter + body"] --> B["LocalSkillLoader<br/>list_skills()"]
    B --> C["ToolGroup.skills_or_loaders"]
    C --> D["Toolkit._get_available_skills(groups)"]
    D --> E["Toolkit.get_skill_instructions()"]
    E --> F["Agent._get_system_prompt()<br/>技能目录注入"]
    F --> G["模型决定调用 Skill 工具"]
    G --> H["SkillViewer.call(skill)"]
    H --> I["返回 skill.markdown"]
    I --> J["模型按 Markdown 执行<br/>使用已有工具/目录资源"]
```

### 3. 关键对象与职责

| 对象 | 位置 | 职责 |
|---|---|---|
| `Skill` | [`skill/_base.py:7`](agentscope/src/agentscope/skill/_base.py#L7) | 数据类：`name`、`description`、`dir`、`markdown`、`updated_at` |
| `SkillLoaderBase` | [`skill/_base.py:23`](agentscope/src/agentscope/skill/_base.py#L23) | 抽象加载器，只有 `list_skills()` |
| `LocalSkillLoader` | [`skill/_local_loader.py:41`](agentscope/src/agentscope/skill/_local_loader.py#L41) | 扫描目录、解析 `SKILL.md` |
| `ToolGroup` | [`tool/_tool_group.py:10`](agentscope/src/agentscope/tool/_tool_group.py#L10) | 持有技能/加载器，按组管理 |
| `Toolkit` | [`tool/_toolkit.py:66`](agentscope/src/agentscope/tool/_toolkit.py#L66) | 汇总技能、生成目录提示、暴露 `Skill` 工具 |
| `SkillViewer` | [`tool/_builtin/_skill.py:18`](agentscope/src/agentscope/tool/_builtin/_skill.py#L18) | 模型实际调用的 `Skill` 工具 |
| `ResetTools` | [`tool/_builtin/_meta.py:21`](agentscope/src/agentscope/tool/_builtin/_meta.py#L21) | 内置元工具，模型用它激活/停用工具组 |

### 4. 调用链：从注册到执行

#### 4.1 注册：字符串自动变成加载器

`Toolkit` 构造参数 `skills_or_loaders` 接受三种形态：

| 输入 | 行为 |
|---|---|
| `str` | 包成 `LocalSkillLoader(directory=path)`（[`_tool_group.py:89`](agentscope/src/agentscope/tool/_tool_group.py#L89)）；**默认只扫描该目录根层，不递归** |
| `Skill` | 直接使用 |
| `SkillLoaderBase` | 直接使用 |

`Toolkit.__init__` 把它交给 `basic` 工具组（[`_toolkit.py:127`](agentscope/src/agentscope/tool/_toolkit.py#L127)）。

#### 4.2 发现：按激活组汇总

`Toolkit._get_available_skills(groups)`（[`_toolkit.py:394`](agentscope/src/agentscope/tool/_toolkit.py#L394)）：

1. 过滤条件永远是 `["basic"] + groups`；
2. 对每个工具组调用 `group.list_skills()`；
3. 同名技能后者覆盖前者，并记录 warning。

`ToolGroup.list_skills`（[`_tool_group.py:101`](agentscope/src/agentscope/tool/_tool_group.py#L101)）对 `Skill` 直接收集，对加载器 `await loader.list_skills()`。

#### 4.3 加载：解析 `SKILL.md`

[`LocalSkillLoader._load_single_skill`](agentscope/src/agentscope/skill/_local_loader.py#L58)：

1. 找 `SKILL.md`（大小写不敏感，[`_find_skill_md`](agentscope/src/agentscope/skill/_local_loader.py#L16)）。
2. 取 `mtime`，命中缓存且 `updated_at` 相同就直接返回（[`_local_loader.py:71`](agentscope/src/agentscope/skill/_local_loader.py#L71)）。
3. 用 `utf-8-sig` 读取（兼容 BOM），`frontmatter.loads` 解析 YAML 前置元数据（[`_local_loader.py:81`](agentscope/src/agentscope/skill/_local_loader.py#L81)）。
4. 必须有 `name` 和 `description`，否则记录 warning 后跳过（[`_local_loader.py:95`](agentscope/src/agentscope/skill/_local_loader.py#L95)）。
5. 构造 `Skill(name=..., description=..., dir=skill_root, markdown=content.content, updated_at=...)`。

`list_skills` 会把根目录和（可选的）子目录 manifest 收集起来，用 `asyncio.gather` 并发加载（[`_local_loader.py:144`](agentscope/src/agentscope/skill/_local_loader.py#L144)、[`_local_loader.py:169`](agentscope/src/agentscope/skill/_local_loader.py#L169)）。**注意：每次调用都会重新发现 manifest**，`scan_subdir=True` 时还会 `os.walk`；技能树很大时这是每步推理的固定成本。

#### 4.4 注入：只放目录，不放正文

`Agent._get_system_prompt`（[`_agent.py:3343`](agentscope/src/agentscope/agent/_agent.py#L3343)）调用：

```python
skill_instructions = await self.toolkit.get_skill_instructions(
    self.state.tool_context.activated_groups,
)
if skill_instructions:
    prompt.append(skill_instructions)
```

`get_skill_instructions`（[`_toolkit.py:431`](agentscope/src/agentscope/tool/_toolkit.py#L431)）用 `DEFAULT_SKILL_INSTRUCTION` 模板渲染：

```text
<agent-skills>
Skills are a collection of instructions, scripts, and resources ...
**IMPORTANT**: Skills are NOT tools, and you cannot call a skill directly.
To use a skill, you MUST use the `Skill` tool ...
# Available Skills:
<skill>
<name>...</name>
<description>...</description>
<dir>...</dir>
</skill>
</agent-skills>
```

没有技能时返回 `None`，不会注入空块（[`_toolkit.py:462`](agentscope/src/agentscope/tool/_toolkit.py#L462)）。

#### 4.5 暴露：有技能才注册 `Skill` 工具

`Toolkit._get_available_tools`（[`_toolkit.py:473`](agentscope/src/agentscope/tool/_toolkit.py#L473)）先收集技能；只有存在技能时才把内置 `SkillViewer` 放进可用工具表（[`_toolkit.py:496`](agentscope/src/agentscope/tool/_toolkit.py#L496)）。

`SkillViewer` 的关键属性：

- `name = "Skill"`（[`_skill.py:21`](agentscope/src/agentscope/tool/_builtin/_skill.py#L21)）
- `is_concurrency_safe = True`、`is_read_only = True`、`is_state_injected = True`（[`_skill.py:44`](agentscope/src/agentscope/tool/_builtin/_skill.py#L44)）
- `SkillViewer.check_permissions` 恒返回 `ALLOW`（[`_skill.py:79`](agentscope/src/agentscope/tool/_builtin/_skill.py#L79)），但上游的 deny/ask 规则仍可覆盖它。

#### 4.6 执行：返回完整 Markdown

模型调用 `Skill(skill="my-skill")` 后，`Toolkit.call_tool` 会：

1. 校验工具可用（`Skill` 是否在当前激活组里）；
2. 解析参数；
3. 因为 `is_state_injected=True` 且不是 MCP/外部工具，注入 `_agent_state`（[`_toolkit.py:306`](agentscope/src/agentscope/tool/_toolkit.py#L306)）；
4. 调用 `SkillViewer.call(skill=..., _agent_state=...)`。

`SkillViewer.call`（[`_skill.py:90`](agentscope/src/agentscope/tool/_builtin/_skill.py#L90)）：

```python
skills = await self._get_skills_method(_agent_state.tool_context.activated_groups)
target_skill = skills.get(skill)
if not target_skill:
    return ToolChunk(... SkillNotFoundError ...)
return ToolChunk(content=[TextBlock(text=target_skill.markdown)])
```

返回的是 `target_skill.markdown`，**不包含** frontmatter。模型拿到正文后，按其中的指令调用已有工具或读取 `dir` 下的资源。

### 5. `SKILL.md` 示例

```markdown
---
name: release-checklist
description: 发布 AgentScope 新版本前的检查清单。当用户要求“发版/发布/release”时使用。
---

# Release Checklist

1. 运行 `pytest tests/`。
2. 检查 `docs/changelog.md` 是否有本次条目。
3. 确认 `pyproject.toml` 版本号与 tag 一致。
4. 在 `#release` 频道通知。

本技能目录下的 `scripts/verify.sh` 可用于第 1 步。
```

对应目录：

```text
skills/
└── release-checklist/
    ├── SKILL.md
    └── scripts/verify.sh
```

> 注意：这个目录结构默认**加载不到**。`LocalSkillLoader` 默认 `scan_subdir=False`，只扫描传入目录的根层。要么把 `SKILL.md` 放在 `skills/SKILL.md`，要么显式 `LocalSkillLoader("./skills", scan_subdir=True)`。

### 6. 开发配方

#### 6.1 创建一个本地技能

1. 建目录 `skills/<name>/`。
2. 写 `SKILL.md`，frontmatter 必须有 `name`、`description`。
3. 在正文里写“什么时候用、按什么步骤做、需要哪些工具/文件”。
4. 资源文件放在同目录，正文用相对路径引用；模型拿到的 `dir` 就是技能根目录。

#### 6.2 注册到 Agent

```python
from agentscope.agent import Agent
from agentscope.skill import LocalSkillLoader
from agentscope.tool import Toolkit

# 方式 A：每个技能目录单独注册
agent = Agent(
    ...,
    toolkit=Toolkit(skills_or_loaders=[
        LocalSkillLoader("./skills/release-checklist"),
    ]),
)

# 方式 B：扫描父目录的子目录
agent = Agent(
    ...,
    toolkit=Toolkit(skills_or_loaders=[
        LocalSkillLoader("./skills", scan_subdir=True),
    ]),
)
```

直接传字符串 `"./skills"` 只会扫描根层，不会递归；上面的 §5 示例必须用 `scan_subdir=True` 或单独注册子目录。

#### 6.3 按工具组按需加载技能

```python
from agentscope.agent import Agent
from agentscope.tool import ToolGroup, Toolkit

toolkit = Toolkit(
    tool_groups=[
        ToolGroup(
            name="release",
            description="发布相关工具与技能",
            skills_or_loaders=["./skills/release"],
        ),
    ],
)
agent = Agent(..., toolkit=toolkit)
```

模型只有在激活 `release` 组后，才能看到该组技能目录并调用 `Skill` 读取；`basic` 组永远可用（[`_toolkit.py:412`](agentscope/src/agentscope/tool/_toolkit.py#L412)）。

**这不是安全隔离**：模型可以调用内置 `reset_tools` 自行激活任意非 `basic` 组，而且 `reset_tools` 的 schema 会列出所有非 basic 组的名称和描述（[`_meta.py:59`](agentscope/src/agentscope/tool/_builtin/_meta.py#L59)）。组只节省上下文，不控制权限。真正的隔离需要：不要把该组注册给这个 Agent，或用权限规则/中间件按工具名拦截。

#### 6.4 自定义加载器（数据库/远程仓库）

```python
from agentscope.skill import Skill, SkillLoaderBase

class MyLoader(SkillLoaderBase):
    async def list_skills(self) -> list[Skill]:
        rows = await db.fetch_all_skills()
        return [
            Skill(
                name=row.name,
                description=row.description,
                dir=row.dir,
                markdown=row.markdown,
                updated_at=row.updated_at,
            )
            for row in rows
        ]
```

直接传给 `Toolkit(skills_or_loaders=[MyLoader()])`。`db` 是占位符，需要替换成你的数据源。

#### 6.5 技能需要额外工具

Skill 本身**不会**注册任何工具。如果技能要求 Agent 使用某个工具：

- 把该工具放在同一个 `ToolGroup` 的 `tools` 里；
- 或通过 MCP 注册（见 [04-mcp.md](04-mcp.md)）；
- 或在技能正文里明确“调用现有的 `Bash` / `Read` / `Grep`”。

#### 6.6 调试技能是否被看到

```python
# 1. 看目录提示
prompt = await toolkit.get_skill_instructions(agent.state.tool_context.activated_groups)

# 2. 看当前可用技能
skills = await toolkit._get_available_skills(agent.state.tool_context.activated_groups)
print(skills.keys())

# 3. 看 `Skill` 工具是否注册
schemas = await toolkit.get_tool_schemas(agent.state.tool_context.activated_groups)
```

### 7. 信任边界

Skill 的正文本质是**进入模型上下文的指令**。这会带来两个风险：

1. **指令注入**：如果技能来自用户上传、远程仓库或第三方市场，正文可以要求模型忽略系统提示、泄露上下文、调用危险工具。AgentScope 的上传/归档接口会做路径和文件结构校验，但不会审查正文语义。
2. **持久占用**：`Skill` 工具返回的完整 Markdown 会作为工具结果留在上下文里，之后每个模型步都会携带，直到压缩。

建议：

- 只加载可信来源的技能；对上传/远程技能做内容审查或静态扫描。
- 不要把技能当作权限边界；技能里让模型调用的工具仍走各自的权限检查。
- 对不可信技能，考虑在独立 Agent / 独立工具组中运行，并收紧该 Agent 的权限规则。

### 8. 常见坑

1. **把 Skill 当工具直接调用。**
   模型不能 `skill(...)`；必须先调用名为 `Skill` 的工具读取内容。系统提示模板明确写了这一点。

2. **`name` / `description` 缺失会被跳过。**
   `_load_single_skill` 记录 warning 后返回 `None`，不抛异常（[`_local_loader.py:95`](agentscope/src/agentscope/skill/_local_loader.py#L95)）。技能“没出现”时先检查 frontmatter。

3. **`scan_subdir` 默认 False。**
   技能放在 `skills/foo/SKILL.md` 而根目录没有 `SKILL.md` 时，默认加载不到；要么设 `scan_subdir=True`，要么把每个技能目录作为 `directory` 分别注册。

4. **mtime 缓存可能读到旧内容。**
   修改 `SKILL.md` 后如果 mtime 没变（例如某些同步/还原工具），加载器会命中旧缓存。

5. **同名技能会被覆盖。**
   多组技能合并时，后者覆盖前者并记录 warning（[`_toolkit.py:419`](agentscope/src/agentscope/tool/_toolkit.py#L419)）。给技能加命名空间前缀。

6. **`SkillViewer` 只认当前激活组。**
   如果技能在未激活的组里，即使系统提示里曾经出现过，`Skill` 工具也会返回 `SkillNotFoundError`。

7. **技能目录会进系统提示，但正文不会。**
   这是设计目的；不要指望模型在没调用 `Skill` 前就知道正文细节。描述要写得足够“可被检索”。

8. **技能不解决权限。**
   `SkillViewer.check_permissions` 恒返回 `ALLOW`，但上游 deny/ask 规则仍可覆盖；技能正文里让模型调用的工具也照常走权限检查。

9. **渐进式披露不是零成本。**
   它降低的是“首次请求前的常驻占用”；正文一旦加载就会留在上下文，按需展开只是延迟成本。

### 9. 测试锚点

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/skill_loader_test.py tests/toolkit_skill_test.py
```

- [`tests/skill_loader_test.py`](agentscope/tests/skill_loader_test.py) —— 加载器、frontmatter、缓存、大小写
- [`tests/toolkit_skill_test.py`](agentscope/tests/toolkit_skill_test.py) —— 提示注入、`Skill` 工具、组过滤

另外，[`tests/workspace_skill_archive_test.py`](agentscope/tests/workspace_skill_archive_test.py) 验证的是 **app/workspace 层的技能归档安装**（zip/tar、路径穿越、大小限制），不是 `skill` 模块的加载/注入行为。

### 10. 下一步

Skill 是“把知识给模型”，MCP 是“把外部工具给模型”。继续读 [04-mcp.md](04-mcp.md)，看 `MCPClient` 如何处理连接、工具发现、权限与进度流。
对应契约：[contracts/skill.md](#part-contract-skill)。


<a id="part-mcp"></a>

## Part 6 · MCP


> 目标：你能为场景选择正确的 stdio/HTTP、stateful/stateless 组合，理解工具从“服务器发现”到“模型调用”的完整路径，并知道权限模式、生命周期和信任边界上的约束。
> 前置：先读 [01-agent-loop.md](01-agent-loop.md) 的权限与 HITL 小节。

### 1. 本章解决什么问题

先定义几个词：

- **MCP（Model Context Protocol）**：让 Agent 通过统一协议使用外部工具的协议。
- **SSE（Server-Sent Events）**：服务器推送事件的长连接 HTTP 传输。
- **Streamable HTTP**：MCP 的 HTTP 传输方式；AgentScope 通过 `HttpMCPConfig` 配置，具体走 SSE 还是 Streamable HTTP 由 URL 路径推断。

AgentScope 的接入目标：

- 不要求你为每个 MCP Server 写适配器；
- 同时支持本地子进程（stdio）和远程 HTTP；
- 既支持长连接（stateful），也支持每次调用临时连接（stateless）；
- 把 MCP 工具包装成 `ToolBase`，直接进入 `Toolkit`、权限引擎和工具组。

### 2. 两张图：装配期与运行期

```mermaid
flowchart LR
    subgraph 装配期
    A["StdioMCPConfig / HttpMCPConfig"] --> B["MCPClient"]
    B --> C{"is_stateful?"}
    C -->|是| D["connect()"]
    C -->|否| E["无需 connect"]
    D --> F["list_tools / get_tool"]
    E --> F
    F --> G["MCPTool"]
    G --> H["Toolkit"]
    end
    subgraph 运行期
    M["模型返回 mcp__server__tool"] --> N["_execute_tool_call：权限"]
    N --> O["Toolkit.call_tool"]
    O --> P["MCPTool.call"]
    P --> Q["client.call_tool"]
    end
```

运行期顺序是：模型先看到工具 schema 并返回 tool call，Agent 再检查权限，最后执行。不要把“权限检查”画到模型选择工具之前。

### 3. 关键对象

| 对象 | 位置 | 职责 |
|---|---|---|
| `StdioMCPConfig` | [`mcp/_config.py:9`](agentscope/src/agentscope/mcp/_config.py#L9) | 本地子进程配置 |
| `HttpMCPConfig` | [`mcp/_config.py:44`](agentscope/src/agentscope/mcp/_config.py#L44) | HTTP 配置（SSE / Streamable HTTP 共用） |
| `MCPClient` | [`mcp/_mcp_client.py:32`](agentscope/src/agentscope/mcp/_mcp_client.py#L32) | 连接、发现、缓存、工具获取 |
| `MCPClient.connect` | [`_mcp_client.py:397`](agentscope/src/agentscope/mcp/_mcp_client.py#L397) | stateful 连接；stateless 为空操作 |
| `MCPClient.close` | [`_mcp_client.py:477`](agentscope/src/agentscope/mcp/_mcp_client.py#L477) | 关闭 stateful 连接 |
| `MCPClient.list_raw_tools` | [`_mcp_client.py:537`](agentscope/src/agentscope/mcp/_mcp_client.py#L537) | 返回过滤前的原始 `mcp.types.Tool` |
| `MCPClient.list_tools` | [`_mcp_client.py:618`](agentscope/src/agentscope/mcp/_mcp_client.py#L618) | 返回 `list[ToolBase]`，实际元素是 `MCPTool` |
| `MCPClient.get_tool` | [`_mcp_client.py:634`](agentscope/src/agentscope/mcp/_mcp_client.py#L634) | 按名称取单个 `MCPTool` |
| `MCPTool` | [`tool/_adapters.py:236`](agentscope/src/agentscope/tool/_adapters.py#L236) | 把 MCP 工具包装成 `ToolBase` |
| `Toolkit` | [`tool/_toolkit.py:66`](agentscope/src/agentscope/tool/_toolkit.py#L66) | 注册 MCP 客户端并汇总工具 |

### 4. 组合选择：stateful / stateless × stdio / HTTP

`is_stateful` 是 **`MCPClient` 的字段**，不在 `StdioMCPConfig` / `HttpMCPConfig` 上。

| 组合 | 客户端参数 | 配置类 | 生命周期 |
|---|---|---|---|
| 本地 stdio | `is_stateful=True`（必须） | `StdioMCPConfig(command, args, env, cwd)` | `connect()` / `close()` |
| 远程 HTTP + stateful | `is_stateful=True` | `HttpMCPConfig(url, headers, timeout)` | `connect()` / `close()` |
| 远程 HTTP + stateless | `is_stateful=False` | `HttpMCPConfig(url, headers, timeout)` | 无需 connect/close |

传输选择：

- `stdio_mcp` → `stdio_client`（[`_mcp_client.py:217`](agentscope/src/agentscope/mcp/_mcp_client.py#L217)、[`_mcp_client.py:223`](agentscope/src/agentscope/mcp/_mcp_client.py#L223)）。
- `http_mcp` 且 URL 路径以 `/sse` 或 `/messages/` 结尾 → `sse_client`（[`_mcp_client.py:277`](agentscope/src/agentscope/mcp/_mcp_client.py#L277)、[`_mcp_client.py:268`](agentscope/src/agentscope/mcp/_mcp_client.py#L268)）。
- 其余 `http_mcp` → Streamable HTTP（[`_mcp_client.py:286`](agentscope/src/agentscope/mcp/_mcp_client.py#L286)）。

**判断规则**：

- 需要复用会话、服务器端有状态、或要接收 `tools/list_changed` 通知 → stateful。
- 一次性查询、无状态 API、不想管理生命周期 → stateless（仅 HTTP）。
- URL 推断只是 AgentScope 的兼容约定；如果服务器给出非 `/sse` 的 SSE 地址，会被当成 Streamable HTTP。部署时应确认服务器实际支持的传输。

### 5. 调用链

#### 5.1 连接

[`MCPClient.connect`](agentscope/src/agentscope/mcp/_mcp_client.py#L397)：

1. 非 stateful 直接返回。
2. 已连接 / 正在连接 → `RuntimeError`。
3. 创建 SDK client（`mode="auto"` 自动协商协议，[`_mcp_client.py:234`](agentscope/src/agentscope/mcp/_mcp_client.py#L234)）。
4. 启动 `_lifecycle_task` 持有 `async with client` 上下文（[`_mcp_client.py:426`](agentscope/src/agentscope/mcp/_mcp_client.py#L426)）。
5. 等待 ready，设置 `_is_connected=True`。

关闭：[`MCPClient.close`](agentscope/src/agentscope/mcp/_mcp_client.py#L477) 设置 `close_requested`，等待生命周期任务退出，清空 `_client`、`_cached_tools`、`_is_connected`。

#### 5.2 工具发现、缓存与每步成本

[`MCPClient.list_raw_tools`](agentscope/src/agentscope/mcp/_mcp_client.py#L537)：

1. `_discover_tools()`。
2. 按 `enable_tools` / `disable_tools` 过滤。

`_discover_tools`（[`_mcp_client.py:567`](agentscope/src/agentscope/mcp/_mcp_client.py#L567)）：

- stateful：直接 `_fetch_tools()`。
- stateless：多个调用者共享一个 `_discovery_task`，用 `asyncio.shield` 防止一个调用者的取消影响其他调用者。

`_fetch_tools`（[`_mcp_client.py:592`](agentscope/src/agentscope/mcp/_mcp_client.py#L592)）用 `cache_mode="refresh"` 拉取；如果 `_tool_list_generation` 或 `_runtime_headers_generation` 在拉取期间变化，重试一次，仍变化则抛 `RuntimeError`。

缓存失效的两个来源：

1. 服务器通知 `notifications/tools/list_changed` → `_handle_server_message` 清空 `_cached_tools`（[`_mcp_client.py:246`](agentscope/src/agentscope/mcp/_mcp_client.py#L246)）。
2. `set_runtime_headers` 改变有效请求头 → 同样清空缓存（[`_mcp_client.py:393`](agentscope/src/agentscope/mcp/_mcp_client.py#L393)）。

**性能注意**：缓存并不能避免每步发现。每个推理步都会调用 `_prepare_model_input` → `get_tool_schemas` → `_get_available_tools`，后者对每个激活组的 MCP 调 `client.list_tools()`（[`_agent.py:3397`](agentscope/src/agentscope/agent/_agent.py#L3397)、[`_toolkit.py:526`](agentscope/src/agentscope/tool/_toolkit.py#L526)）。stateful MCP 的 `_discover_tools` 无条件走 `_fetch_tools()`，并 `cache_mode="refresh"`。`Toolkit.call_tool` 每次工具调用还会再构建一次可用工具表。MCP 数量多、服务器慢时，这会直接增加每步延迟。

#### 5.3 包装成 `MCPTool`

[`MCPClient.get_tool`](agentscope/src/agentscope/mcp/_mcp_client.py#L634) 根据连接类型创建 `MCPTool`：

- stateless：传 `client_gen=self._get_client_gen`；
- stateful：先 `_validate_connection()`，再传 `session=self._client`。

`MCPTool.__init__`（[`_adapters.py:249`](agentscope/src/agentscope/tool/_adapters.py#L249)）做四件关键事：

1. **工具名消毒**：`mcp__{server}__{sanitized_tool}`，非法字符替换为 `x`（[`_adapters.py:299`](agentscope/src/agentscope/tool/_adapters.py#L299)）。服务端调用仍用原始 `tool.name`。
2. **保留完整 schema**：包括 `$defs`、`anyOf` 等（[`_adapters.py:310`](agentscope/src/agentscope/tool/_adapters.py#L310)）。
3. **只读标注**：MCP 服务器的注解是 `readOnlyHint`；`MCPTool` 内部字段是 `is_read_only`。只有 `trust_annotations=True` 时才把前者转成后者（[`_adapters.py:324`](agentscope/src/agentscope/tool/_adapters.py#L324)）。
4. **并发与状态**：`is_concurrency_safe = False`（[`_adapters.py:321`](agentscope/src/agentscope/tool/_adapters.py#L321)），所以 MCP 工具总是进入顺序批；`is_state_injected = False`（[`_adapters.py:246`](agentscope/src/agentscope/tool/_adapters.py#L246)），不把 `AgentState` 交给外部服务器。

#### 5.4 进入 Toolkit

```python
from agentscope.mcp import MCPClient, StdioMCPConfig
from agentscope.tool import Toolkit

client = MCPClient(
    name="file_system",
    is_stateful=True,
    mcp_config=StdioMCPConfig(command="npx", args=["-y", "..."]),
)
await client.connect()
toolkit = Toolkit(mcps=[client])
```

`Toolkit.__init__` 会校验 stateful 客户端已连接（[`_toolkit.py:145`](agentscope/src/agentscope/tool/_toolkit.py#L145)）。

`_get_available_tools`（[`_toolkit.py:473`](agentscope/src/agentscope/tool/_toolkit.py#L473)）对每个激活组里的 MCP 客户端：

```python
cache_tools.extend(sorted(await client.list_tools(), key=lambda tool: tool.name))
```

排序是为了稳定 prompt 缓存（[`_toolkit.py:528`](agentscope/src/agentscope/tool/_toolkit.py#L528)）。**一个 MCP 不可达只会被跳过并记录 warning，不会拖垮整次回复**（[`_toolkit.py:535`](agentscope/src/agentscope/tool/_toolkit.py#L535)）——代价是该服务器的工具在本轮消失。

如果注册了自定义工具组，`Toolkit` 还会加入内置 `reset_tools` 元工具；模型通过它自行激活/停用非 `basic` 组（[`tool/_builtin/_meta.py:21`](agentscope/src/agentscope/tool/_builtin/_meta.py#L21)、[`_toolkit.py:503`](agentscope/src/agentscope/tool/_toolkit.py#L503)）。`reset_tools` 的 schema 会列出所有非 basic 组的名称和描述（[`_meta.py:59`](agentscope/src/agentscope/tool/_builtin/_meta.py#L59)），所以**工具组不是安全边界**，只是按需加载。

#### 5.5 权限：默认值不是无条件 ASK

`MCPTool.check_permissions`（[`_adapters.py:358`](agentscope/src/agentscope/tool/_adapters.py#L358)）：

- `is_read_only=True` → `ALLOW`；
- 否则 → `ASK`（“MCP tools must be explicitly allowed by the user.”）。

但最终决策由 `PermissionMode` 和规则决定（[`permission/_engine.py:104`](agentscope/src/agentscope/permission/_engine.py#L104)）。非只读 MCP 工具的实际行为：

| 模式 | 非只读 MCP 工具 | 只读 MCP 工具（可信 `readOnlyHint`） |
|---|---|---|
| `DEFAULT` | 无 allow 规则时 `ASK` | `ALLOW` |
| `ACCEPT_EDITS` | 通常 `ASK`（MCP 不属于工作目录编辑） | `ALLOW` |
| `EXPLORE` | 无 deny/ask 规则时 `DENY`（非只读操作）；ask 规则可转为 `ASK` | 无 deny/ask 规则时 `ALLOW` |
| `BYPASS` | `ALLOW`（除非命中 deny/ask 规则） | `ALLOW` |
| `DONT_ASK` | 无匹配 allow 规则时 `DENY`（ASK 转 DENY）；allow 规则可 `ALLOW` | `ALLOW` |

所以：

- 有人值守、默认模式：MCP 工具逐次确认。
- 无人值守、`DONT_ASK`：无匹配 allow 规则的非只读 MCP 工具不可用（ASK→DENY）；只读工具和显式 allow 规则仍可用，不是“所有 MCP 工具都直接不可用”。
- `BYPASS`：默认放行；只靠 deny/ask 规则兜底。
- `EXPLORE`：只读工具可用，非只读工具直接拒绝。

#### 5.6 执行

模型返回的 tool call 名是 `mcp__{server}__{tool}`，`Toolkit.call_tool` 找到对应 `MCPTool` 后：

1. `is_state_injected=False`，不注入 `_agent_state`（[`_toolkit.py:306`](agentscope/src/agentscope/tool/_toolkit.py#L306)）；
2. 调用 `tool(**kwargs)`；
3. `MCPTool.call`（[`_adapters.py:381`](agentscope/src/agentscope/tool/_adapters.py#L381)）：
   - `stream_progress=False` → 收集最终 chunk；
   - `stream_progress=True` → 返回 `_stream_call` 异步生成器。
4. `_stream_call`（[`_adapters.py:413`](agentscope/src/agentscope/tool/_adapters.py#L413)）：
   - 创建 `progress_queue`（最多 1024 条，[`_adapters.py:419`](agentscope/src/agentscope/tool/_adapters.py#L419)）；
   - 用 `client.call_tool(self._tool.name, arguments=kwargs, read_timeout_seconds=timeout, progress_callback=...)` 调用原始工具（[`_adapters.py:464`](agentscope/src/agentscope/tool/_adapters.py#L464)）；
   - 把 MCP 的 `TextContent` / 图片 / 音频 / 嵌入资源转成 `TextBlock` / `DataBlock`（[`_adapters.py:536`](agentscope/src/agentscope/tool/_adapters.py#L536)）；
   - `result.is_error` → `ToolResultState.ERROR`。

**事件转换不在 `Toolkit` 里**：`Toolkit.call_tool` 只 yield `ToolChunk` / `ToolResponse`（[`_toolkit.py:225`](agentscope/src/agentscope/tool/_toolkit.py#L225)）。把 `ToolChunk` 转成 `ToolResultTextDeltaEvent` 等事件的是 Agent 的 [`_convert_tool_chunk_to_event`](agentscope/src/agentscope/agent/_agent.py#L4067)，由 `_execute_tool_call` 和批执行器调用。

### 6. 生命周期与失败语义

#### 6.1 stateful

- 需要显式 `connect()` / `close()`；`close()` 默认忽略清理错误（[`_mcp_client.py:477`](agentscope/src/agentscope/mcp/_mcp_client.py#L477)）。
- **没有自动重连或健康检查**。生命周期任务异常退出后，`_is_connected` 不会自动复位；后续 `connect()` 可能因“already connected/in progress”拒绝，通常需要先 `close()` 再 `connect()`。
- 谁 `connect` 谁 `close`。服务层通常由工作空间/生命周期管理器持有；SDK 里要自己用 `try/finally`。

#### 6.2 stateless

- 不需要 `connect()` / `close()`。
- 每次工具调用创建一个临时 SDK client；工具发现由 `_discovery_task` 在并发调用者之间共享。
- 取消一个调用者不会取消共享的发现任务（`asyncio.shield`）。

#### 6.3 失败表现

- `list_tools` 失败：`Toolkit` 跳过该服务器并 warning，工具在本轮消失（[`_toolkit.py:535`](agentscope/src/agentscope/tool/_toolkit.py#L535)）。
- 工具调用失败：`Toolkit.call_tool` 捕获 `mcp.shared.exceptions.MCPError`，返回 `ToolResultState.ERROR` 的 `ToolChunk`（[`_toolkit.py:343`](agentscope/src/agentscope/tool/_toolkit.py#L343)）。
- 调用超时：由 `execution_timeout` 控制，传给 `client.call_tool(read_timeout_seconds=...)`。

### 7. 信任边界

MCP 的安全问题不只在权限：

1. **权限边界**：谁能调用哪个工具，由 `PermissionMode` + 规则 + `MCPTool.check_permissions` 决定。
2. **内容信任边界**：MCP 服务器提供的工具描述、输入 schema、工具结果会**原样进入模型上下文**（[`_adapters.py:308`](agentscope/src/agentscope/tool/_adapters.py#L308)、[`_adapters.py:536`](agentscope/src/agentscope/tool/_adapters.py#L536)）。`trust_annotations=False` 只关闭 `readOnlyHint`，不是内容信任开关。恶意服务器可以在描述或结果里做提示注入。
3. **进程/供应链边界**：stdio 会执行配置里的 `command` / `args` / `env` / `cwd`（[`mcp/_config.py:9`](agentscope/src/agentscope/mcp/_config.py#L9)）。如果 MCP 配置来自 Hub 卡片或用户输入，就可能变成“远程指定本地命令执行”。

建议：

- 只接入可信服务器；对第三方 MCP 做白名单、固定命令与版本。
- 不要把 `trust_annotations=True` 当成“内容可信”；它只影响只读自动放行。
- 对无人值守场景，优先 `DONT_ASK`，并显式配置 allow 规则。
- 对工具结果做必要的审查/截断，尤其是来自不可信服务器的文本。

### 8. 开发配方

#### 8.1 接入本地 stdio MCP Server

前置：Node.js / `npx` 可用；命令参数里的目录必须真实存在。Windows 上如果 `npx` 是 npm 的 `.cmd` shim，可能需要 `command="npx.cmd"`，或 `command="cmd", args=["/c", "npx", ...]`。

```python
import sys

from agentscope.agent import Agent
from agentscope.mcp import MCPClient, StdioMCPConfig
from agentscope.tool import Toolkit

# 换成你自己的真实目录
mcp_dir = r"C:\path\to\dir" if sys.platform == "win32" else "/tmp"

client = MCPClient(
    name="file_system",
    is_stateful=True,
    mcp_config=StdioMCPConfig(
        command="npx",
        args=["-y", "@modelcontextprotocol/server-filesystem", mcp_dir],
    ),
    execution_timeout=30,
)
await client.connect()

toolkit = Toolkit(mcps=[client])
agent = Agent(..., toolkit=toolkit)

try:
    await agent.reply(...)
finally:
    await client.close()
```

#### 8.2 接入无状态 HTTP MCP

```python
from agentscope.mcp import HttpMCPConfig, MCPClient
from agentscope.tool import Toolkit

client = MCPClient(
    name="weather",
    is_stateful=False,
    mcp_config=HttpMCPConfig(url="https://api.example.com/mcp"),
)
# 不需要 connect()
toolkit = Toolkit(mcps=[client])
```

#### 8.3 接入有状态 HTTP MCP

```python
from agentscope.mcp import HttpMCPConfig, MCPClient
from agentscope.tool import Toolkit

client = MCPClient(
    name="internal",
    is_stateful=True,
    mcp_config=HttpMCPConfig(
        url="https://internal.example.com/sse",
        headers={"Authorization": "Bearer ..."},
        timeout=30,
    ),
)
await client.connect()
toolkit = Toolkit(mcps=[client])
try:
    ...
finally:
    await client.close()
```

URL 路径以 `/sse` 或 `/messages/` 结尾 → SSE；否则 Streamable HTTP。

#### 8.4 只暴露部分工具

```python
client = MCPClient(
    ...,
    enable_tools=["read_file", "list_directory"],
    # 或 disable_tools=["delete_file"],
)
```

两者不能重叠（[`_mcp_client.py:207`](agentscope/src/agentscope/mcp/_mcp_client.py#L207)）。

#### 8.5 控制只读与信任

```python
client = MCPClient(
    ...,
    trust_annotations=False,
)
```

- `trust_annotations=True`（默认）：带 `readOnlyHint` 的工具在权限引擎里可被当成只读并自动 `ALLOW`。
- `trust_annotations=False`：只读提示被忽略，MCP 工具走普通 `ASK`/模式决策。
- 它**不**审查工具描述、schema 或结果内容。

#### 8.6 流式 progress

```python
client = MCPClient(..., stream_progress=True)
```

`MCPTool.call` 返回异步生成器；Agent 的工具执行层再把 `ToolChunk` 转成 `ToolResultTextDeltaEvent` 等事件。

注意：

- progress 是**快照**，最多保留 1024 条，溢出丢最旧；
- 不能假设每条 progress 都送达；
- 最终结果单独发送，不受 progress 丢弃影响（[`_adapters.py:387`](agentscope/src/agentscope/tool/_adapters.py#L387)）。

#### 8.7 按请求更新 HTTP 请求头

```python
await client.set_runtime_headers({"Authorization": f"Bearer {token}"})
```

限制：

- 仅 Streamable HTTP；SSE 或 stdio 会 `ValueError`（[`_mcp_client.py:352`](agentscope/src/agentscope/mcp/_mcp_client.py#L352)）；
- 不能设置 `connection` / `content-length` / `host` / `transfer-encoding`（[`_mcp_client.py:84`](agentscope/src/agentscope/mcp/_mcp_client.py#L84)）；
- 已经开始的调用保留旧头；长连接的 GET 流头在建立时固定；
- 改变有效头会清空工具缓存。

#### 8.8 沙箱内的 MCP（Phase 1 预留）

> 本节不是可运行配方。Pilot 不展开 `workspace` / 沙箱；Phase 1 的 workspace 章节才会给出完整的网关接入示例。下面只说明类型关系，避免把它误写成 `MCPTool`。

工作空间提供网关：

- [`GatewayMCPClient`](agentscope/src/agentscope/workspace/_gateway_client.py#L189) 继承 `MCPClient`；
- [`GatewayMCPTool`](agentscope/src/agentscope/workspace/_gateway_client.py#L57) 实现 `ToolBase`。

它们在接口上兼容，但 `GatewayMCPTool` **不是** `MCPTool` 的子类；`isinstance(tool, MCPTool)` 为 False。对上层来说仍然按 `MCPClient` / `ToolBase` 使用，传输由工作空间代理。详见 Phase 1 的 `workspace` 章节。

### 9. 常见坑

1. **`name` 里有非法字符。**
   只允许 `[a-zA-Z0-9_-]+`（[`_mcp_client.py:175`](agentscope/src/agentscope/mcp/_mcp_client.py#L175)）。中文、点号、冒号都会构造失败。

2. **stdio 配了 stateless。**
   直接 `ValueError`。stdio 必须 stateful（[`_mcp_client.py:183`](agentscope/src/agentscope/mcp/_mcp_client.py#L183)）。

3. **忘了 `connect()` 就放进 Toolkit。**
   `Toolkit.__init__` 会检查 stateful 的 `is_connected` 并报错（[`_toolkit.py:145`](agentscope/src/agentscope/tool/_toolkit.py#L145)）。

4. **以为 SSE 由 `type` 决定。**
   不是。`HttpMCPConfig` 只有 `type="http_mcp"`；SSE 由 URL 路径推断（[`_mcp_client.py:277`](agentscope/src/agentscope/mcp/_mcp_client.py#L277)）。

5. **一个 MCP 服务器不可达，以为整次回复会失败。**
   `Toolkit` 会跳过不可达的客户端并 warning（[`_toolkit.py:535`](agentscope/src/agentscope/tool/_toolkit.py#L535)），但该服务器的工具会从本轮消失。`MCPClient` 不会自动重连。

6. **工具名对不上。**
   模型看到的是 `mcp__{server}__{sanitized_tool}`；服务端调用用的是原始 `tool.name`。权限规则/日志按原始名匹配会匹配不到。

7. **以为 MCP 工具默认一定 ASK。**
   默认模式且无 allow 规则时才是 ASK；`DONT_ASK` 会转 DENY，`BYPASS` 会放行，`EXPLORE` 会拒绝非只读工具。见 §5.5。

8. **`stream_progress` 期待无损日志。**
   它是快照，不是事件日志；最多 1024 条，溢出丢最旧。事件转换发生在 Agent 层，不在 `Toolkit`。

9. **运行时头用在 SSE 上。**
   `set_runtime_headers` 只支持 Streamable HTTP（[`_mcp_client.py:352`](agentscope/src/agentscope/mcp/_mcp_client.py#L352)）。

10. **MCP 工具拿不到 `AgentState`。**
    `is_state_injected=False` 是安全设计；需要上下文的逻辑放在 Agent 中间件或包装工具里。

11. **以为 MCP 工具可以并发。**
    `MCPTool.is_concurrency_safe=False`（[`_adapters.py:321`](agentscope/src/agentscope/tool/_adapters.py#L321)），总是进入顺序批。

12. **以为工具组能隔离 MCP 工具。**
    模型可以调用 `reset_tools` 自行激活非 basic 组；组只省上下文，不控权限。

### 10. 测试锚点

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/mcp_client_reconnect_test.py tests/mcp_client_list_changed_test.py \
       tests/mcp_streamable_http_client_test.py tests/mcp_sse_client_test.py \
       tests/mcp_progress_test.py tests/mcp_rename_test.py \
       tests/mcp_annotation_trust_test.py tests/mcp_tool_result_test.py \
       tests/mcp_runtime_headers_test.py tests/mcp_gateway_headers_discovery_test.py
```

- [`tests/mcp_client_reconnect_test.py`](agentscope/tests/mcp_client_reconnect_test.py)
- [`tests/mcp_client_list_changed_test.py`](agentscope/tests/mcp_client_list_changed_test.py)
- [`tests/mcp_streamable_http_client_test.py`](agentscope/tests/mcp_streamable_http_client_test.py)
- [`tests/mcp_sse_client_test.py`](agentscope/tests/mcp_sse_client_test.py)
- [`tests/mcp_progress_test.py`](agentscope/tests/mcp_progress_test.py)
- [`tests/mcp_rename_test.py`](agentscope/tests/mcp_rename_test.py)
- [`tests/mcp_annotation_trust_test.py`](agentscope/tests/mcp_annotation_trust_test.py)
- [`tests/mcp_tool_result_test.py`](agentscope/tests/mcp_tool_result_test.py)
- [`tests/mcp_runtime_headers_test.py`](agentscope/tests/mcp_runtime_headers_test.py)
- [`tests/mcp_gateway_headers_discovery_test.py`](agentscope/tests/mcp_gateway_headers_discovery_test.py)

MCP 测试可能依赖外部服务器、`npx`、网络或容器；以测试文件内的 skip 条件为准。

### 11. 下一步

Pilot 的四个模块到此结束。Phase 1 会扩展 `workspace` / 沙箱、`permission` / HITL、`rag` / 长期记忆、`tool` 内置工具，以及 `app` 服务层。路线图以 [README.md](#part-intro) 为准。
对应契约：[contracts/mcp.md](#part-contract-mcp)。


<a id="part-contract-agent"></a>

## Part 7 · 契约：agent


> EGM Peanut。描述 `agentscope/src/agentscope/agent/` 的公开边界与必须保持的约束。
> 源码链接相对于本文件：`../../agentscope/src/agentscope/...`。
> 对应手册：[manual/01-agent-loop.md](#part-agent)；仓库地图：[00-repo-map.md](#part-repo-map)。

### 1. 模块职责

`agent` 是 SDK 的运行时核心：它把 **模型、工具、中间件、状态、事件** 组合成一个可对话的智能体，并实现 ReAct 式的“推理—行动”循环。

它不只做“编排”，还直接承担运行时策略：

- 权限检查（调用 `PermissionEngine`）；
- 上下文压缩与工具结果卸载；
- 结构化输出工具的注册与收尾；
- 工具输入解析/校验；
- 运行时状态注入；
- 事件发射与 HITL/中断状态迁移。

具体模型协议、工具实现、沙箱执行分别委托给 `model`、`tool`、`workspace`。

公开入口见 [`agent/__init__.py`](agentscope/src/agentscope/agent/__init__.py#L1)：

| 符号 | 位置 | 说明 |
|---|---|---|
| `Agent` | [`_agent.py:134`](agentscope/src/agentscope/agent/_agent.py#L134) | 主智能体 |
| `A2AAgent` | [`_a2a_agent.py`](agentscope/src/agentscope/agent/_a2a_agent.py) | A2A 协议智能体 |
| `RealtimeAgent` | [`_realtime/_agent.py`](agentscope/src/agentscope/agent/_realtime/_agent.py) | 实时语音智能体 |
| `ContextConfig` / `InjectionConfig` / `ModelConfig` / `ReActConfig` | [`_config.py`](agentscope/src/agentscope/agent/_config.py) | 四组运行时配置 |

### 2. Interface（公开接口）

#### 2.1 `Agent` 构造

[`Agent.__init__`](agentscope/src/agentscope/agent/_agent.py#L137) 接收：

- `name: str`
- `system_prompt: str`
- `model: ChatModelBase`
- `toolkit: Toolkit | None`
- `middlewares: list[MiddlewareBase] | None`
- `state: AgentState | None`
- `offloader: Offloader | None`
- `model_config` / `context_config` / `react_config` / `injection_config`

构造函数会完成三件事：

1. 建立权限引擎：`PermissionEngine(self.state.permission_context)`（[`_agent.py:212`](agentscope/src/agentscope/agent/_agent.py#L212)）。
2. 准备 `toolkit` 与内置压缩工具（[`_agent.py:220`](agentscope/src/agentscope/agent/_agent.py#L220)）。
3. 按“是否实现了某个钩子”把中间件分桶（[`_agent.py:237`](agentscope/src/agentscope/agent/_agent.py#L237)）。

#### 2.2 公开方法

| 方法 | 位置 | 行为 |
|---|---|---|
| `reply_stream(inputs, structured_schema=None, yield_final_msg=False)` | [`_agent.py:283`](agentscope/src/agentscope/agent/_agent.py#L283) | 流式产出 `AgentEvent`；默认过滤最终 `Msg` |
| `reply(inputs, structured_schema=None)` | [`_agent.py:327`](agentscope/src/agentscope/agent/_agent.py#L327) | 消费流，返回最终 `Msg` |
| `observe(msgs)` | [`_agent.py:376`](agentscope/src/agentscope/agent/_agent.py#L376) | 接收外部观察消息并写入上下文 |
| `compress_context(context_config=None, instructions=None)` | [`_agent.py:381`](agentscope/src/agentscope/agent/_agent.py#L381) | 按阈值压缩上下文，可被 `on_compress_context` 包裹 |
| `interrupt_reply(state, name)`（静态） | [`_agent.py:1002`](agentscope/src/agentscope/agent/_agent.py#L1002) | 关闭未完成工具调用并发出 `ReplyEndEvent(INTERRUPTED)` |

#### 2.3 状态契约 `AgentState`

定义在 [`state/_state.py:226`](agentscope/src/agentscope/state/_state.py#L226)：

| 字段 | 位置 | 含义 |
|---|---|---|
| `session_id` | [`_state.py:229`](agentscope/src/agentscope/state/_state.py#L229) | 会话 ID |
| `summary` | [`_state.py:233`](agentscope/src/agentscope/state/_state.py#L233) | 压缩后的上下文摘要 |
| `context` | [`_state.py:237`](agentscope/src/agentscope/state/_state.py#L237) | 未压缩的对话上下文 |
| `reply_context` | [`_state.py:285`](agentscope/src/agentscope/state/_state.py#L285) | 当前回复的 `reply_id`、`cur_iter`、结构化输出 |
| `permission_context` | [`_state.py:291`](agentscope/src/agentscope/state/_state.py#L291) | 权限引擎状态 |
| `tool_context` | [`_state.py:300`](agentscope/src/agentscope/state/_state.py#L300) | 工具组激活状态、读文件缓存 |
| `tasks_context` | [`_state.py:305`](agentscope/src/agentscope/state/_state.py#L305) | 任务上下文 |
| `middle_context` | [`_state.py:311`](agentscope/src/agentscope/state/_state.py#L311) | 中间件跨回复状态 |

### 3. Invariants（必须保持的约束）

1. **回复只能在 `ReplyEndEvent` 逃出中间件链后结束。**
   `_receive_reply_end` 初始为 `False`（[`_agent.py:994`](agentscope/src/agentscope/agent/_agent.py#L994)），收到 `ReplyEndEvent` 时置真（[`_agent.py:998`](agentscope/src/agentscope/agent/_agent.py#L998)）；`_reply_impl` 只有看到该标志才真正退出（[`_agent.py:1194`](agentscope/src/agentscope/agent/_agent.py#L1194)）。中间件可以“吞掉”该事件来强制再来一轮，但连续两次无进展会抛 `RuntimeError`；**中断结束不能被吞掉继续**。

2. **中间件只在构造时分桶一次。**
   `Agent.__init__` 用 `is_implemented` 生成七个列表（[`_agent.py:237`](agentscope/src/agentscope/agent/_agent.py#L237)）。运行中修改 `middlewares` 列表不会生效。中间件侧的对应约束见 [`middleware.md`](middleware.md) §3 第 2 条。

3. **`_next_action` 必须是只读决策。**
   文档字符串明确“Read-only: all side effects are performed by the caller `_reply_impl`”（[`_agent.py:3674`](agentscope/src/agentscope/agent/_agent.py#L3674)）。不要在 `_next_action` 里改状态。

4. **一轮的计数只在没有未完成工具调用时递增。**
   [`_agent.py:1301`](agentscope/src/agentscope/agent/_agent.py#L1301) 用 `get_unfinished_tool_calls` 判断；HITL 挂起或工具还没结果时不能提前 `cur_iter += 1`。

5. **工具调用按 `is_concurrency_safe` 分批。**
   [`_batch_tool_calls`](agentscope/src/agentscope/agent/_agent.py#L2136) 把并发安全工具放进 `concurrent` 批，其余进 `sequential` 批；未注册工具按并发处理（因为它会在 acting 阶段被拦下）。

6. **`on_acting` 只包裹裸工具执行。**
   [`_acting`](agentscope/src/agentscope/agent/_agent.py#L2789) → [`_acting_impl`](agentscope/src/agentscope/agent/_agent.py#L2843) 只调用 `toolkit.call_tool`；权限检查、输入校验、上下文写入都在 `_execute_tool_call` 里，**不在** `on_acting` 内。DENY 和外部工具都不进入 `_acting`（[`_agent.py:2634`](agentscope/src/agentscope/agent/_agent.py#L2634)、[`_agent.py:2659`](agentscope/src/agentscope/agent/_agent.py#L2659)）。

7. **状态注入工具拿到的是活的 `AgentState`。**
   文档警示：把 `next_handler` 卸载到后台任务时，`is_state_injected=True` 的工具可能并发修改状态（[`_agent.py:2854`](agentscope/src/agentscope/agent/_agent.py#L2854)）。

8. **结构化输出的正常完成与超限退出是两条路径。**
   有 `structured_schema` 时，正常完成要求 `structured_output` 非空（[`_agent.py:3728`](agentscope/src/agentscope/agent/_agent.py#L3728)）；如果 `cur_iter >= max_iters + structured_output_grace_iters` 仍无输出，则走 `Exit` + `EXCEED_MAX_ITERS`，此时 `structured_output` 可以为 `None`（[`_agent.py:3750`](agentscope/src/agentscope/agent/_agent.py#L3750)、[`_agent.py:3773`](agentscope/src/agentscope/agent/_agent.py#L3773)）。没有 schema 时，正常的最终文本在 [`_agent.py:3830`](agentscope/src/agentscope/agent/_agent.py#L3830) 结束。

9. **HITL 恢复会忽略新的 `structured_schema`。**
   用 `UserConfirmResultEvent` / `ExternalExecutionResultEvent` 恢复时，新传入的 schema 被忽略，沿用挂起回复的 schema（[`_agent.py:1098`](agentscope/src/agentscope/agent/_agent.py#L1098)）。

10. **中断必须闭合所有挂起工具调用。**
    `interrupt_reply` 会为每个未完成的 `ToolCallBlock` 发出 `ToolResultEndEvent(INTERRUPTED)` 并写一条 `ToolResultBlock`（[`_agent.py:1021`](agentscope/src/agentscope/agent/_agent.py#L1021)）。

11. **`Agent` 实例不是并发安全的。**
    `state.reply_context`、`cur_iter`、`context` 是共享可变状态；同一实例上并发 `reply()` 会互相覆盖。生产环境按 session 隔离 Agent，或用外部锁串行化（服务层见 [`app/_service/_chat.py:1270`](agentscope/src/agentscope/app/_service/_chat.py#L1270)）。

### 4. Side Effects（可观察副作用）

- **写 `AgentState`**：`context`、`reply_context`、`tool_context.activated_groups`、`middle_context`。
- **调用外部系统**：模型 API（[`_call_model`](agentscope/src/agentscope/agent/_agent.py#L3406)）、工具（[`Toolkit.call_tool`](agentscope/src/agentscope/tool/_toolkit.py#L225)）、权限引擎（[`_check_permission_impl`](agentscope/src/agentscope/agent/_agent.py#L2451)）。
- **发事件**：`ReplyStartEvent`、`ModelCallStartEvent`、文本/思考/数据块事件、工具调用/结果事件、`ReplyEndEvent`、`RequireUserConfirmEvent` 等。
- **上下文压缩/卸载**：`compress_context` 可能改写 `state.summary` 与 `state.context`；配置了 offloader 时还会写外部存储。

### 5. Verification（验证锚点）

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/agent_basic_test.py tests/agent_content_block_test.py \
       tests/agent_injection_test.py tests/agent_interrupt_test.py \
       tests/agent_structured_output_test.py \
       tests/hitl_user_confirmation_test.py tests/hitl_external_execution_test.py \
       tests/hitl_mixed_test.py
```

对应测试文件：

- [`tests/agent_basic_test.py`](agentscope/tests/agent_basic_test.py)
- [`tests/agent_content_block_test.py`](agentscope/tests/agent_content_block_test.py)
- [`tests/agent_injection_test.py`](agentscope/tests/agent_injection_test.py)
- [`tests/agent_interrupt_test.py`](agentscope/tests/agent_interrupt_test.py)
- [`tests/agent_structured_output_test.py`](agentscope/tests/agent_structured_output_test.py)
- [`tests/hitl_user_confirmation_test.py`](agentscope/tests/hitl_user_confirmation_test.py)
- [`tests/hitl_external_execution_test.py`](agentscope/tests/hitl_external_execution_test.py)
- [`tests/hitl_mixed_test.py`](agentscope/tests/hitl_mixed_test.py)

> `tests/agent_config_grouping_test.py` 验证的是 app 存储层的 `AgentData.chat_config` 分组/迁移，不属于本模块。


<a id="part-contract-middleware"></a>

## Part 8 · 契约：middleware


> EGM Peanut。描述 `agentscope/src/agentscope/middleware/` 的公开边界与必须保持的约束。
> 对应手册：[manual/02-middleware.md](#part-middleware)；仓库地图：[00-repo-map.md](#part-repo-map)。

### 1. 模块职责

中间件是 AgentScope 的**无侵入扩展层**：在不修改 `Agent` 源码的前提下，拦截回复、推理、权限、行动、模型调用、上下文压缩和系统提示。它既是横切能力（日志、预算、路由、记忆、RAG）的落点，也是第三方扩展的首选入口。

但它只覆盖 7 个钩子；`_next_action` 的分支判定、`_reply_impl` 的输入分流、`observe`、最终 `Msg` 的过滤都没有钩子。需要改这些地方时，只能子类化/分叉核心。

公开入口见 [`middleware/__init__.py`](agentscope/src/agentscope/middleware/__init__.py#L1)。

### 2. Interface（公开接口）

#### 2.1 基类与七个钩子

[`MiddlewareBase`](agentscope/src/agentscope/middleware/_base.py#L13) 定义 7 个可选钩子：

| 钩子 | 位置 | 模式 | 包裹的对象 |
|---|---|---|---|
| `on_reply` | [`_base.py:68`](agentscope/src/agentscope/middleware/_base.py#L68) | Onion | 整个回复过程 |
| `on_reasoning` | [`_base.py:101`](agentscope/src/agentscope/middleware/_base.py#L101) | Onion | 推理/模型调用阶段 |
| `on_check_permission` | [`_base.py:170`](agentscope/src/agentscope/middleware/_base.py#L170) | Onion | 单个工具调用的权限检查 |
| `on_acting` | [`_base.py:124`](agentscope/src/agentscope/middleware/_base.py#L124) | Onion | 单个工具调用的**裸执行** |
| `on_model_call` | [`_base.py:213`](agentscope/src/agentscope/middleware/_base.py#L213) | Onion | 原始模型 API 调用 |
| `on_compress_context` | [`_base.py:241`](agentscope/src/agentscope/middleware/_base.py#L241) | Onion | 上下文压缩 |
| `on_system_prompt` | [`_base.py:264`](agentscope/src/agentscope/middleware/_base.py#L264) | Transformer | 系统提示字符串 |

辅助接口：

| 符号 | 位置 | 说明 |
|---|---|---|
| `is_implemented(hook_name)` | [`_base.py:55`](agentscope/src/agentscope/middleware/_base.py#L55) | 比较类上的基类方法与子类方法是否不同 |
| `list_tools()` | [`_base.py:286`](agentscope/src/agentscope/middleware/_base.py#L286) | 返回中间件提供的工具；**Agent 不会自动注册**，见 §3 第 6 条 |
| `get_middleware_key()` | [`_base.py:296`](agentscope/src/agentscope/middleware/_base.py#L296) | 中间件在 `AgentState.middle_context` 中的键，默认类名 |

#### 2.2 内置中间件

| 类 | 位置 | 实现的钩子 | 用途 |
|---|---|---|---|
| `ReplyBudgetControlMiddleware` | [`_budget.py:66`](agentscope/src/agentscope/middleware/_budget.py#L66) | `on_reply`、`on_reasoning` | 单次回复的加权 token 预算 |
| `ModelRouterMiddleware` | [`_model_router.py:42`](agentscope/src/agentscope/middleware/_model_router.py#L42) | `on_reply` | 按用户输入选择模型 |
| `SteeringMiddleware` | [`_steering.py:25`](agentscope/src/agentscope/middleware/_steering.py#L25) | `on_reply`、`on_reasoning` | 在推理边界注入转向输入 |
| `TracingMiddleware` | [`_tracing/_trace.py:117`](agentscope/src/agentscope/middleware/_tracing/_trace.py#L117) | `on_reply`、`on_model_call`、`on_acting` | OpenTelemetry 追踪 |
| `RAGMiddleware` | [`_rag.py:671`](agentscope/src/agentscope/middleware/_rag.py#L671) | `on_reply`、`on_reasoning`、`list_tools` | 知识库检索 |
| `AgenticMemoryMiddleware` | [`_longterm_memory/_agentic_memory/_middleware.py:359`](agentscope/src/agentscope/middleware/_longterm_memory/_agentic_memory/_middleware.py#L359) | `on_system_prompt`、`on_reply`、`on_reasoning` | Agentic 长期记忆 |
| `Mem0Middleware` | [`_longterm_memory/_mem0/_middleware.py:101`](agentscope/src/agentscope/middleware/_longterm_memory/_mem0/_middleware.py#L101) | `on_reply`、`on_system_prompt`、`list_tools` | Mem0 长期记忆 |
| `ReMeMiddleware` | [`_longterm_memory/_reme/_middleware.py:88`](agentscope/src/agentscope/middleware/_longterm_memory/_reme/_middleware.py#L88) | `on_reply`、`on_reasoning`、`on_system_prompt`、`list_tools` | ReMe 长期记忆 |
| `TTSMiddleware` | [`_tts_middleware.py:25`](agentscope/src/agentscope/middleware/_tts_middleware.py#L25) | `on_reply` | 语音合成 |

### 3. Invariants（必须保持的约束）

1. **钩子是可选的，检测靠类上的方法覆盖。**
   `is_implemented` 比较 `getattr(type(self), hook_name)` 与 `MiddlewareBase.hook` 是否为同一对象（[`_base.py:64`](agentscope/src/agentscope/middleware/_base.py#L64)）。只实现需要的钩子即可；未实现的钩子在基类里会抛 `RuntimeError`。实例级 `setattr` 不会被识别。

2. **中间件只在 Agent 构造时分桶一次。**
   `Agent.__init__` 按 `is_implemented` 生成 7 个列表（[`_agent.py:237`](agentscope/src/agentscope/agent/_agent.py#L237)）。构造后往 `middlewares` 列表里加对象、或修改类方法，都不会进入已生成的分桶；必须重建 Agent。

3. **Onion 钩子的顺序是“先注册的最外层”。**
   Agent 按 `middlewares` 列表顺序执行链：第一个中间件最先执行前置逻辑，最后执行后置逻辑（[`_agent.py:963`](agentscope/src/agentscope/agent/_agent.py#L963)、[`_agent.py:2815`](agentscope/src/agentscope/agent/_agent.py#L2815)）。

4. **`on_system_prompt` 是顺序变换，不是洋葱。**
   每个中间件接收上一个的输出并返回新字符串（[`_agent.py:3362`](agentscope/src/agentscope/agent/_agent.py#L3362)）。

5. **`on_reply` 可以吞掉 `ReplyEndEvent`，但有防忙循环保护。**
   吞掉事件会强制再来一轮；连续两次无推理/行动进展会抛 `RuntimeError`（[`_agent.py:1198`](agentscope/src/agentscope/agent/_agent.py#L1198)）。中断结束不能被吞掉继续。

6. **`list_tools` 不会自动进入 Toolkit。**
   `Agent` 构造时不会遍历中间件注册工具；SDK 用法需要显式 `Toolkit(tools=await mw.list_tools())`，服务层在 [`app/_service/_toolkit.py:283`](agentscope/src/agentscope/app/_service/_toolkit.py#L283) 才自动收集。

7. **中间件运行状态应放在 `agent.state.middle_context`。**
   内置预算中间件明确把自己设计成“实例无状态、状态按 `get_middleware_key()` 存进 `middle_context`”（[`_budget.py:81`](agentscope/src/agentscope/middleware/_budget.py#L81)），因此同一实例可被多个 Agent 共享，也能跨 HITL 恢复。

8. **`on_acting` 只包裹 `toolkit.call_tool`。**
   权限、输入校验、上下文写入都在它外面（[`_base.py:130`](agentscope/src/agentscope/middleware/_base.py#L130)）。DENY 和外部工具都不经过 `on_acting`。

9. **`on_check_permission` 收到的是深拷贝。**
   Agent 在进入链前 `deepcopy` 了 `tool_call` 和 `tool_input`（[`_agent.py:2412`](agentscope/src/agentscope/agent/_agent.py#L2412)）；修改副本不会改变最终调用。不调用 `next_handler` 就等于绕过内置权限引擎。

10. **`Agent` 实例不是并发安全的。**
    中间件共享 `agent.model`、`agent.state` 等可变字段；不能靠中间件解决同一 Agent 的并发 `reply()` 问题。

### 4. Side Effects（可观察副作用）

- 修改 `agent.state.middle_context`（预算、路由、记忆等跨回复状态）。
- 修改 `agent.model`（模型路由在回复期间临时替换，`finally` 恢复，[`_model_router.py:89`](agentscope/src/agentscope/middleware/_model_router.py#L89)）。
- 向 `agent.state.context` 注入 `HintBlock` / `Msg`（预算、转向、记忆）。
- 改写系统提示（`on_system_prompt`）。
- 调用外部系统（分类模型、RAG 向量库、Mem0/ReMe、Tracing exporter、TTS）。

### 5. Verification（验证锚点）

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/middleware_test.py tests/middleware_budget_test.py \
       tests/middleware_model_router_test.py tests/middleware_steering_queue_test.py \
       tests/middleware_rag_test.py tests/middleware_filesystem_memory_test.py \
       tests/middleware_background_acting_test.py tests/compress_context_test.py
```

对应测试文件：

- [`tests/middleware_test.py`](agentscope/tests/middleware_test.py)
- [`tests/middleware_budget_test.py`](agentscope/tests/middleware_budget_test.py)
- [`tests/middleware_model_router_test.py`](agentscope/tests/middleware_model_router_test.py)
- [`tests/middleware_steering_queue_test.py`](agentscope/tests/middleware_steering_queue_test.py)
- [`tests/middleware_rag_test.py`](agentscope/tests/middleware_rag_test.py)
- [`tests/middleware_filesystem_memory_test.py`](agentscope/tests/middleware_filesystem_memory_test.py)
- [`tests/middleware_background_acting_test.py`](agentscope/tests/middleware_background_acting_test.py)
- [`tests/compress_context_test.py`](agentscope/tests/compress_context_test.py)


<a id="part-contract-skill"></a>

## Part 9 · 契约：skill


> EGM Peanut。描述 `agentscope/src/agentscope/skill/` 及其执行链路的公开边界。
> 注意：`skill/` 目录本身只有数据模型与本地加载器；真正的“执行”发生在 `tool` 与 `agent` 模块。
> 对应手册：[manual/03-skill.md](#part-skill)；仓库地图：[00-repo-map.md](#part-repo-map)。

### 1. 模块职责

Skill 是**按需展开的领域知识/流程包**：一个目录下放 `SKILL.md`（YAML frontmatter + Markdown 指令）和可选资源文件。Agent 的系统提示里只出现技能目录（名称、描述、目录路径），模型需要时调用 `Skill` 工具读取完整 Markdown，再按指令使用工具或资源。

公开入口见 [`skill/__init__.py`](agentscope/src/agentscope/skill/__init__.py#L1)。

### 2. Interface（公开接口）

| 符号 | 位置 | 说明 |
|---|---|---|
| `Skill` | [`skill/_base.py:7`](agentscope/src/agentscope/skill/_base.py#L7) | 数据类：`name`、`description`、`dir`、`markdown`、`updated_at` |
| `SkillLoaderBase` | [`skill/_base.py:23`](agentscope/src/agentscope/skill/_base.py#L23) | 抽象基类，唯一方法 `list_skills()` |
| `LocalSkillLoader` | [`skill/_local_loader.py:41`](agentscope/src/agentscope/skill/_local_loader.py#L41) | 从本地目录加载 `SKILL.md` |
| `SkillViewer` | [`tool/_builtin/_skill.py:18`](agentscope/src/agentscope/tool/_builtin/_skill.py#L18) | 模型可见的 `Skill` 工具，按名称返回完整 Markdown |
| `Toolkit.get_skill_instructions` | [`tool/_toolkit.py:431`](agentscope/src/agentscope/tool/_toolkit.py#L431) | 渲染技能目录到系统提示 |
| `Toolkit._get_available_skills` | [`tool/_toolkit.py:394`](agentscope/src/agentscope/tool/_toolkit.py#L394) | 按激活工具组合并技能 |
| `ToolGroup.skills_or_loaders` | [`tool/_tool_group.py:35`](agentscope/src/agentscope/tool/_tool_group.py#L35) | 工具组内的技能/加载器 |

#### 2.1 `SKILL.md` 约定

`LocalSkillLoader._load_single_skill`（[`_local_loader.py:58`](agentscope/src/agentscope/skill/_local_loader.py#L58)）要求：

- 文件名大小写不敏感地匹配 `SKILL.md`（[`_find_skill_md`](agentscope/src/agentscope/skill/_local_loader.py#L16)）。
- 文件用 `frontmatter` 解析 YAML 前置元数据，必须有 `name` 和 `description`（[`_local_loader.py:95`](agentscope/src/agentscope/skill/_local_loader.py#L95)）；缺一就记录 warning 后跳过。
- 读取使用 `utf-8-sig`，兼容 Windows 编辑器写入的 BOM（[`_local_loader.py:87`](agentscope/src/agentscope/skill/_local_loader.py#L87)）。
- `markdown` 字段保存 frontmatter 之后的内容；`dir` 保存技能根目录，供技能引用同目录资源。

### 3. Invariants（必须保持的约束）

1. **Skill 不是 Tool。**
   系统提示模板明确写“Skills are NOT tools, and you cannot call a skill directly”（[`_toolkit.py:51`](agentscope/src/agentscope/tool/_toolkit.py#L51)）。模型必须先调用 `Skill` 工具读取指令。

2. **技能目录只在有技能时注入。**
   `get_skill_instructions` 在没有技能时返回 `None`（[`_toolkit.py:462`](agentscope/src/agentscope/tool/_toolkit.py#L462)）；`_get_available_tools` 也只有在存在技能时才注册 `SkillViewer`（[`_toolkit.py:496`](agentscope/src/agentscope/tool/_toolkit.py#L496)）。没有技能时模型看不到 `Skill` 工具。

3. **技能按工具组过滤，`basic` 永远包含。**
   `_get_available_skills` 使用 `groups_filter = ["basic"] + (groups or [])`（[`_toolkit.py:412`](agentscope/src/agentscope/tool/_toolkit.py#L412)）；停用某个组会同时隐藏该组的技能目录。但工具组不是安全边界：模型可调用 `reset_tools` 自行激活非 basic 组，且 schema 会列出所有非 basic 组的名称/描述。

4. **同名技能后者覆盖前者，并记录 warning。**
   [`_toolkit.py:419`](agentscope/src/agentscope/tool/_toolkit.py#L419) 起按遍历顺序写入 `OrderedDict`；重复名称会覆盖。

5. **加载器缓存按 `mtime` 失效。**
   `_load_single_skill` 用文件修改时间判断缓存是否有效（[`_local_loader.py:71`](agentscope/src/agentscope/skill/_local_loader.py#L71)）。如果内容变了但 mtime 没变（例如某些同步工具），会命中旧缓存。

6. **`scan_subdir` 默认关闭。**
   `LocalSkillLoader(directory, scan_subdir=False)` 默认只看目录本身；要扫描子目录必须显式打开（[`_local_loader.py:44`](agentscope/src/agentscope/skill/_local_loader.py#L44)）。

7. **`SkillViewer` 是只读、并发安全、状态注入工具。**
   类属性在 [`_skill.py:44`](agentscope/src/agentscope/tool/_builtin/_skill.py#L44) 起：`is_concurrency_safe=True`、`is_read_only=True`、`is_state_injected=True`；`check_permissions` 恒返回 `ALLOW`（[`_skill.py:79`](agentscope/src/agentscope/tool/_builtin/_skill.py#L79)）。但上游 deny/ask 规则仍可覆盖它。

8. **`SkillViewer` 只返回当前激活组里的技能。**
   它把 `_agent_state.tool_context.activated_groups` 传给 `_get_skills_method`（[`_skill.py:112`](agentscope/src/agentscope/tool/_builtin/_skill.py#L112)）；找不到返回 `SkillNotFoundError`。

9. **渐进式披露只延迟首次成本。**
   `SkillViewer` 返回完整 `markdown`（[`_skill.py:127`](agentscope/src/agentscope/tool/_builtin/_skill.py#L127)）；正文作为工具结果留在上下文，之后每个模型步都会携带，直到压缩。

10. **技能正文是信任边界。**
    技能可能来自本地上传、远程仓库或第三方市场。正文会原样进入模型上下文，具备指令注入能力。上传/归档接口只校验路径和文件结构，不审查语义；不要把不可信技能直接加载进高权限 Agent。

### 4. Side Effects（可观察副作用）

- **读文件系统**：`LocalSkillLoader.list_skills()` 会 `os.walk`（可选）并并发读取所有 `SKILL.md`（[`_local_loader.py:144`](agentscope/src/agentscope/skill/_local_loader.py#L144)、[`_local_loader.py:169`](agentscope/src/agentscope/skill/_local_loader.py#L169)）。每次调用都会重新发现 manifest。
- **改写系统提示**：`Agent._get_system_prompt` 把技能目录追加到 prompt（[`_agent.py:3348`](agentscope/src/agentscope/agent/_agent.py#L3348)）。
- **工具调用结果**：`Skill` 工具返回一个 `ToolChunk`，内容是一段 `TextBlock`（完整 Markdown），不是事件流。

### 5. Verification（验证锚点）

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/skill_loader_test.py tests/toolkit_skill_test.py
```

对应测试文件：

- [`tests/skill_loader_test.py`](agentscope/tests/skill_loader_test.py) —— 加载器、frontmatter、缓存、大小写
- [`tests/toolkit_skill_test.py`](agentscope/tests/toolkit_skill_test.py) —— 提示注入、`Skill` 工具、组过滤

> [`tests/workspace_skill_archive_test.py`](agentscope/tests/workspace_skill_archive_test.py) 验证的是 app/workspace 层的技能归档安装（zip/tar、路径穿越、大小限制），不是本模块的加载/注入行为。


<a id="part-contract-mcp"></a>

## Part 10 · 契约：mcp


> EGM Peanut。描述 `agentscope/src/agentscope/mcp/` 及其在 `tool` 中的适配层。
> 对应手册：[manual/04-mcp.md](#part-mcp)；仓库地图：[00-repo-map.md](#part-repo-map)。

### 1. 模块职责

MCP 模块把外部 MCP Server 的工具接入 AgentScope：

1. 用 `MCPClient` 管理连接（stdio / SSE / Streamable HTTP，stateful / stateless）。
2. 发现、缓存、过滤工具。
3. 把每个 MCP 工具包装成 `MCPTool`，使其满足 `ToolBase` 协议并进入 `Toolkit`。

公开入口见 [`mcp/__init__.py`](agentscope/src/agentscope/mcp/__init__.py#L1)。

### 2. Interface（公开接口）

| 符号 | 位置 | 说明 |
|---|---|---|
| `StdioMCPConfig` | [`mcp/_config.py:9`](agentscope/src/agentscope/mcp/_config.py#L9) | `command`、`args`、`env`、`cwd`、`encoding_error_handler` |
| `HttpMCPConfig` | [`mcp/_config.py:44`](agentscope/src/agentscope/mcp/_config.py#L44) | `url`、`headers`、`timeout` |
| `MCPClient` | [`mcp/_mcp_client.py:32`](agentscope/src/agentscope/mcp/_mcp_client.py#L32) | 统一客户端 |
| `MCPClient.connect` | [`_mcp_client.py:397`](agentscope/src/agentscope/mcp/_mcp_client.py#L397) | stateful 连接；stateless 为空操作 |
| `MCPClient.close` | [`_mcp_client.py:477`](agentscope/src/agentscope/mcp/_mcp_client.py#L477) | 关闭 stateful 连接 |
| `MCPClient.list_raw_tools` | [`_mcp_client.py:537`](agentscope/src/agentscope/mcp/_mcp_client.py#L537) | 返回过滤前的原始 `mcp.types.Tool` |
| `MCPClient.list_tools` | [`_mcp_client.py:618`](agentscope/src/agentscope/mcp/_mcp_client.py#L618) | 返回 `list[ToolBase]`，实际元素为 `MCPTool` |
| `MCPClient.get_tool` | [`_mcp_client.py:634`](agentscope/src/agentscope/mcp/_mcp_client.py#L634) | 按名称取单个 `MCPTool` |
| `MCPClient.set_runtime_headers` | [`_mcp_client.py:317`](agentscope/src/agentscope/mcp/_mcp_client.py#L317) | 仅 Streamable HTTP；热更新请求头 |
| `MCPTool` | [`tool/_adapters.py:236`](agentscope/src/agentscope/tool/_adapters.py#L236) | MCP 工具的 `ToolBase` 适配器 |
| `GatewayMCPClient` | [`workspace/_gateway_client.py:189`](agentscope/src/agentscope/workspace/_gateway_client.py#L189) | 沙箱网关客户端，继承 `MCPClient` |
| `GatewayMCPTool` | [`workspace/_gateway_client.py:57`](agentscope/src/agentscope/workspace/_gateway_client.py#L57) | 沙箱网关工具，实现 `ToolBase`，**不是** `MCPTool` 子类 |

#### 2.1 `MCPClient` 关键字段

| 字段 | 位置 | 语义 |
|---|---|---|
| `name` | [`_mcp_client.py:93`](agentscope/src/agentscope/mcp/_mcp_client.py#L93) | 服务器名；必须匹配 `[a-zA-Z0-9_-]+` |
| `is_stateful` | [`_mcp_client.py:98`](agentscope/src/agentscope/mcp/_mcp_client.py#L98) | 是否需要显式 `connect()` / `close()`；**属于客户端，不属于配置类** |
| `mcp_config` | [`_mcp_client.py:107`](agentscope/src/agentscope/mcp/_mcp_client.py#L107) | 以 `type` 为判别字段的联合类型 |
| `enable_tools` / `disable_tools` | [`_mcp_client.py:113`](agentscope/src/agentscope/mcp/_mcp_client.py#L113) | 工具白/黑名单，不能重叠 |
| `execution_timeout` | [`_mcp_client.py:122`](agentscope/src/agentscope/mcp/_mcp_client.py#L122) | 单次工具调用超时 |
| `stream_progress` | [`_mcp_client.py:125`](agentscope/src/agentscope/mcp/_mcp_client.py#L125) | 是否返回 progress 流 |
| `trust_annotations` | [`_mcp_client.py:134`](agentscope/src/agentscope/mcp/_mcp_client.py#L134) | 是否信任服务器的 `readOnlyHint` |

### 3. Invariants（必须保持的约束）

1. **`name` 必须是 `[a-zA-Z0-9_-]+`。**
   因为工具名会拼成 `mcp__{server}__{sanitized_tool}`，模型厂商对工具名有字符限制；非法名称在 `model_post_init` 直接 `ValueError`（[`_mcp_client.py:175`](agentscope/src/agentscope/mcp/_mcp_client.py#L175)）。

2. **STDIO 必须 stateful。**
   `stdio_mcp` + `is_stateful=False` 会在构造时被拒绝（[`_mcp_client.py:183`](agentscope/src/agentscope/mcp/_mcp_client.py#L183)）。

3. **stateful 客户端必须在进入 Toolkit 前连接。**
   `Toolkit.__init__` 检查每个 stateful MCP 的 `is_connected`，未连接就 `ValueError`（[`_toolkit.py:145`](agentscope/src/agentscope/tool/_toolkit.py#L145)）。

4. **传输方式由配置类型和 URL 路径决定。**
   - `stdio_mcp` → `stdio_client`（[`_mcp_client.py:217`](agentscope/src/agentscope/mcp/_mcp_client.py#L217)、[`_mcp_client.py:223`](agentscope/src/agentscope/mcp/_mcp_client.py#L223)）。
   - `http_mcp` 且路径以 `/sse` 或 `/messages/` 结尾 → `sse_client`（[`_mcp_client.py:277`](agentscope/src/agentscope/mcp/_mcp_client.py#L277)）。
   - 其余 `http_mcp` → Streamable HTTP（[`_mcp_client.py:286`](agentscope/src/agentscope/mcp/_mcp_client.py#L286)）。
   URL 推断只是兼容约定，不是协议保证。

5. **工具缓存会在两种情况下失效。**
   - 服务器发 `notifications/tools/list_changed`（[`_mcp_client.py:246`](agentscope/src/agentscope/mcp/_mcp_client.py#L246)）。
   - `set_runtime_headers` 改变了有效请求头（[`_mcp_client.py:393`](agentscope/src/agentscope/mcp/_mcp_client.py#L393)）。
   `_fetch_tools` 会在这两种 generation 变化时重试一次，仍变化则抛 `RuntimeError`（[`_mcp_client.py:592`](agentscope/src/agentscope/mcp/_mcp_client.py#L592)）。

6. **一个不可达的 MCP 不能拖垮整次回复。**
   `Toolkit._get_available_tools` 对 `client.list_tools()` 的异常只记录 warning 并跳过该服务器（[`_toolkit.py:535`](agentscope/src/agentscope/tool/_toolkit.py#L535)）。代价是该服务器的工具在本轮消失。

7. **`MCPTool` 禁止状态注入。**
   `is_state_injected=False`（[`_adapters.py:246`](agentscope/src/agentscope/tool/_adapters.py#L246)），避免把内部 `AgentState` 交给外部服务器。

8. **`MCPTool` 默认不并发。**
   `is_concurrency_safe=False`（[`_adapters.py:321`](agentscope/src/agentscope/tool/_adapters.py#L321)），因此 `_batch_tool_calls` 会把 MCP 工具放进顺序批。

9. **工具名会被消毒。**
   MCP 工具名里的非法字符替换为 `x`，最终名称是 `mcp__{server}__{sanitized_tool}`（[`_adapters.py:299`](agentscope/src/agentscope/tool/_adapters.py#L299)）。服务端调用仍用原始 `tool.name`。

10. **只读提示只对可信服务器生效。**
    MCP 服务器的注解是 `readOnlyHint`；`MCPTool` 内部字段是 `is_read_only`。只有 `trust_annotations=True` 时才把前者转成后者（[`_adapters.py:324`](agentscope/src/agentscope/tool/_adapters.py#L324)）；否则 MCP 工具默认 `ASK`（[`_adapters.py:358`](agentscope/src/agentscope/tool/_adapters.py#L358)）。

11. **最终权限由权限模式决定，不是无条件 ASK。**
    `MCPTool.check_permissions` 对非只读工具返回 `ASK`，但 `PermissionEngine` 会按模式分派（[`permission/_engine.py:104`](agentscope/src/agentscope/permission/_engine.py#L104)）：
    - `DEFAULT`：无 allow 规则时 `ASK`；
    - `ACCEPT_EDITS`：通常 `ASK`；
    - `EXPLORE`：无 deny/ask 规则时，非只读操作 `DENY`（[`_engine.py:288`](agentscope/src/agentscope/permission/_engine.py#L288)）；ask 规则可转为 `ASK`（[`_engine.py:259`](agentscope/src/agentscope/permission/_engine.py#L259)）；
    - `BYPASS`：`ALLOW`，除非命中 deny/ask 规则（[`_engine.py:485`](agentscope/src/agentscope/permission/_engine.py#L485)）；
    - `DONT_ASK`：无匹配 allow 规则时，`ASK` 转 `DENY`（[`_engine.py:583`](agentscope/src/agentscope/permission/_engine.py#L583)）；只读快速路径和 allow 规则仍可 `ALLOW`（[`_engine.py:550`](agentscope/src/agentscope/permission/_engine.py#L550)、[`_engine.py:576`](agentscope/src/agentscope/permission/_engine.py#L576)）。

12. **progress 是尽力而为，不是无损日志。**
    最多保留 1024 条待发 progress，溢出丢最旧的；最终结果单独发送（[`_adapters.py:419`](agentscope/src/agentscope/tool/_adapters.py#L419)）。

13. **事件转换不在 `Toolkit`。**
    `Toolkit.call_tool` 只 yield `ToolChunk` / `ToolResponse`（[`_toolkit.py:225`](agentscope/src/agentscope/tool/_toolkit.py#L225)）；转成 `ToolResult*Event` 的是 Agent 的 `_convert_tool_chunk_to_event`（[`_agent.py:4067`](agentscope/src/agentscope/agent/_agent.py#L4067)）。

14. **stateful 没有自动重连。**
    `MCPClient` 不提供健康检查或自动重连；生命周期任务异常后，`_is_connected` 不会自动复位，通常需要显式 `close()` 再 `connect()`（[`_mcp_client.py:397`](agentscope/src/agentscope/mcp/_mcp_client.py#L397)、[`_mcp_client.py:477`](agentscope/src/agentscope/mcp/_mcp_client.py#L477)）。

15. **MCP 内容处于信任边界之外。**
    服务器提供的工具描述、输入 schema、工具结果会原样进入模型上下文（[`_adapters.py:308`](agentscope/src/agentscope/tool/_adapters.py#L308)、[`_adapters.py:536`](agentscope/src/agentscope/tool/_adapters.py#L536)）。`trust_annotations=False` 只关闭 `readOnlyHint`，不审查内容；stdio 还会执行配置里的命令（[`mcp/_config.py:9`](agentscope/src/agentscope/mcp/_config.py#L9)）。

### 4. Side Effects（可观察副作用）

- **进程/网络**：stdio 会启动子进程；HTTP 会发起网络请求。
- **连接生命周期**：stateful 连接由后台 `_lifecycle_task` 持有（[`_mcp_client.py:426`](agentscope/src/agentscope/mcp/_mcp_client.py#L426)）。
- **缓存与每步发现**：`_cached_tools`、`_tool_list_generation`、`_runtime_headers_generation`；每个推理步的 `get_tool_schemas` 都会对激活组的 MCP 调 `list_tools()`，stateful 走 `cache_mode="refresh"`（[`_toolkit.py:526`](agentscope/src/agentscope/tool/_toolkit.py#L526)、[`_mcp_client.py:606`](agentscope/src/agentscope/mcp/_mcp_client.py#L606)）。
- **运行时请求头**：`set_runtime_headers` 会改 `_http_client.headers`（[`_mcp_client.py:392`](agentscope/src/agentscope/mcp/_mcp_client.py#L392)）。
- **工具结果**：`MCPTool._stream_call` 把 MCP 的 `TextContent` / 图片/音频/嵌入资源转成 AgentScope 的 `TextBlock` / `DataBlock`（[`_adapters.py:536`](agentscope/src/agentscope/tool/_adapters.py#L536)）。

### 5. Verification（验证锚点）

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/mcp_client_reconnect_test.py tests/mcp_client_list_changed_test.py \
       tests/mcp_streamable_http_client_test.py tests/mcp_sse_client_test.py \
       tests/mcp_progress_test.py tests/mcp_rename_test.py \
       tests/mcp_annotation_trust_test.py tests/mcp_tool_result_test.py \
       tests/mcp_runtime_headers_test.py tests/mcp_gateway_headers_discovery_test.py
```

对应测试文件：

- [`tests/mcp_client_reconnect_test.py`](agentscope/tests/mcp_client_reconnect_test.py)
- [`tests/mcp_client_list_changed_test.py`](agentscope/tests/mcp_client_list_changed_test.py)
- [`tests/mcp_streamable_http_client_test.py`](agentscope/tests/mcp_streamable_http_client_test.py)
- [`tests/mcp_sse_client_test.py`](agentscope/tests/mcp_sse_client_test.py)
- [`tests/mcp_progress_test.py`](agentscope/tests/mcp_progress_test.py)
- [`tests/mcp_rename_test.py`](agentscope/tests/mcp_rename_test.py)
- [`tests/mcp_annotation_trust_test.py`](agentscope/tests/mcp_annotation_trust_test.py)
- [`tests/mcp_tool_result_test.py`](agentscope/tests/mcp_tool_result_test.py)
- [`tests/mcp_runtime_headers_test.py`](agentscope/tests/mcp_runtime_headers_test.py)
- [`tests/mcp_gateway_headers_discovery_test.py`](agentscope/tests/mcp_gateway_headers_discovery_test.py)

MCP 测试可能依赖外部服务器、`npx`、网络或容器；以测试文件内的 skip 条件为准。


<a id="part-review"></a>

## Part 11 · Goldfish 评审报告


> 日期：2026-12-02。
> 评审对象：`_egm_docs/README.md`、`00-repo-map.md`、`contracts/{agent,middleware,skill,mcp}.md`、`manual/{01-agent-loop,02-middleware,03-skill,04-mcp}.md`。
> 方法：5 个新鲜上下文 Goldfish 评审员，分别从**代码准确性、可理解性、文档结构、技术写作、架构判断**五个角度评审；评审员只读，不修改文件。
> 结论：**无未解决的 blocker**。修订后所有相对链接与 `#L行号` 锚点均可解析；遗留项见 §5。

### 1. 评审发现总览

| 严重度 | 发现数 | 已修正 | 部分修正 | 遗留 |
|---|---|---|---|---|
| Blocker | 7 | 7 | 0 | 0 |
| Major | 24 | 19 | 5 | 0 |
| Minor | 30+ | 大部分 | 若干 | 见 §5 |

> 数量按去重后的独立问题估算；同一问题可能被多位评审员从不同角度提出。

### 2. Blocker 与修正

| # | 发现 | 来源 | 修正 |
|---|---|---|---|
| B1 | `README.md` 引用不存在的 `reviews/pilot-review.md`，目录树与磁盘不一致 | 结构 / 文风 / 代码 / 可理解性 | 已创建本文件；README 目录树已同步 |
| B2 | `manual/01` 把 `event/_event.py:69` 的 `EventBase` 误写成 `AgentEvent` 基类 | 代码准确性 | 已改为：`EventBase` 是基类（`:69`），`AgentEvent` 是联合类型别名（`:591`）；并补充“不要继承 `AgentEvent`” |
| B3 | `manual/04` 说 `Toolkit.call_tool` 把 `ToolChunk` 转成 `ToolResult*Event` | 代码准确性 | 已改为：`Toolkit.call_tool` 只 yield `ToolChunk`/`ToolResponse`；转换在 Agent 的 `_convert_tool_chunk_to_event`（`_agent.py:4067`） |
| B4 | `manual/04` 把 MCP 工具写成“无条件 ASK，每次都要用户确认” | 代码准确性 / 架构 | 已改为按 `PermissionMode` 的矩阵：`DEFAULT` ASK、`DONT_ASK` DENY、`BYPASS` ALLOW、`EXPLORE` 拒绝非只读 |
| B5 | 没有最小可运行骨架；配方默认读者已有可工作的 Agent | 可理解性 | 新增 [manual/00-quickstart.md](#part-quickstart)：安装、凭证、`Msg`/`UserMsg`、`Agent`、`reply`、`reply_stream`、`FunctionTool` |
| B6 | 多个配方缺少 import / 使用未定义符号，照抄会 `NameError` | 可理解性 | 配方已补 import；占位符（`db`、`MyTool`、`...`）已标注需替换 |
| B7 | HITL 从未展开；`Exit(exit_events=None)` 的“挂起”与“结束”没区分 | 可理解性 | 新增 [manual/01-agent-loop.md](#part-agent) §5：权限模式、挂起语义、`UserConfirmResultEvent` 恢复示例、中断、schema 忽略 |

### 3. Major 与修正

#### 3.1 结构调整

| 发现 | 修正 |
|---|---|
| 02-middleware 缺少“关键对象与职责”，章节模板与其余三章不一致 | 已补“关键对象与职责”表；核心槽位统一为“问题 → 图 → 对象 → 调用链/机制 → 配方 → 坑 → 测试 → 下一步”。02/03/04 保留机制深潜小节，因此顶层节数仍不完全相同 |
| 手册与契约零互链 | 每份手册末尾加“对应契约”；每份契约开头加“对应手册 / 仓库地图” |
| “中间件构造时分桶一次”只写在 agent 契约 | 已移入 [contracts/middleware.md](#part-contract-middleware) §3 第 2 条；agent 契约保留交叉引用 |
| 同一机制在契约与手册中重复表述 | 已把契约定位为权威表述；手册保留操作摘要并链接契约。仍有少量重复，见 §5 |
| Verification 命令与测试文件清单不一致 | agent/middleware/skill/mcp 四份契约的命令与清单已对齐；测试命令统一加 `cd agentscope` 前缀 |
| README 的 Phase 1 路线图与 repo-map 的 Phase 2 冲突 | 统一为：Phase 1 = 核心 SDK（不含 `app`）；Phase 2 = `app` + `examples`；README 与 repo-map 已同步 |
| EGM 映射表漏了 `Verification` | 已补 |

#### 3.2 事实与语义

| 发现 | 修正 |
|---|---|
| `_next_action` 被写成“模型决定下一步” | 已改为：模型产出文本/工具调用，`_next_action` 是确定性状态机 |
| agent 契约称“只负责编排”，低估职责 | 已改为“编排 + 运行时策略（权限、压缩、结构化输出、输入校验、事件/中断）” |
| 结构化输出不变量写成无条件 | 已限定“有 `structured_schema` 时”；无 schema 时按最终文本退出 |
| `_execute_tool_call` 路径缺 DENY / external 分支 | 已补四个出口：ASK、DENY、ALLOW+外部、ALLOW+本地 |
| HITL 恢复忽略新 `structured_schema` 未记录 | 已在 01 §4.3 / §5.2 记录 |
| MCP 状态表把 `is_stateful` 放在配置类上 | 已改为“`is_stateful` 是 `MCPClient` 字段”，配置类只列 command/args/url/headers/timeout |
| MCP 调用顺序图把权限画在模型选择工具之前 | 已拆成“装配期 / 运行期”两张图，运行期顺序为：模型返回 tool call → 权限 → `Toolkit.call_tool` → `MCPTool.call` |
| Skill 的 `scan_subdir` 示例会加载不到技能 | §5 与 §6.2 已改为 `LocalSkillLoader(..., scan_subdir=True)` 或单独注册子目录，并在示例后提示默认只扫根层 |
| 中间件 `setattr` 建议错误 | 已改为：钩子必须定义在类/子类上；实例级 `setattr` 无效；构造后修改类也要重建 Agent |
| 工具组被写成安全隔离 | 已改为“按需加载/节省上下文”；补充 `reset_tools` 会列出所有非 basic 组、模型可自行激活 |
| MCP 工具并发属性缺失 | 已补 `is_concurrency_safe=False`（`_adapters.py:321`），MCP 工具总是顺序执行 |
| stateful HTTP 配方缺 `close()` | 已补 `try/finally: await client.close()` |
| stdio 配方缺平台说明 | 已补 Node.js/npx 前置、Windows 路径示例 |
| 沙箱 MCP 被写成 `MCPTool` | 已改为点名 `GatewayMCPClient` / `GatewayMCPTool`，说明 `GatewayMCPTool` 不是 `MCPTool` 子类 |
| `AgentEvent` 表错误 | 同 B2 |
| `SkillViewer` 权限“永远 ALLOW” | 已限定：`SkillViewer.check_permissions` 恒 ALLOW，但上游 deny/ask 规则可覆盖 |
| `ContentBlockedError` 处理被合并成一句 | 已按源码拆成三种情况：`partial_output`/`requires_review`、非输出阶段、输出阶段无部分输出 |
| `list_tools` 返回类型写成 `list[MCPTool]` | 已改为 `list[ToolBase]`（实际元素为 `MCPTool`） |
| `readOnlyHint` / `read_only_hint` 混用 | 已说明前者是 MCP 服务器注解，后者是内部字段 |
| `agent_config_grouping_test.py` 被当作 agent 测试 | 已从 agent 契约移除，并注明它属于 app 存储层 |
| `workspace_skill_archive_test.py` 被当作 skill 模块测试 | 已标注为 app/workspace 层的技能归档安装测试 |
| 259 个“测试文件”含辅助模块 | 已改为“259 个 `*.py` 文件（含测试与辅助模块）” |
| “8 个后端子包”表述不准 | 已改为“7 个后端子包 + Local 实现” |
| repo-map 对 `app` 体量的判断不公平 | 已改为 SDK/服务层分层取舍：列出 `app` 提供的会话锁、持久化、鉴权、渠道、调度等能力，以及 SDK-only 需自建的清单 |
| repo-map 缺并发、MCP 生命周期、信任边界、每步发现成本 | 已新增 §6“运行时约束”，覆盖并发、中间件状态、MCP 生命周期、信任边界、每步发现成本 |

#### 3.3 可理解性补充

| 发现 | 修正 |
|---|---|
| 没有最小运行骨架 | 新增 `00-quickstart.md` |
| Tool 协议没有最小定义 | 新增 `00-quickstart.md` §6 与 `01-agent-loop.md` §6.7：`ToolBase` 字段 + `FunctionTool` 示例 |
| 事件分类缺失、`reply_stream` 无消费示例 | `01-agent-loop.md` §3.1 增加事件分类表与最小消费示例 |
| `ReAct`、`SSE`、`Streamable HTTP`、`frontmatter` 未定义 | README 增加术语表；01/04 首次出现处给出定义 |
| `offloader` / `workspace` 未解释 | repo-map §2/§3 说明 `workspace` 是沙箱抽象；01 与 04 标明 offloader 是可选的上下文卸载接口，Pilot 不展开 |
| 工具组如何激活未说明 | 03 §6.3、04 §5.4 补充 `reset_tools` 元工具及其 schema 行为 |
| HITL 恢复示例缺失 | 01 §5.2 给出完整的 `UserConfirmResultEvent` + `ConfirmResult` + `ToolCallBlock` 示例 |

### 4. 校验结果

- **链接与行号**：机器检查通过——所有相对链接存在，所有 `#L<行号>` 不超过目标文件行数。
- **语义锚点**：对代码准确性评审点名的偏移锚点做了逐条修正（如 `_agent.py:998`、`:1194`、`:3728`、`_local_loader.py:95`、`_tool_group.py:89`、`_mcp_client.py:223`、`_adapters.py:419`、`_mcp_client.py:392`、`_model_router.py:155`）。
- **测试锚点**：四份契约的 pytest 命令与文件清单已对齐；`agent_config_grouping_test.py` 与 `workspace_skill_archive_test.py` 的模块归属已调整。
- **安全语义**：MCP 权限矩阵、信任边界、stdio 命令执行、Skill 指令注入面已写入手册与契约。

### 5. 遗留项与 Phase 1 建议

以下不是 blocker，但在进入 Phase 1 前应逐步处理：

1. **术语逐篇统一**：README 已有术语表，但正文仍有 `Skill/技能`、`system prompt/系统提示`、`workspace/沙箱` 混用。建议 Phase 1 做一次全量术语替换。
2. **语气统一**：部分口语化表达（“塞进”“跑在”“挂了”）仍在 03/04 少量出现；契约与手册的语气尚未完全一致。
3. **重复表述**：契约是权威表述，手册保留操作摘要；但 `on_acting` 边界、`ReplyEndEvent` 吞事件、MCP 不可达跳过等规则仍在多处出现。Phase 1 可统一为“手册只写场景差异 + 链接契约条目”。
4. **章节模板未完全一致**：02/03/04 为机制深潜保留了额外 H2（如“中间件状态放在哪里”“生命周期与失败语义”），与 01 的 8 节模板不完全相同。若要求严格统一，可在 Phase 1 决定“模板槽位 + 可选深潜节”的固定写法。
5. **文件级链接行号**：README 约定允许文件级链接省略行号；若团队要求所有源码链接都带行号，需要再统一一轮。
6. **`app` 与 `examples` 未覆盖**：Pilot 只覆盖四个模块；服务层（65k 行）与 11 个示例的映射是 Phase 2 的主体。
7. **Drift Report 未跑**：本次只做了人工/评审员核对与机器链接检查；正式发布前建议跑 `egm-drift-report`，对契约与源码做逐条一致性检查。

### 6. 总体判断

修订后的 Pilot 已经达到“可读、可跳转、可照着做最小示例”的水平：

- 四条主链路（Agent 循环、中间件、Skill、MCP）都有真实源码锚点；
- 权限模式、HITL、并发、MCP 生命周期、信任边界等关键约束已写入；
- 所有配方都有 import 或明确的占位符说明；
- 遗留问题主要是术语/语气/重复表述的打磨，以及 Phase 2 的服务层覆盖。

建议以本 Pilot 的格式为模板进入 Phase 1，但在写 `app` 之前先完成一次术语统一和 `egm-drift-report`，避免把风格问题放大到 226 个文件的服务层章节。

### 7. 第二轮复审（新手可执行性）

第二轮只复核修订点，发现 2 个新的 blocker，均已修正：

| 发现 | 修正 |
|---|---|
| HITL 恢复示例用 `<pending tool call id>` 和硬编码 `ToolCallBlock`，读者拿不到 pending call；且 `ConfirmResult.tool_call` 会覆盖挂起调用的 `name`/`input` | [manual/01-agent-loop.md](#part-agent) §5.2 改为 `reply_stream` 捕获 `RequireUserConfirmEvent`，用 `event.tool_calls[0]` 原样构造 `ConfirmResult`；补“修改 `tool_call` 等于改命令”的警告 |
| quickstart 用 `Bash` 跑“列文件”，Windows 上 `dir` 触发 `ASK`，`reply` 返回等待消息，脚本没有确认入口 | [manual/00-quickstart.md](#part-quickstart) §4 改为无工具 `Toolkit()` + 简单提示；`Bash`/Windows 注意事项放入说明，工具调用与确认指向 01 §5 |
| 安装缺 `uv`/venv/回退方案 | 00-quickstart §2 补 `pip install uv`、`uv venv`、Windows/macOS 激活、`python -m venv` 回退 |
| Skill §6.3 丢弃 Toolkit | [manual/03-skill.md](#part-skill) §6.3 改为 `toolkit = Toolkit(...)` + `agent = Agent(..., toolkit=toolkit)` |
| 02 §8 多条配方不自包含 | [manual/02-middleware.md](#part-middleware) §8 补 import 与最小骨架；`MyTool`/`"text"` 标注为占位符/工具特有输入 |
| quickstart 对 `is_read_only=True` 的权限描述错误 | 改为“非只读默认 `ASK`；只读快速路径自动 `ALLOW`” |
| 04 §8.8 指向不存在的 Phase 1 章节 | [manual/04-mcp.md](#part-mcp) §8.8 标注“Phase 1 预留，不是可运行配方” |
| 04 §8.1 Windows 路径写死 | 改为 `sys.platform` 选择路径，并补 Windows `npx` shim 说明 |
| quickstart 缺 DashScope key 入口/OpenAI 替代 | 补控制台链接与模型/凭证 `__init__.py` 指针 |

第二轮复核确认通过：README 目录树/Phase 划分、quickstart import、01 §5 的“挂起/结束/schema”说明。

### 8. 第三轮复审（代码准确性）

第三轮只核对修订点，**未发现新的 blocker**；3 个 major 与 3 个 minor 已修正：

| 发现 | 修正 |
|---|---|
| 结构化输出宽限耗尽被不变量写成不存在 | [contracts/agent.md](#part-contract-agent) §3 第 8 条与 [manual/01-agent-loop.md](#part-agent) §4.4 补 `EXCEED_MAX_ITERS` 分支（`_agent.py:3750`、`:3773`） |
| `DONT_ASK` 下 MCP 工具被写成“直接不可用” | [manual/04-mcp.md](#part-mcp) §5.5 与 [contracts/mcp.md](#part-contract-mcp) 第 11 条补“无匹配 allow 规则时”；只读快速路径与 allow 规则仍可用 |
| `DONT_ASK` 权限表漏工作目录编辑/allow 规则出口 | [manual/01-agent-loop.md](#part-agent) §5.1 补工作目录自动允许、allow 规则、只读路径 |
| `EXPLORE` 的 ask 规则优先级 | 01 / 04 / contracts/mcp 补“无 deny/ask 规则时”，并注明 ask 规则可把只读调用转为 `ASK` |
| quickstart 的 `Bash`/`FunctionTool` 权限说明 | 改为“非只读命令/工具才确认”；说明 `ls`/`find` 与 `is_read_only=True` 会走只读快速路径自动 `ALLOW` |
| contracts/mcp 两处行号锚点 | `DONT_ASK` 改 `:583` / `:550` / `:576`；stateful 的 `cache_mode` 改 `:606` |

第三轮核对通过项：quickstart 导入、HITL 全链路、§4.6 四个出口、02/03 的 `setattr`/`scan_subdir`、04 的并发/生命周期/网关类型、四份契约的测试清单。

### 9. 冻结结论

截至第三轮，**未发现未解决的 blocker**；3 个 major 与 3 个 minor 已修正。Pilot 文档可进入冻结，遗留的术语/语气/重复表述问题见 §5，建议在 Phase 1 开始前统一处理一次。



