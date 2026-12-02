# 02 · 中间件：七段钩子与无侵入扩展

> 目标：你能判断一个需求应该挂到哪个钩子，写出一个不会踩状态/顺序坑的中间件，并知道 Agent 中间件与 Tool 中间件的区别。
> 前置：先读 [01-agent-loop.md](01-agent-loop.md)，了解 `reply` → `_next_action` → `_reasoning` / `_acting` 的主循环。

## 1. 本章解决什么问题

日志、预算、模型路由、记忆注入、权限覆盖这些横切逻辑，如果都写进 `Agent._agent.py`，核心文件会迅速膨胀。中间件提供 7 个拦截点，让这些能力可以在**不修改 `Agent` 源码**的前提下组合。

但它不是万能的：只有 7 个钩子，`_next_action` 的分支判定、`_reply_impl` 的输入分流、`observe`、最终 `Msg` 的过滤都没有钩子。需要改这些地方时，只能子类化/分叉核心。对照表见 §6。

## 2. 一张图：挂载点，不是严格时序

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

## 3. 关键对象与职责

| 对象 | 位置 | 职责 |
|---|---|---|
| `MiddlewareBase` | [`middleware/_base.py:13`](../../agentscope/src/agentscope/middleware/_base.py#L13) | Agent 中间件基类，定义 7 个钩子 |
| `ToolMiddlewareBase` | [`tool/_base.py:42`](../../agentscope/src/agentscope/tool/_base.py#L42) | Tool 中间件基类，包裹单个工具 |
| `is_implemented` | [`middleware/_base.py:55`](../../agentscope/src/agentscope/middleware/_base.py#L55) | 判断子类是否覆盖了某个钩子 |
| `get_middleware_key` | [`middleware/_base.py:296`](../../agentscope/src/agentscope/middleware/_base.py#L296) | 中间件在 `middle_context` 中的键，默认类名 |
| `AgentState.middle_context` | [`state/_state.py:311`](../../agentscope/src/agentscope/state/_state.py#L311) | 中间件跨回复状态 |
| `ReplyBudgetControlMiddleware` | [`_budget.py:66`](../../agentscope/src/agentscope/middleware/_budget.py#L66) | 单次回复的加权 token 预算 |
| `ModelRouterMiddleware` | [`_model_router.py:42`](../../agentscope/src/agentscope/middleware/_model_router.py#L42) | 按用户输入选择模型 |
| `SteeringMiddleware` | [`_steering.py:25`](../../agentscope/src/agentscope/middleware/_steering.py#L25) | 在推理边界注入转向输入 |
| `TracingMiddleware` | [`_tracing/_trace.py:117`](../../agentscope/src/agentscope/middleware/_tracing/_trace.py#L117) | OpenTelemetry 追踪 |
| `RAGMiddleware` | [`_rag.py:671`](../../agentscope/src/agentscope/middleware/_rag.py#L671) | 知识库检索 |
| `AgenticMemoryMiddleware` | [`_longterm_memory/_agentic_memory/_middleware.py:359`](../../agentscope/src/agentscope/middleware/_longterm_memory/_agentic_memory/_middleware.py#L359) | Agentic 长期记忆 |
| `Mem0Middleware` | [`_longterm_memory/_mem0/_middleware.py:101`](../../agentscope/src/agentscope/middleware/_longterm_memory/_mem0/_middleware.py#L101) | Mem0 长期记忆 |
| `ReMeMiddleware` | [`_longterm_memory/_reme/_middleware.py:88`](../../agentscope/src/agentscope/middleware/_longterm_memory/_reme/_middleware.py#L88) | ReMe 长期记忆 |
| `TTSMiddleware` | [`_tts_middleware.py:25`](../../agentscope/src/agentscope/middleware/_tts_middleware.py#L25) | 语音合成 |

## 4. 执行机制

### 4.1 构造时按“是否实现”分桶

`Agent.__init__` 用 `is_implemented` 把同一个 `middlewares` 列表拆成 7 个列表（[`_agent.py:237`](../../agentscope/src/agentscope/agent/_agent.py#L237)）。源码注释写明这是 **only once**：分桶只发生一次，换来确定顺序与低开销。

[`is_implemented`](../../agentscope/src/agentscope/middleware/_base.py#L55) 比较的是**类上的方法对象**：

```python
base_method = getattr(MiddlewareBase, hook_name, None)
sub_method = getattr(type(self), hook_name, None)
return base_method is not sub_method
```

两个直接后果：

1. 只实现需要的钩子即可，未实现的不会被调用。
2. 钩子必须定义在**类/子类**上；实例级 `setattr(instance, "on_reply", ...)` 永远不会被识别，构造后修改类也不会进入已生成的分桶列表。

### 4.2 Onion 钩子的顺序

以 `on_reasoning` 为例（[`_agent.py:1670`](../../agentscope/src/agentscope/agent/_agent.py#L1670)）：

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

### 4.3 `on_system_prompt` 是顺序变换

它不是洋葱，而是流水线（[`_agent.py:3362`](../../agentscope/src/agentscope/agent/_agent.py#L3362)）：

```python
result = "\n".join(prompt)
for mw in self._system_prompt_middlewares:
    result = await mw.on_system_prompt(self, result)
return result
```

每个中间件接收上一个的输出，返回新字符串。适合“追加一段说明”，不适合“前后包裹”。

### 4.4 七个钩子的调用点

| 钩子 | Agent 内调用点 | `next_handler` 包裹什么 |
|---|---|---|
| `on_reply` | [`_agent.py:983`](../../agentscope/src/agentscope/agent/_agent.py#L983) | 整个 `_reply_impl` |
| `on_reasoning` | [`_agent.py:1717`](../../agentscope/src/agentscope/agent/_agent.py#L1717) | `_reasoning_impl` |
| `on_model_call` | [`_agent.py:3492`](../../agentscope/src/agentscope/agent/_agent.py#L3492) | 原始 `model(...)` |
| `on_check_permission` | [`_agent.py:2443`](../../agentscope/src/agentscope/agent/_agent.py#L2443) | 内置权限引擎 |
| `on_acting` | [`_agent.py:2833`](../../agentscope/src/agentscope/agent/_agent.py#L2833) | `toolkit.call_tool` |
| `on_compress_context` | [`_agent.py:429`](../../agentscope/src/agentscope/agent/_agent.py#L429) | `_compress_context_impl` |
| `on_system_prompt` | [`_agent.py:3364`](../../agentscope/src/agentscope/agent/_agent.py#L3364) | 无 `next_handler`，直接变换 |

## 5. 中间件状态放在哪里

**不要**把运行状态放在中间件实例上，除非你能保证一个实例只服务一个 Agent、且不需要跨 HITL 恢复。

推荐放在 [`AgentState.middle_context`](../../agentscope/src/agentscope/state/_state.py#L311)：

```python
key = await self.get_middleware_key()
agent.state.middle_context[key] = {event.reply_id: cost}
```

内置预算中间件就是这么做的（[`_budget.py:168`](../../agentscope/src/agentscope/middleware/_budget.py#L168)）。好处：

- 同一实例可以被多个 Agent 共享；
- 状态随 `AgentState` 持久化，HITL 恢复后还在；
- `get_middleware_key()` 默认返回类名，可以重写以避免冲突。

## 6. 中间件 vs 继承 / 分叉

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

## 7. 代表性内置中间件

### 7.1 `ReplyBudgetControlMiddleware`：预算控制

文件：[`_budget.py`](../../agentscope/src/agentscope/middleware/_budget.py)

- `on_reply`（[`_budget.py:144`](../../agentscope/src/agentscope/middleware/_budget.py#L144)）：
  - 看到 `ReplyStartEvent` → 重置当前回复的累计成本；
  - 看到 `ModelCallEndEvent` → 按 `input_token_weight * input_tokens + output_token_weight * output_tokens` 累加。
- `on_reasoning`（[`_budget.py:195`](../../agentscope/src/agentscope/middleware/_budget.py#L195)）：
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

### 7.2 `ModelRouterMiddleware`：按输入选模型

文件：[`_model_router.py`](../../agentscope/src/agentscope/middleware/_model_router.py)

- `on_reply`（[`_model_router.py:89`](../../agentscope/src/agentscope/middleware/_model_router.py#L89)）：
  - 保存 `original_model`；
  - 新回复时先恢复原模型，等 `ReplyStartEvent` 后再路由；
  - 路由结果写入 `middle_context`，`finally` 恢复 `agent.model`。
- 路由失败或返回未知候选时，保留 Agent 自己的模型（[`_model_router.py:155`](../../agentscope/src/agentscope/middleware/_model_router.py#L155)）。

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

### 7.3 `SteeringMiddleware`：不打断当前调用的转向

文件：[`_steering.py`](../../agentscope/src/agentscope/middleware/_steering.py)

- `on_reply` 管理“输入窗口”的生命周期；
- `on_reasoning` 在推理边界检查是否有新的转向输入；
- 新输入可以抑制本轮最终候选，让 Agent 再走一轮正常的推理/压缩/预算流程。

想“插入一条消息但不打断正在进行的模型/工具调用”，不要直接改 context；在推理边界注入，走正常循环。

## 8. 开发配方

### 8.1 加一个日志/追踪中间件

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

要写 OpenTelemetry，直接参考 [`TracingMiddleware`](../../agentscope/src/agentscope/middleware/_tracing/_trace.py#L117)（实现 `on_reply` / `on_model_call` / `on_acting`）。

### 8.2 写一个预算/配额中间件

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

完整的“超预算后注入 `HintBlock` 并强制 `tool_choice`”参考 [`_budget.py:195`](../../agentscope/src/agentscope/middleware/_budget.py#L195)。

### 8.3 按用户输入路由模型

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

参考：[`_model_router.py:42`](../../agentscope/src/agentscope/middleware/_model_router.py#L42)。路由只发生在新回复的 `ReplyStartEvent`；HITL 恢复不会重新路由。

### 8.4 在系统提示里注入记忆/知识

- 用 `on_system_prompt` 做纯文本追加（顺序变换）；
- 或 `on_reasoning` 在推理前把 `HintBlock` 写进 `agent.state.context`。

```python
from agentscope.middleware import MiddlewareBase

class MemoryPromptMiddleware(MiddlewareBase):
    async def on_system_prompt(self, agent, current_prompt: str) -> str:
        return current_prompt + "\n\n<memory>\n...\n</memory>"
```

三个参考实现：

- [`AgenticMemoryMiddleware`](../../agentscope/src/agentscope/middleware/_longterm_memory/_agentic_memory/_middleware.py#L359)
- [`Mem0Middleware`](../../agentscope/src/agentscope/middleware/_longterm_memory/_mem0/_middleware.py#L101)
- [`ReMeMiddleware`](../../agentscope/src/agentscope/middleware/_longterm_memory/_reme/_middleware.py#L88)

### 8.5 覆盖权限决策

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

### 8.6 让中间件提供工具

实现 [`list_tools`](../../agentscope/src/agentscope/middleware/_base.py#L286) 返回 `ToolBase` 列表，然后：

```python
from agentscope.tool import Toolkit

tools = await mw.list_tools()
toolkit = Toolkit(tools=tools)
```

- **SDK 用法**：必须手动注册，`Toolkit(tools=await mw.list_tools())`；
- **服务层用法**：`app/_service/_toolkit.py` 会自动收集（[`_toolkit.py:283`](../../agentscope/src/agentscope/app/_service/_toolkit.py#L283)）。

`Agent` 本身**不会**自动注册中间件工具。

### 8.7 Tool 中间件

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

Tool 中间件的链在 [`ToolBase.__call__`](../../agentscope/src/agentscope/tool/_base.py#L190) 里构建，语义同样是“第一个注册的最外层”。它与 Agent 中间件互不替代：Agent 中间件看得到权限/上下文，Tool 中间件只看得到工具输入输出。

## 9. 常见坑

1. **构造后再加中间件不生效。**
   分桶列表在 `Agent.__init__` 里一次性生成（[`_agent.py:237`](../../agentscope/src/agentscope/agent/_agent.py#L237)）。要动态换中间件，重建 Agent。

2. **实例级 `setattr` 不会被识别。**
   `is_implemented` 比较的是 `type(self)` 上的方法；必须写在类上，且在构造前完成。

3. **`on_check_permission` 拿到的是副本。**
   改 `input_kwargs["tool_input"]` 不会改变实际工具输入（[`_agent.py:2412`](../../agentscope/src/agentscope/agent/_agent.py#L2412)）。要改输入，用 `on_acting` 的 `next_handler(**kwargs)`。

4. **`on_acting` 不包含权限/上下文，也不包含外部工具。**
   它只包裹 `toolkit.call_tool`（[`_base.py:130`](../../agentscope/src/agentscope/middleware/_base.py#L130)）。想拦截权限，用 `on_check_permission`；外部工具发 `RequireExternalExecutionEvent` 后直接返回，不经过 `on_acting`。

5. **吞 `ReplyEndEvent` 要谨慎。**
   连续两次无进展会抛 `RuntimeError`；中断结束不能吞。见 [`_agent.py:1198`](../../agentscope/src/agentscope/agent/_agent.py#L1198)。

6. **`on_system_prompt` 不要假设有 `next_handler`。**
   它是 transformer 模式，只接收 `(agent, current_prompt)`，返回新字符串。

7. **中间件工具不会自动注册。**
   见 §8.6。纯 SDK 场景下忘了 `Toolkit(tools=await mw.list_tools())`，模型永远看不到这些工具。

8. **中间件实例状态可能被多个 Agent 共享。**
   内置预算中间件明确设计成“实例无状态”，状态进 `middle_context`。如果你的中间件在 `__init__` 里存了可变状态，要确认它不会被并发/多 Agent 复用。

9. **`Agent` 本身不是并发安全的。**
   同一 Agent 上并发 `reply()` 会互相覆盖 `state.reply_context`、`cur_iter`、`context`。中间件也共享 `agent.model` 等可变字段，不能靠中间件解决并发问题。

## 10. 测试锚点

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/middleware_test.py tests/middleware_budget_test.py \
       tests/middleware_model_router_test.py tests/middleware_steering_queue_test.py \
       tests/middleware_rag_test.py tests/middleware_filesystem_memory_test.py \
       tests/middleware_background_acting_test.py tests/compress_context_test.py
```

- [`tests/middleware_test.py`](../../agentscope/tests/middleware_test.py)
- [`tests/middleware_budget_test.py`](../../agentscope/tests/middleware_budget_test.py)
- [`tests/middleware_model_router_test.py`](../../agentscope/tests/middleware_model_router_test.py)
- [`tests/middleware_steering_queue_test.py`](../../agentscope/tests/middleware_steering_queue_test.py)
- [`tests/middleware_rag_test.py`](../../agentscope/tests/middleware_rag_test.py)
- [`tests/middleware_filesystem_memory_test.py`](../../agentscope/tests/middleware_filesystem_memory_test.py)
- [`tests/middleware_background_acting_test.py`](../../agentscope/tests/middleware_background_acting_test.py)
- [`tests/compress_context_test.py`](../../agentscope/tests/compress_context_test.py)

## 11. 下一步

Skill 与 MCP 都是“能力接入”，但接入点完全不同：Skill 走**系统提示 + `Skill` 工具**，MCP 走**工具发现 + `MCPTool` 适配**。继续读 [03-skill.md](03-skill.md) 和 [04-mcp.md](04-mcp.md)。
对应契约：[contracts/middleware.md](../contracts/middleware.md)。
