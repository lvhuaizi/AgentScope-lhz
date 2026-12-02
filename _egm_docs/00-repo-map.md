# AgentScope 仓库全景

> 快照：2026-12-02。路径相对于本文件；规模按当前工作区 `*.py` 文件行数统计（含空行与注释）。
> 先跑通最小示例：[manual/00-quickstart.md](manual/00-quickstart.md)。

## 1. 一句话定位

AgentScope 2.0 是阿里通义实验室 SysML 团队维护的多智能体平台：上层的 `agentscope` SDK 负责“拼装智能体”，下层的 `app` 负责把智能体变成可部署的服务（HTTP/Web UI/多渠道/实时语音）。

核心设计取向写在 [README_zh.md:64](../agentscope/README_zh.md#L64)：**发挥模型的推理与工具调用能力，而不是用严格提示词和固化编排束缚模型。**

**成熟度**：`pyproject.toml` 的 classifier 是 `Development Status :: 4 - Beta`（[`pyproject.toml:12`](../agentscope/pyproject.toml#L12)）；README 把实时语音和 SOP 标为 `实验性`（[`README_zh.md:76`](../agentscope/README_zh.md#L76)、[`README_zh.md:84`](../agentscope/README_zh.md#L84)）。“生产级”是官方定位，不等于每个子系统都已 GA。

## 2. 目录边界：哪些是核心、文档、Demo

| 目录 | 角色 | 是否核心 | 规模 / 说明 |
|---|---|---|---|
| [src/agentscope/](../agentscope/src/agentscope) | SDK + 服务端实现 | **核心** | 27 个子包，Python 代码约 **146,821 行** |
| [src/agentscope/app/](../agentscope/src/agentscope/app) | Agent Service（FastAPI、路由、渠道、存储） | **核心（服务层）** | 226 个文件 / **65,482 行**，占核心代码约 **44.6%** |
| [examples/](../agentscope/examples) | 11 个可运行场景 Demo | Demo | agent_service、console、rag、realtime、workspace、pipeline 等 |
| [tests/](../agentscope/tests) | 单元 + 集成测试 | 验证资产 | **259** 个 `*.py` 文件（含测试与辅助模块） |
| [docs/](../agentscope/docs) | 发布说明 / 路线图 | 文档（很薄） | 只有 `NEWS.md`、`NEWS_zh.md`、`changelog.md`、`roadmap.md`；架构文档在 docs.agentscope.io |
| [scripts/](../agentscope/scripts) | 辅助脚本 | 工具 | 例如 `model_examples` |
| [.github/](../agentscope/.github) | CI、Issue/PR 模板、代码评审规范 | 治理 | [copilot-instructions.md](../agentscope/.github/copilot-instructions.md) 是重要开发范式来源 |
| [assets/](../agentscope/assets) | 图片等静态资源 | 非代码 | — |

**关键判断**：`app` 不是“附带的小服务”，它本身就是一个大子系统；读仓库时不要把 `src/agentscope` 当成一个同质的 SDK。

## 3. 核心代码分层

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

## 4. 主要应用场景 → 代码与示例

| 场景 | 成熟度 | 内核入口 | 示例 |
|---|---|---|---|
| 单智能体 SDK（ReAct、工具、结构化输出、中断恢复） | 核心 | [Agent](../agentscope/src/agentscope/agent/_agent.py#L134)、[Toolkit](../agentscope/src/agentscope/tool/_toolkit.py#L66) | [examples/console](../agentscope/examples/console/README.md) |
| 终端 / TUI 交互 | 核心 | `console`、`tui` | [examples/tui](../agentscope/examples/tui/README.md) |
| Agent Service + Web UI | Beta | `app`、`channel` | [examples/agent_service](../agentscope/examples/agent_service/README.md)、[examples/web_ui](../agentscope/examples/web_ui/frontend/README.md) |
| 多渠道（飞书 / Discord / 钉钉） | Beta | `app/channel` | — |
| A2A 多智能体互操作 | 核心 | `agent/_a2a_agent.py`、`state/_a2a_state.py` | [examples/a2a](../agentscope/examples/a2a/README.md) |
| 长期记忆（Agentic Memory / ReMe / Mem0） | 核心 | `middleware/_longterm_memory` | [examples/long_term_memory](../agentscope/examples/long_term_memory/agentic_memory/README.md) |
| RAG 知识库 | 核心 | `rag`、`middleware/_rag.py` | [examples/rag](../agentscope/examples/rag/README.md) |
| 实时语音（WebRTC） | **实验性** | `realtime`、`agent/_realtime` | [examples/realtime](../agentscope/examples/realtime/README.md) |
| 沙箱化代码执行 | 核心 | `workspace` | [examples/workspace](../agentscope/examples/workspace/apple-container-workspace.md) |
| Pipeline / SOP | SOP **实验性** | `pipeline`、`sop` | [examples/pipeline/goal](../agentscope/examples/pipeline/goal/README.md) |
| 可观测性 | 核心 | `middleware/_tracing` | [examples/mlflow](../agentscope/examples/mlflow/README.md) |

## 5. 开发范式（源码可验证）

### 5.1 组合式架构，而不是固化编排

`Agent` 的构造参数就是组合根：[`Agent.__init__`](../agentscope/src/agentscope/agent/_agent.py#L137) 接收 `model`、`toolkit`、`middlewares`、`state`、`offloader` 和四个配置对象。框架不规定“必须先规划再调用”：模型通过推理产出文本/工具调用，`_next_action` 这个确定性状态机根据工具调用状态、结构化输出状态和迭代数决定下一步（[`_next_action`](../agentscope/src/agentscope/agent/_agent.py#L3670)）。

### 5.2 适配器模式贯穿所有外部依赖

- 模型：`model/_base.py` + 每个厂商一个子包；模型元数据放在 `_models/*.yaml`。
- 格式化：`formatter/` 按厂商拆分。
- MCP：`MCPClient` 统一 stdio / SSE / Streamable HTTP 三种传输（[`MCPClient`](../agentscope/src/agentscope/mcp/_mcp_client.py#L32)）。
- 沙箱：`workspace/_base.py` + 7 个后端子包 + Local 实现。

### 5.3 工具、Skill、MCP 统一成“工具组”

[`ToolGroup`](../agentscope/src/agentscope/tool/_tool_group.py#L10) 同时持有 `tools`、`skills_or_loaders`、`mcps`；模型通过内置 `reset_tools` 工具自行激活/停用工具组（[`ResetTools`](../agentscope/src/agentscope/tool/_builtin/_meta.py#L21)）。这是一种“把工具治理交给模型”的设计，也意味着**组不是权限边界**：`reset_tools` 的 schema 会列出所有非 basic 组，模型可以激活它们。

### 5.4 渐进式披露（Progressive Disclosure）

- Skill 只在 system prompt 里放“名称 + 描述 + 目录”（[`get_skill_instructions`](../agentscope/src/agentscope/tool/_toolkit.py#L431)），完整 Markdown 要等模型调用 `Skill` 工具才返回（[`SkillViewer.call`](../agentscope/src/agentscope/tool/_builtin/_skill.py#L90)）。
- 工具 schema 只包含当前激活的工具组，加上按条件出现的 `reset_tools` / `Skill` 内置工具（[`get_tool_schemas`](../agentscope/src/agentscope/tool/_toolkit.py#L171)、[`_get_available_tools`](../agentscope/src/agentscope/tool/_toolkit.py#L473)）。
- 注意：这只延迟“首次注入成本”。技能正文一旦加载，会留在上下文直到压缩。

### 5.5 懒加载与可选依赖

[`.github/copilot-instructions.md:10`](../agentscope/.github/copilot-instructions.md#L10) 明确要求：**非 `pyproject.toml` 核心依赖的第三方库，必须在用到处导入，不要在文件顶部集中导入**；需要基类时用工厂模式延迟导入。`pyproject.toml` 也把模型、服务、存储、渠道、沙箱等拆成 extras（[`pyproject.toml:55`](../agentscope/pyproject.toml#L55)）。

### 5.6 私有模块 + `__init__.py` 控制公开 API

[`.github/copilot-instructions.md:27`](../agentscope/.github/copilot-instructions.md#L27)：`src/agentscope` 下的 Python 文件统一 `_` 前缀，对外暴露由 `__init__.py` 控制；内部类/函数也要 `_` 前缀。看代码时先看 `__init__.py` 的 `__all__`，再看 `_` 实现。

### 5.7 异步流式 + 事件

Agent 的公开入口是 `reply_stream`（[`reply_stream`](../agentscope/src/agentscope/agent/_agent.py#L283)），内部通过 `AsyncGenerator` 产出 `AgentEvent`；工具执行也统一成 `ToolChunk` 流（[`Toolkit.call_tool`](../agentscope/src/agentscope/tool/_toolkit.py#L225)）。

### 5.8 测试镜像源码，整结构断言

[`.github/copilot-instructions.md:37`](../agentscope/.github/copilot-instructions.md#L37)：新功能必须有单元测试；测试断言要比较**整个数据结构**，不要只挑字段；随机字段用 `tests/utils.py` 的 `AnyString` / `AnyValue`。测试目录按模块命名（如 `middleware_budget_test.py`、`skill_loader_test.py`、`mcp_client_reconnect_test.py`），但不是严格一一对应。

### 5.9 工程约束

- 文档字符串必须英文、完整、reStructuredText 风格（[`.github/copilot-instructions.md:45`](../agentscope/.github/copilot-instructions.md#L45)）。
- Conventional Commits，PR 标题 `feat(scope): description`（[`.github/copilot-instructions.md:91`](../agentscope/.github/copilot-instructions.md#L91)）。
- `pre-commit` 严格执行；禁止文件级跳过检查（[`.github/copilot-instructions.md:84`](../agentscope/.github/copilot-instructions.md#L84)）。

## 6. 运行时约束（选型前必读）

### 6.1 并发

`Agent` 实例**不是并发安全的**。`_reply_impl` 直接改写共享的 `state.reply_context`、`cur_iter` 和 `context`（[`_agent.py:1138`](../agentscope/src/agentscope/agent/_agent.py#L1138)、[`_agent.py:1301`](../agentscope/src/agentscope/agent/_agent.py#L1301)），循环本身没有锁。同一 Agent 上并发 `reply()` 会互相覆盖。

服务层的做法是按 session 加分布式锁，串行化同一会话的运行（[`app/_service/_chat.py:1270`](../agentscope/src/agentscope/app/_service/_chat.py#L1270)）。SDK 直接用于多用户服务时，需要自己实现“一个 Agent/一个会话同时只有一个活跃回复”。

### 6.2 中间件状态

中间件实例可能被多个 Agent 共享。内置预算中间件把自己设计成“实例无状态”，状态按 `get_middleware_key()` 放进 `agent.state.middle_context`（[`_budget.py:81`](../agentscope/src/agentscope/middleware/_budget.py#L81)）。自定义中间件如果在 `__init__` 里存可变状态，要确认它不会被并发/多 Agent 复用。

### 6.3 MCP 生命周期

`MCPClient` 没有自动重连或健康检查。stateful 连接由后台 `_lifecycle_task` 持有；异常退出后 `_is_connected` 不会自动复位，通常需要显式 `close()` 再 `connect()`（[`_mcp_client.py:397`](../agentscope/src/agentscope/mcp/_mcp_client.py#L397)、[`_mcp_client.py:477`](../agentscope/src/agentscope/mcp/_mcp_client.py#L477)）。`list_tools` 失败时 `Toolkit` 只记录 warning 并跳过，该服务器的工具会在本轮消失（[`_toolkit.py:535`](../agentscope/src/agentscope/tool/_toolkit.py#L535)）。

### 6.4 信任边界

- MCP 服务器提供的工具描述、schema、结果会原样进入模型上下文；`trust_annotations=False` 只关闭 `readOnlyHint`，不审查内容。
- Skill 正文同样是指令注入面；上传/远程技能不应直接进入高权限 Agent。
- stdio MCP 会执行配置里的命令；如果配置来自 Hub 卡片或用户输入，等于远程指定本地命令执行。

### 6.5 每步发现成本

每个推理步都会重新生成系统提示和工具 schema：Skill 侧会重新发现 manifest（`scan_subdir=True` 时 `os.walk`），MCP 侧会对每个激活组调 `list_tools()`，stateful 走 `cache_mode="refresh"`（[`_agent.py:3348`](../agentscope/src/agentscope/agent/_agent.py#L3348)、[`_toolkit.py:526`](../agentscope/src/agentscope/tool/_toolkit.py#L526)、[`_mcp_client.py:602`](../agentscope/src/agentscope/mcp/_mcp_client.py#L602)）。技能树或 MCP 数量大时，这是固定延迟。

## 7. 短板与取舍（初步，Phase 1 逐条验证）

1. **SDK 与服务层分层，而不是单纯“服务层膨胀”**：`app` 65,482 行 / 226 个文件，确实占核心代码 44.6%，但它提供的是 SDK 没有的生产能力：会话锁、持久化、鉴权/租户、渠道接入、调度、Hub、WebRTC。只用 SDK 需要自建这些能力；不能简单说“跳过 app 就行”。
2. **本地架构文档缺失**：`docs/` 只有发布说明和路线图，没有“模块边界 / 调用链 / 扩展点”文档；架构说明主要在外部站点，存在与代码漂移的风险。
3. **可选依赖与后端矩阵大**：`pyproject.toml` 的 extras 覆盖模型、服务、存储、渠道、工作空间、实时语音等；`workspace` 有 7 个后端子包 + Local 实现，测试与维护成本高。
4. **测试矩阵重**：259 个 `*.py` 文件（含辅助模块），其中包含 A2A、MCP、各沙箱后端、实时语音等集成型测试；本地全量跑通需要外部服务或容器环境。
5. **跨平台差异**：Apple Container 仅 macOS，Bubblewrap 仅 Linux；Windows 主要走 Local/PowerShell 路径。文档需要明确“哪些能力在哪个平台可用”。
6. **`skill` 模块很小但机制隐蔽**：`skill` 只有 232 行，真正的执行发生在 `Toolkit` 的提示注入 + `SkillViewer` 工具 + `Agent._get_system_prompt` 三处；只看 `skill/` 目录会误以为它是个独立运行时。
7. **中间件“构造时分桶一次”是设计取舍**：源码注释明确 `(only once)`（[`_agent.py:237`](../agentscope/src/agentscope/agent/_agent.py#L237)），换来确定顺序和低开销；代价是运行中不能动态替换中间件。不是缺陷，但使用时要重建 Agent。
8. **MCP 状态语义部分类型化、部分启发式**：`is_stateful` 是带描述的类型字段，stdio 必须 stateful 也在构造时校验（[`_mcp_client.py:98`](../agentscope/src/agentscope/mcp/_mcp_client.py#L98)、[`_mcp_client.py:183`](../agentscope/src/agentscope/mcp/_mcp_client.py#L183)）；真正未类型化的是 SSE/Streamable HTTP 靠 URL 路径推断（[`_mcp_client.py:277`](../agentscope/src/agentscope/mcp/_mcp_client.py#L277)）。
9. **成熟度不均**：核心 SDK 稳定，Service 是 Beta，实时语音/SOP 标为实验性；选型时不要把“官方定位 production-ready”当成所有子系统的 GA 承诺。
10. **Agent 并发约束容易被忽略**：SDK 不提供锁，文档/示例如果直接放进多用户服务，会出现回复上下文互相覆盖。

## 8. 推荐阅读顺序

1. **先跑通**：[manual/00-quickstart.md](manual/00-quickstart.md)。
2. **再建立循环模型**：[manual/01-agent-loop.md](manual/01-agent-loop.md) —— 看懂 `reply` → `_reply_impl` → `_next_action` → `_reasoning` / `_acting`。
3. **再看横向扩展**：[manual/02-middleware.md](manual/02-middleware.md) —— 理解为什么大多数能力扩展不需要改 `Agent`。
4. **再看两个“外部能力接入”范例**：[manual/03-skill.md](manual/03-skill.md)（本地知识/流程）和 [manual/04-mcp.md](manual/04-mcp.md)（外部工具协议）。
5. **最后进服务层**：Phase 2 的 `app` 章节，按 `router → service → channel → storage → message_bus` 的顺序读。

> 本页只回答“仓库长什么样”。每条结论的源码依据见各模块契约与手册；标为“初步”的条目会在 Phase 1 用源码逐条复核。
