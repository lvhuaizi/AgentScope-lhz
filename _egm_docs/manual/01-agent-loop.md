# 01 · Agent 与 ReAct 循环

> 目标：读完这一章，你能准确回答“一次 `agent.reply()` 到底发生了什么”，并知道改循环、改输入、改工具执行、改模型调用时该动哪里。
> 前置：先跑通 [00-quickstart.md](00-quickstart.md) 的最小示例。

## 1. 本章解决什么问题

先定义三个词：

- **ReAct 循环**：模型先推理（Reasoning），产出文本或工具调用；框架执行工具（Acting），把结果写回上下文；模型再基于结果推理，直到没有工具要执行、或达到退出条件。
- **Tool（工具）**：模型可调用的能力单元，暴露 `name`、`description`、`input_schema` 和一个 `call` 实现。最小定义见 §6.7。
- **Event（事件）**：Agent 在一次回复中向外流式推送的状态变化，例如文本增量、工具调用开始/结束、需要用户确认。事件基类是 `EventBase`，`AgentEvent` 是联合类型别名（[`event/_event.py:69`](../../agentscope/src/agentscope/event/_event.py#L69)、[`event/_event.py:591`](../../agentscope/src/agentscope/event/_event.py#L591)）。

`Agent` 把这些部件组合起来：模型、工具、中间件、状态、事件。理解它的关键是 **`_reply_impl` 里的那个 `while True`**：每一轮先由 `_next_action` 这个确定性状态机决定“继续推理 / 执行工具 / 结束”，再由对应分支执行。

> 注意：决定下一步的是 **代码里的状态机**，不是模型。模型只负责在推理阶段产出文本和工具调用；`_next_action` 根据最后一条消息、工具调用状态、结构化输出状态和迭代数返回 `Reasoning` / `Acting` / `Exit`（[`_next_action`](../../agentscope/src/agentscope/agent/_agent.py#L3670)）。

## 2. 一张图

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

## 3. 关键对象与事件

| 对象 | 位置 | 职责 |
|---|---|---|
| `Agent` | [`_agent.py:134`](../../agentscope/src/agentscope/agent/_agent.py#L134) | 编排入口，持有 model/toolkit/middlewares/state |
| `AgentState` | [`state/_state.py:226`](../../agentscope/src/agentscope/state/_state.py#L226) | 可持久化的会话状态 |
| `_next_action` | [`_agent.py:3670`](../../agentscope/src/agentscope/agent/_agent.py#L3670) | 只读决策：`Reasoning` / `Acting` / `Exit` |
| `Reasoning` / `Acting` / `Exit` | [`agent/_utils.py:26`](../../agentscope/src/agentscope/agent/_utils.py#L26) | 决策结果的数据类 |
| `Toolkit` | [`tool/_toolkit.py:66`](../../agentscope/src/agentscope/tool/_toolkit.py#L66) | 工具注册、schema、调用、MCP/Skill 汇总 |
| `MiddlewareBase` | [`middleware/_base.py:13`](../../agentscope/src/agentscope/middleware/_base.py#L13) | 七段钩子 |
| `EventBase` | [`event/_event.py:69`](../../agentscope/src/agentscope/event/_event.py#L69) | 事件基类 |
| `AgentEvent` | [`event/_event.py:591`](../../agentscope/src/agentscope/event/_event.py#L591) | 联合类型别名，不是可继承的类 |

### 3.1 事件分类

| 类别 | 事件 | 位置 |
|---|---|---|
| 回复边界 | `ReplyStartEvent` / `ReplyEndEvent` | [`82`](../../agentscope/src/agentscope/event/_event.py#L82) / [`111`](../../agentscope/src/agentscope/event/_event.py#L111) |
| 模型调用 | `ModelCallStartEvent` / `ModelCallEndEvent` | [`127`](../../agentscope/src/agentscope/event/_event.py#L127) / [`138`](../../agentscope/src/agentscope/event/_event.py#L138) |
| 文本/思考/数据块 | `TextBlock*` / `ThinkingBlock*` / `DataBlock*` | [`159`](../../agentscope/src/agentscope/event/_event.py#L159) 起 |
| 工具调用 | `ToolCallStartEvent` / `ToolCallDeltaEvent` / `ToolCallEndEvent` | [`313`](../../agentscope/src/agentscope/event/_event.py#L313) / [`326`](../../agentscope/src/agentscope/event/_event.py#L326) / [`339`](../../agentscope/src/agentscope/event/_event.py#L339) |
| 工具结果 | `ToolResultStartEvent` / `ToolResultTextDeltaEvent` / `ToolResultDataDeltaEvent` / `ToolResultEndEvent` | [`350`](../../agentscope/src/agentscope/event/_event.py#L350) / [`363`](../../agentscope/src/agentscope/event/_event.py#L363) / [`378`](../../agentscope/src/agentscope/event/_event.py#L378) / [`412`](../../agentscope/src/agentscope/event/_event.py#L412) |
| HITL | `RequireUserConfirmEvent` / `RequireExternalExecutionEvent` / `UserConfirmResultEvent` / `UserInterruptEvent` / `ExternalExecutionResultEvent` | [`446`](../../agentscope/src/agentscope/event/_event.py#L446) / [`459`](../../agentscope/src/agentscope/event/_event.py#L459) / [`486`](../../agentscope/src/agentscope/event/_event.py#L486) / [`499`](../../agentscope/src/agentscope/event/_event.py#L499) / [`526`](../../agentscope/src/agentscope/event/_event.py#L526) |
| 自定义/超限 | `CustomEvent` / `ExceedMaxItersEvent`（已弃用） | [`539`](../../agentscope/src/agentscope/event/_event.py#L539) / [`434`](../../agentscope/src/agentscope/event/_event.py#L434) |

最小消费方式：

```python
from agentscope.event import ReplyEndEvent, TextBlockDeltaEvent

async for event in agent.reply_stream(msg, yield_final_msg=True):
    if isinstance(event, TextBlockDeltaEvent):
        print(event.delta, end="")
    elif isinstance(event, ReplyEndEvent):
        break
```

## 4. 调用链：一次 `reply()` 的完整路径

### 4.1 入口：`reply` / `reply_stream`

- [`reply_stream`](../../agentscope/src/agentscope/agent/_agent.py#L283) 把 `_reply` 的产出转发给调用方，但在 `yield_final_msg=False`（默认）时**过滤掉最终 `Msg`**（[`_agent.py:319`](../../agentscope/src/agentscope/agent/_agent.py#L319)）。
- [`reply`](../../agentscope/src/agentscope/agent/_agent.py#L327) 消费整条流，返回最后一个 `Msg`。

> 需要拿最终消息（尤其是结构化输出）时，用 `reply(...)` 或 `reply_stream(..., yield_final_msg=True)`。

### 4.2 `_reply`：挂上 `on_reply` 中间件

[`_reply`](../../agentscope/src/agentscope/agent/_agent.py#L923)：

1. 没有 `on_reply` 中间件时，直接跑 `_reply_impl`。
2. 否则构造洋葱链，每个中间件都可以在 `next_handler()` 前后加逻辑，甚至吞掉事件。

关键细节：`_receive_reply_end` 初始为 `False`（[`_agent.py:994`](../../agentscope/src/agentscope/agent/_agent.py#L994)），只有在收到 `ReplyEndEvent` 时才置真（[`_agent.py:998`](../../agentscope/src/agentscope/agent/_agent.py#L998)）。这就是“中间件可以吞掉结束事件、强制再来一轮”的机制。

### 4.3 `_reply_impl`：输入分流与循环

[`_reply_impl`](../../agentscope/src/agentscope/agent/_agent.py#L1060) 按顺序做：

1. **输入分流**（[`_agent.py:1084`](../../agentscope/src/agentscope/agent/_agent.py#L1084)）：`UserConfirmResultEvent` / `UserInterruptEvent` / `ExternalExecutionResultEvent` 走“恢复/中断”路径；其余当作新消息。
2. **中断短路**（[`_agent.py:1105`](../../agentscope/src/agentscope/agent/_agent.py#L1105)）：`UserInterruptEvent` 且当前回复有挂起工具调用时，直接返回，由 `finally` 收尾。
3. **HITL 恢复时忽略新 schema**（[`_agent.py:1098`](../../agentscope/src/agentscope/agent/_agent.py#L1098)）：用事件恢复时，新传入的 `structured_schema` 会被忽略，沿用挂起回复的 schema。
4. **检查是否在等外部事件**（[`_agent.py:1121`](../../agentscope/src/agentscope/agent/_agent.py#L1121)）。
5. **处理事件或新消息**（[`_agent.py:1128`](../../agentscope/src/agentscope/agent/_agent.py#L1128)）：
   - 等事件：`_handle_incoming_event` 消费确认/外部执行结果；
   - 新消息：`_handle_incoming_messages` 写入上下文，创建新的 `ReplyContext`，发出 `ReplyStartEvent`（[`_agent.py:1145`](../../agentscope/src/agentscope/agent/_agent.py#L1145)）。
6. **结构化输出工具**（[`_agent.py:1159`](../../agentscope/src/agentscope/agent/_agent.py#L1159)）：先移除旧的 `_GenerateStructuredOutput`，再按本次 `structured_schema` 注册。
7. **进入 `while True`**（[`_agent.py:1175`](../../agentscope/src/agentscope/agent/_agent.py#L1175)）。

### 4.4 循环：`_next_action` 的三岔口

| 条件 | 返回 | 位置 |
|---|---|---|
| 最后一条消息里有可执行工具调用 | `Acting(tool_calls)` | [`_agent.py:3702`](../../agentscope/src/agentscope/agent/_agent.py#L3702) |
| 有工具在等用户确认/外部执行 | `Exit(exit_events=None)`（挂起，不结束） | [`_agent.py:3706`](../../agentscope/src/agentscope/agent/_agent.py#L3706) |
| 有结构化输出要求且已完成 | `Exit` + `ReplyEndEvent(COMPLETED)` | [`_agent.py:3728`](../../agentscope/src/agentscope/agent/_agent.py#L3728) |
| 有结构化输出要求、未完成、仍有宽限 | `Reasoning` + 提示/强制 `tool_choice` | [`_agent.py:3750`](../../agentscope/src/agentscope/agent/_agent.py#L3750) |
| 有结构化输出要求、宽限耗尽 | `Exit` + `ExceedMaxItersEvent` + `ReplyEndEvent(EXCEED_MAX_ITERS)`；`structured_output` 可为 `None` | [`_agent.py:3773`](../../agentscope/src/agentscope/agent/_agent.py#L3773) |
| 有最终文本消息 | `Exit` + `ReplyEndEvent` | [`_agent.py:3830`](../../agentscope/src/agentscope/agent/_agent.py#L3830) |
| 迭代数到上限 | 先强制收尾；仍无最终文本才 `EXCEED_MAX_ITERS` | [`_agent.py:3876`](../../agentscope/src/agentscope/agent/_agent.py#L3876)、[`_agent.py:3894`](../../agentscope/src/agentscope/agent/_agent.py#L3894) |

### 4.5 Reasoning 分支

[`_agent.py:1211`](../../agentscope/src/agentscope/agent/_agent.py#L1211)：

1. 如果有 `hint`，写入上下文。
2. `await self.compress_context()`（[`_agent.py:1218`](../../agentscope/src/agentscope/agent/_agent.py#L1218)）。
3. `_inject_runtime_state()`（[`_agent.py:1221`](../../agentscope/src/agentscope/agent/_agent.py#L1221)）。
4. `_reasoning(tool_choice)`（[`_agent.py:1226`](../../agentscope/src/agentscope/agent/_agent.py#L1226)）：
   - `_reasoning` 负责 `on_reasoning` 中间件链（[`_agent.py:1670`](../../agentscope/src/agentscope/agent/_agent.py#L1670)）。
   - `_reasoning_impl` 发 `ModelCallStartEvent`，调 `_prepare_model_input`（[`_agent.py:1757`](../../agentscope/src/agentscope/agent/_agent.py#L1757)），再调 `_call_model`（[`_agent.py:1760`](../../agentscope/src/agentscope/agent/_agent.py#L1760)）。
   - `_prepare_model_input` 组装 system prompt、summary、context、工具 schema（[`_agent.py:3368`](../../agentscope/src/agentscope/agent/_agent.py#L3368)）。
   - `_call_model` 负责重试、fallback 模型、`on_model_call` 中间件链（[`_agent.py:3406`](../../agentscope/src/agentscope/agent/_agent.py#L3406)）。

### 4.6 Acting 分支：权限的四个出口

[`_agent.py:1247`](../../agentscope/src/agentscope/agent/_agent.py#L1247)：

1. `_batch_tool_calls` 按 `is_concurrency_safe` 分批（[`_agent.py:2136`](../../agentscope/src/agentscope/agent/_agent.py#L2136)）。
2. 顺序批走 `_execute_sequential_tool_calls`，并发批走 `_execute_concurrent_tool_calls`。
3. 单个工具调用走 `_execute_tool_call`（[`_agent.py:2470`](../../agentscope/src/agentscope/agent/_agent.py#L2470)），权限检查后有四个出口：

| 决策 | 行为 | 位置 |
|---|---|---|
| `ASK` / `PASSTHROUGH` | 工具状态置 `ASKING`，发 `RequireUserConfirmEvent`，返回 | [`_agent.py:2628`](../../agentscope/src/agentscope/agent/_agent.py#L2628) |
| `DENY` | 发错误工具结果（`ToolResultState.DENIED`），返回 | [`_agent.py:2634`](../../agentscope/src/agentscope/agent/_agent.py#L2634) |
| `ALLOW` + 外部工具 | 发 `RequireExternalExecutionEvent`，返回；**不进入 `_acting`** | [`_agent.py:2659`](../../agentscope/src/agentscope/agent/_agent.py#L2659) |
| `ALLOW` + 本地工具 | `_acting` → `_acting_impl` → `toolkit.call_tool` | [`_agent.py:2683`](../../agentscope/src/agentscope/agent/_agent.py#L2683)、[`_agent.py:2789`](../../agentscope/src/agentscope/agent/_agent.py#L2789) |

> 因此 `on_acting` 只对“允许执行的本地工具”触发；DENY 和外部执行都不会经过它。

### 4.7 收尾

- 每轮结束，如果没有任何未完成工具调用，`cur_iter += 1`（[`_agent.py:1301`](../../agentscope/src/agentscope/agent/_agent.py#L1301)）。
- `Exit` 分支根据 `finished_reason` 发 `ReplyEndEvent`。
- `CancelledError` 走中断收尾：`interrupt_reply` + fallback `AssistantMsg`（[`_agent.py:1322`](../../agentscope/src/agentscope/agent/_agent.py#L1322)）。

## 5. HITL：一轮完整往返

HITL（Human-in-the-Loop，人在回路）是“工具执行到一半停下来，等人确认或外部执行，再用事件恢复”的机制。

### 5.1 权限模式

权限引擎先看 `PermissionMode`，再按规则和工具自身的 `check_permissions` 决策（[`permission/_types.py:18`](../../agentscope/src/agentscope/permission/_types.py#L18)、[`permission/_engine.py:104`](../../agentscope/src/agentscope/permission/_engine.py#L104)）：

| 模式 | 行为 |
|---|---|
| `DEFAULT` | 默认逐次确认；allow 规则或只读快速路径可放行；安全 ASK 不能被 allow 规则覆盖 |
| `ACCEPT_EDITS` | 工作目录内的文件读写/文件系统命令自动允许，其余按正常规则 |
| `EXPLORE` | 无 deny/ask 规则时，只读工具/命令允许，修改类工具/非只读 MCP 拒绝；ask 规则优先，可让只读调用也 ASK |
| `BYPASS` | 跳过安全提示；仍遵守 deny/ask 规则和工具 DENY；其余放行 |
| `DONT_ASK` | 工作目录内的编辑/文件系统命令自动允许；匹配 allow 规则的调用可 ALLOW；其余 ASK（含安全 ASK）转 DENY；只读路径仍允许 |

默认是 `DEFAULT`（[`permission/_context.py:31`](../../agentscope/src/agentscope/permission/_context.py#L31)）。无人值守部署通常用 `DONT_ASK`，此时“需要确认”的工具会直接不可用，而不是等待。

### 5.2 挂起与恢复

第一次 `reply` 遇到 `ASK` 时会挂起：

```python
parked = await agent.reply(UserMsg(name="user", content="Delete the temp file."))
# parked.finished_reason is None
# agent.state.reply_id 仍然指向这次未完成的回复
```

挂起的语义来自 `_next_action` 返回 `Exit(exit_events=None)`（[`_agent.py:3706`](../../agentscope/src/agentscope/agent/_agent.py#L3706)）：`_reply_impl` 收到没有 `exit_events` 的 `Exit` 时直接 `yield exit_msg` 并 `return`，**不发 `ReplyEndEvent`**（[`_agent.py:1183`](../../agentscope/src/agentscope/agent/_agent.py#L1183)）。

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

> `ConfirmResult.tool_call` 的 `name` / `input` 会覆盖挂起调用的对应字段（[`_agent.py:2006`](../../agentscope/src/agentscope/agent/_agent.py#L2006)）。原样传 `pending` 表示“确认原调用”；修改它则表示“改成执行另一条命令”。`id` 必须匹配一个挂起调用，否则该确认不会被应用。

恢复时：

- `confirmed=True` → 工具状态改为 `ALLOWED`，下次 `_next_action` 返回 `Acting` 执行它（[`_agent.py:1999`](../../agentscope/src/agentscope/agent/_agent.py#L1999)）。
- `confirmed=False` → 发 `ToolResultState.DENIED` 的工具结果（[`_agent.py:2016`](../../agentscope/src/agentscope/agent/_agent.py#L2016)）。
- `cur_iter` 不会因为一次确认就推进；只有本轮所有工具都有结果时才 `+= 1`（[`_agent.py:1301`](../../agentscope/src/agentscope/agent/_agent.py#L1301)）。
- 恢复时新传入的 `structured_schema` 会被忽略（[`_agent.py:1098`](../../agentscope/src/agentscope/agent/_agent.py#L1098)）。

### 5.3 中断

如果回复正在挂起（等确认/外部执行），发送 `UserInterruptEvent`：

- 不进入推理-行动循环；
- `interrupt_reply` 关闭所有挂起工具，写 `INTERRUPTED` 结果；
- 发 `ReplyEndEvent(INTERRUPTED)` 和 fallback `AssistantMsg`（[`_agent.py:1002`](../../agentscope/src/agentscope/agent/_agent.py#L1002)）。

如果回复正在主动生成，不要用 `UserInterruptEvent`；取消底层 task，让 `CancelledError` 清理路径处理。

## 6. 开发配方

### 6.1 改循环上限 / 强制收尾

- 调 `ReActConfig.max_iters`（默认 50）与 `structured_output_grace_iters`（默认 5），见 [`_config.py:392`](../../agentscope/src/agentscope/agent/_config.py#L392)。
- 到上限时，框架会先做一次强制收尾调用（`tool_choice="none"` 或只允许结构化输出工具），仍无最终文本才发 `EXCEED_MAX_ITERS`（[`_agent.py:3876`](../../agentscope/src/agentscope/agent/_agent.py#L3876)）。

**不要**在 `_next_action` 里改 `state`；它是只读决策函数。

### 6.2 增加一种输入 / 恢复方式

**场景**：接入新的“外部执行结果”或“用户确认”事件。

1. 在 `event/_event.py` 定义事件类，**继承 `EventBase`** 或复用 `CustomEvent`；不要继承 `AgentEvent`（它是联合类型别名）。
2. 在 `_reply_impl` 的输入分流处识别它（[`_agent.py:1084`](../../agentscope/src/agentscope/agent/_agent.py#L1084)）。
3. 在 `_check_incoming_event` / `_handle_incoming_event` 里处理状态迁移（[`_agent.py:1121`](../../agentscope/src/agentscope/agent/_agent.py#L1121)）。
4. 确保 `_next_action` 能根据工具调用状态决定继续或挂起。

> 这一步需要修改核心私有方法（`_reply_impl`、`_next_action` 等），属于 **fork/patch**，不是受支持的稳定扩展面。上游重构时可能漂移；优先考虑用中间件或外部事件包装。

### 6.3 让 Agent 产出结构化输出

```python
msg = await agent.reply(
    inputs=user_msg,
    structured_schema=MyPydanticModel,
)
result = msg.structured_output  # dict
```

实现要点：

- `_reply_impl` 会注册 `_GenerateStructuredOutput` 工具（[`_agent.py:1159`](../../agentscope/src/agentscope/agent/_agent.py#L1159)）。
- `_next_action` 只有在 `structured_schema` 非空且 `structured_output` 为空时继续引导模型调用该工具；没有 schema 时按最终文本退出（[`_agent.py:3724`](../../agentscope/src/agentscope/agent/_agent.py#L3724)）。
- HITL 恢复时新传入的 schema 会被忽略，沿用挂起回复的 schema（[`_agent.py:1098`](../../agentscope/src/agentscope/agent/_agent.py#L1098)）。

### 6.4 改工具并发策略

- 在工具类上设置 `is_concurrency_safe=False`（字段定义见 [`tool/_base.py:109`](../../agentscope/src/agentscope/tool/_base.py#L109)）。
- 分批逻辑在 [`_batch_tool_calls`](../../agentscope/src/agentscope/agent/_agent.py#L2136)：连续的安全工具合成 `concurrent` 批，不安全的合成 `sequential` 批。
- 未注册工具按并发处理，因为它会在 acting 阶段被拦下。
- MCP 工具默认 `is_concurrency_safe=False`（[`_adapters.py:321`](../../agentscope/src/agentscope/tool/_adapters.py#L321)），因此总是串行执行。

### 6.5 改模型重试 / 降级

- 配置 `ModelConfig(max_retries=..., fallback_model=...)`（[`_config.py:446`](../../agentscope/src/agentscope/agent/_config.py#L446)）。
- 实现在 [`_call_model`](../../agentscope/src/agentscope/agent/_agent.py#L3406)：先按 `max_retries` 重试当前模型，再切 `fallback_model`。
- `ContentBlockedError` 的三种情况（[`_agent.py:3505`](../../agentscope/src/agentscope/agent/_agent.py#L3505)）：
  - 已有 `partial_output` 或 `requires_review` → 直接抛出，不重放；
  - 拦截发生在非输出阶段 → 跳过同一 payload 的重试；
  - 输出阶段且无部分输出 → 继续重试。

### 6.6 改上下文注入 / 压缩

- 运行时状态注入：`_inject_runtime_state`（[`_agent.py:1394`](../../agentscope/src/agentscope/agent/_agent.py#L1394)），由 `InjectionConfig` 控制。
- 压缩：`compress_context`（[`_agent.py:381`](../../agentscope/src/agentscope/agent/_agent.py#L381)）→ `_compress_context_impl`（[`_agent.py:489`](../../agentscope/src/agentscope/agent/_agent.py#L489)）。
- 要无侵入地改，优先用 `on_compress_context` / `on_reasoning` 中间件，见 [02-middleware.md](02-middleware.md)。

### 6.7 给 Agent 加一个最小工具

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

`ToolBase` 的核心字段：`name`、`description`、`input_schema`、`is_concurrency_safe`、`is_read_only`、`is_external_tool`、`is_state_injected`、`is_mcp`（[`tool/_base.py:100`](../../agentscope/src/agentscope/tool/_base.py#L100)）。`FunctionTool` 从函数签名和 docstring 生成 schema（[`_adapters.py:57`](../../agentscope/src/agentscope/tool/_adapters.py#L57)）。

## 7. 常见坑

1. **`reply_stream` 默认不返回最终消息。**
   它过滤最终 `Msg`（[`_agent.py:319`](../../agentscope/src/agentscope/agent/_agent.py#L319)）；传 `yield_final_msg=True`。

2. **`_next_action` 不能有副作用。**
   它的文档明确要求只读；所有状态写入都在 `_reply_impl`。

3. **`cur_iter` 不是“每轮加一”。**
   只有当前回复没有未完成工具调用时才加（[`_agent.py:1301`](../../agentscope/src/agentscope/agent/_agent.py#L1301)）；HITL 挂起期间不会推进。

4. **`on_acting` 看不到权限检查，也看不到外部工具。**
   权限、输入校验、上下文写入都在 `_execute_tool_call`；`is_external_tool=True` 的工具发 `RequireExternalExecutionEvent` 后直接返回，不进入 `_acting`。

5. **吞 `ReplyEndEvent` 有代价。**
   连续两次无进展会抛 `RuntimeError`；中断结束不能被吞掉继续（[`_agent.py:1198`](../../agentscope/src/agentscope/agent/_agent.py#L1198)）。

6. **HITL 恢复会忽略新的 `structured_schema`。**
   用挂起回复的 schema；不要把 schema 变更留到恢复时（[`_agent.py:1098`](../../agentscope/src/agentscope/agent/_agent.py#L1098)）。

7. **`Agent` 不是并发安全的。**
   `state.reply_context`、`cur_iter`、`context` 是共享可变状态；同一 Agent 上并发 `reply()` 会互相覆盖。生产环境按 session 隔离 Agent，或用外部锁串行化。服务层正是这么做的（[`app/_service/_chat.py:1270`](../../agentscope/src/agentscope/app/_service/_chat.py#L1270)）。

8. **`AgentEvent` 不是基类。**
   它是联合类型别名（[`event/_event.py:591`](../../agentscope/src/agentscope/event/_event.py#L591)）；自定义事件继承 `EventBase` 或使用 `CustomEvent`。

## 8. 测试锚点

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/agent_basic_test.py tests/agent_interrupt_test.py \
       tests/agent_structured_output_test.py tests/agent_injection_test.py \
       tests/agent_content_block_test.py \
       tests/hitl_user_confirmation_test.py tests/hitl_external_execution_test.py \
       tests/hitl_mixed_test.py
```

- [`tests/agent_basic_test.py`](../../agentscope/tests/agent_basic_test.py)
- [`tests/agent_interrupt_test.py`](../../agentscope/tests/agent_interrupt_test.py)
- [`tests/agent_structured_output_test.py`](../../agentscope/tests/agent_structured_output_test.py)
- [`tests/agent_injection_test.py`](../../agentscope/tests/agent_injection_test.py)
- [`tests/agent_content_block_test.py`](../../agentscope/tests/agent_content_block_test.py)
- [`tests/hitl_user_confirmation_test.py`](../../agentscope/tests/hitl_user_confirmation_test.py)
- [`tests/hitl_external_execution_test.py`](../../agentscope/tests/hitl_external_execution_test.py)
- [`tests/hitl_mixed_test.py`](../../agentscope/tests/hitl_mixed_test.py)

> 需要模型凭证的测试可能被跳过或需要 mock；以测试文件内的 skip 条件为准。

## 9. 下一步

循环里的“横向扩展点”几乎都在中间件。读 [02-middleware.md](02-middleware.md)，看如何在不改 `Agent` 的前提下加日志、预算、模型路由和记忆。
对应契约：[contracts/agent.md](../contracts/agent.md)。
