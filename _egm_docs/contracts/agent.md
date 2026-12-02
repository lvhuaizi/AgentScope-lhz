# `agent` 模块契约

> EGM Peanut。描述 `agentscope/src/agentscope/agent/` 的公开边界与必须保持的约束。
> 源码链接相对于本文件：`../../agentscope/src/agentscope/...`。
> 对应手册：[manual/01-agent-loop.md](../manual/01-agent-loop.md)；仓库地图：[00-repo-map.md](../00-repo-map.md)。

## 1. 模块职责

`agent` 是 SDK 的运行时核心：它把 **模型、工具、中间件、状态、事件** 组合成一个可对话的智能体，并实现 ReAct 式的“推理—行动”循环。

它不只做“编排”，还直接承担运行时策略：

- 权限检查（调用 `PermissionEngine`）；
- 上下文压缩与工具结果卸载；
- 结构化输出工具的注册与收尾；
- 工具输入解析/校验；
- 运行时状态注入；
- 事件发射与 HITL/中断状态迁移。

具体模型协议、工具实现、沙箱执行分别委托给 `model`、`tool`、`workspace`。

公开入口见 [`agent/__init__.py`](../../agentscope/src/agentscope/agent/__init__.py#L1)：

| 符号 | 位置 | 说明 |
|---|---|---|
| `Agent` | [`_agent.py:134`](../../agentscope/src/agentscope/agent/_agent.py#L134) | 主智能体 |
| `A2AAgent` | [`_a2a_agent.py`](../../agentscope/src/agentscope/agent/_a2a_agent.py) | A2A 协议智能体 |
| `RealtimeAgent` | [`_realtime/_agent.py`](../../agentscope/src/agentscope/agent/_realtime/_agent.py) | 实时语音智能体 |
| `ContextConfig` / `InjectionConfig` / `ModelConfig` / `ReActConfig` | [`_config.py`](../../agentscope/src/agentscope/agent/_config.py) | 四组运行时配置 |

## 2. Interface（公开接口）

### 2.1 `Agent` 构造

[`Agent.__init__`](../../agentscope/src/agentscope/agent/_agent.py#L137) 接收：

- `name: str`
- `system_prompt: str`
- `model: ChatModelBase`
- `toolkit: Toolkit | None`
- `middlewares: list[MiddlewareBase] | None`
- `state: AgentState | None`
- `offloader: Offloader | None`
- `model_config` / `context_config` / `react_config` / `injection_config`

构造函数会完成三件事：

1. 建立权限引擎：`PermissionEngine(self.state.permission_context)`（[`_agent.py:212`](../../agentscope/src/agentscope/agent/_agent.py#L212)）。
2. 准备 `toolkit` 与内置压缩工具（[`_agent.py:220`](../../agentscope/src/agentscope/agent/_agent.py#L220)）。
3. 按“是否实现了某个钩子”把中间件分桶（[`_agent.py:237`](../../agentscope/src/agentscope/agent/_agent.py#L237)）。

### 2.2 公开方法

| 方法 | 位置 | 行为 |
|---|---|---|
| `reply_stream(inputs, structured_schema=None, yield_final_msg=False)` | [`_agent.py:283`](../../agentscope/src/agentscope/agent/_agent.py#L283) | 流式产出 `AgentEvent`；默认过滤最终 `Msg` |
| `reply(inputs, structured_schema=None)` | [`_agent.py:327`](../../agentscope/src/agentscope/agent/_agent.py#L327) | 消费流，返回最终 `Msg` |
| `observe(msgs)` | [`_agent.py:376`](../../agentscope/src/agentscope/agent/_agent.py#L376) | 接收外部观察消息并写入上下文 |
| `compress_context(context_config=None, instructions=None)` | [`_agent.py:381`](../../agentscope/src/agentscope/agent/_agent.py#L381) | 按阈值压缩上下文，可被 `on_compress_context` 包裹 |
| `interrupt_reply(state, name)`（静态） | [`_agent.py:1002`](../../agentscope/src/agentscope/agent/_agent.py#L1002) | 关闭未完成工具调用并发出 `ReplyEndEvent(INTERRUPTED)` |

### 2.3 状态契约 `AgentState`

定义在 [`state/_state.py:226`](../../agentscope/src/agentscope/state/_state.py#L226)：

| 字段 | 位置 | 含义 |
|---|---|---|
| `session_id` | [`_state.py:229`](../../agentscope/src/agentscope/state/_state.py#L229) | 会话 ID |
| `summary` | [`_state.py:233`](../../agentscope/src/agentscope/state/_state.py#L233) | 压缩后的上下文摘要 |
| `context` | [`_state.py:237`](../../agentscope/src/agentscope/state/_state.py#L237) | 未压缩的对话上下文 |
| `reply_context` | [`_state.py:285`](../../agentscope/src/agentscope/state/_state.py#L285) | 当前回复的 `reply_id`、`cur_iter`、结构化输出 |
| `permission_context` | [`_state.py:291`](../../agentscope/src/agentscope/state/_state.py#L291) | 权限引擎状态 |
| `tool_context` | [`_state.py:300`](../../agentscope/src/agentscope/state/_state.py#L300) | 工具组激活状态、读文件缓存 |
| `tasks_context` | [`_state.py:305`](../../agentscope/src/agentscope/state/_state.py#L305) | 任务上下文 |
| `middle_context` | [`_state.py:311`](../../agentscope/src/agentscope/state/_state.py#L311) | 中间件跨回复状态 |

## 3. Invariants（必须保持的约束）

1. **回复只能在 `ReplyEndEvent` 逃出中间件链后结束。**
   `_receive_reply_end` 初始为 `False`（[`_agent.py:994`](../../agentscope/src/agentscope/agent/_agent.py#L994)），收到 `ReplyEndEvent` 时置真（[`_agent.py:998`](../../agentscope/src/agentscope/agent/_agent.py#L998)）；`_reply_impl` 只有看到该标志才真正退出（[`_agent.py:1194`](../../agentscope/src/agentscope/agent/_agent.py#L1194)）。中间件可以“吞掉”该事件来强制再来一轮，但连续两次无进展会抛 `RuntimeError`；**中断结束不能被吞掉继续**。

2. **中间件只在构造时分桶一次。**
   `Agent.__init__` 用 `is_implemented` 生成七个列表（[`_agent.py:237`](../../agentscope/src/agentscope/agent/_agent.py#L237)）。运行中修改 `middlewares` 列表不会生效。中间件侧的对应约束见 [`middleware.md`](middleware.md) §3 第 2 条。

3. **`_next_action` 必须是只读决策。**
   文档字符串明确“Read-only: all side effects are performed by the caller `_reply_impl`”（[`_agent.py:3674`](../../agentscope/src/agentscope/agent/_agent.py#L3674)）。不要在 `_next_action` 里改状态。

4. **一轮的计数只在没有未完成工具调用时递增。**
   [`_agent.py:1301`](../../agentscope/src/agentscope/agent/_agent.py#L1301) 用 `get_unfinished_tool_calls` 判断；HITL 挂起或工具还没结果时不能提前 `cur_iter += 1`。

5. **工具调用按 `is_concurrency_safe` 分批。**
   [`_batch_tool_calls`](../../agentscope/src/agentscope/agent/_agent.py#L2136) 把并发安全工具放进 `concurrent` 批，其余进 `sequential` 批；未注册工具按并发处理（因为它会在 acting 阶段被拦下）。

6. **`on_acting` 只包裹裸工具执行。**
   [`_acting`](../../agentscope/src/agentscope/agent/_agent.py#L2789) → [`_acting_impl`](../../agentscope/src/agentscope/agent/_agent.py#L2843) 只调用 `toolkit.call_tool`；权限检查、输入校验、上下文写入都在 `_execute_tool_call` 里，**不在** `on_acting` 内。DENY 和外部工具都不进入 `_acting`（[`_agent.py:2634`](../../agentscope/src/agentscope/agent/_agent.py#L2634)、[`_agent.py:2659`](../../agentscope/src/agentscope/agent/_agent.py#L2659)）。

7. **状态注入工具拿到的是活的 `AgentState`。**
   文档警示：把 `next_handler` 卸载到后台任务时，`is_state_injected=True` 的工具可能并发修改状态（[`_agent.py:2854`](../../agentscope/src/agentscope/agent/_agent.py#L2854)）。

8. **结构化输出的正常完成与超限退出是两条路径。**
   有 `structured_schema` 时，正常完成要求 `structured_output` 非空（[`_agent.py:3728`](../../agentscope/src/agentscope/agent/_agent.py#L3728)）；如果 `cur_iter >= max_iters + structured_output_grace_iters` 仍无输出，则走 `Exit` + `EXCEED_MAX_ITERS`，此时 `structured_output` 可以为 `None`（[`_agent.py:3750`](../../agentscope/src/agentscope/agent/_agent.py#L3750)、[`_agent.py:3773`](../../agentscope/src/agentscope/agent/_agent.py#L3773)）。没有 schema 时，正常的最终文本在 [`_agent.py:3830`](../../agentscope/src/agentscope/agent/_agent.py#L3830) 结束。

9. **HITL 恢复会忽略新的 `structured_schema`。**
   用 `UserConfirmResultEvent` / `ExternalExecutionResultEvent` 恢复时，新传入的 schema 被忽略，沿用挂起回复的 schema（[`_agent.py:1098`](../../agentscope/src/agentscope/agent/_agent.py#L1098)）。

10. **中断必须闭合所有挂起工具调用。**
    `interrupt_reply` 会为每个未完成的 `ToolCallBlock` 发出 `ToolResultEndEvent(INTERRUPTED)` 并写一条 `ToolResultBlock`（[`_agent.py:1021`](../../agentscope/src/agentscope/agent/_agent.py#L1021)）。

11. **`Agent` 实例不是并发安全的。**
    `state.reply_context`、`cur_iter`、`context` 是共享可变状态；同一实例上并发 `reply()` 会互相覆盖。生产环境按 session 隔离 Agent，或用外部锁串行化（服务层见 [`app/_service/_chat.py:1270`](../../agentscope/src/agentscope/app/_service/_chat.py#L1270)）。

## 4. Side Effects（可观察副作用）

- **写 `AgentState`**：`context`、`reply_context`、`tool_context.activated_groups`、`middle_context`。
- **调用外部系统**：模型 API（[`_call_model`](../../agentscope/src/agentscope/agent/_agent.py#L3406)）、工具（[`Toolkit.call_tool`](../../agentscope/src/agentscope/tool/_toolkit.py#L225)）、权限引擎（[`_check_permission_impl`](../../agentscope/src/agentscope/agent/_agent.py#L2451)）。
- **发事件**：`ReplyStartEvent`、`ModelCallStartEvent`、文本/思考/数据块事件、工具调用/结果事件、`ReplyEndEvent`、`RequireUserConfirmEvent` 等。
- **上下文压缩/卸载**：`compress_context` 可能改写 `state.summary` 与 `state.context`；配置了 offloader 时还会写外部存储。

## 5. Verification（验证锚点）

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

- [`tests/agent_basic_test.py`](../../agentscope/tests/agent_basic_test.py)
- [`tests/agent_content_block_test.py`](../../agentscope/tests/agent_content_block_test.py)
- [`tests/agent_injection_test.py`](../../agentscope/tests/agent_injection_test.py)
- [`tests/agent_interrupt_test.py`](../../agentscope/tests/agent_interrupt_test.py)
- [`tests/agent_structured_output_test.py`](../../agentscope/tests/agent_structured_output_test.py)
- [`tests/hitl_user_confirmation_test.py`](../../agentscope/tests/hitl_user_confirmation_test.py)
- [`tests/hitl_external_execution_test.py`](../../agentscope/tests/hitl_external_execution_test.py)
- [`tests/hitl_mixed_test.py`](../../agentscope/tests/hitl_mixed_test.py)

> `tests/agent_config_grouping_test.py` 验证的是 app 存储层的 `AgentData.chat_config` 分组/迁移，不属于本模块。
