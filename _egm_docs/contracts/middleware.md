# `middleware` 模块契约

> EGM Peanut。描述 `agentscope/src/agentscope/middleware/` 的公开边界与必须保持的约束。
> 对应手册：[manual/02-middleware.md](../manual/02-middleware.md)；仓库地图：[00-repo-map.md](../00-repo-map.md)。

## 1. 模块职责

中间件是 AgentScope 的**无侵入扩展层**：在不修改 `Agent` 源码的前提下，拦截回复、推理、权限、行动、模型调用、上下文压缩和系统提示。它既是横切能力（日志、预算、路由、记忆、RAG）的落点，也是第三方扩展的首选入口。

但它只覆盖 7 个钩子；`_next_action` 的分支判定、`_reply_impl` 的输入分流、`observe`、最终 `Msg` 的过滤都没有钩子。需要改这些地方时，只能子类化/分叉核心。

公开入口见 [`middleware/__init__.py`](../../agentscope/src/agentscope/middleware/__init__.py#L1)。

## 2. Interface（公开接口）

### 2.1 基类与七个钩子

[`MiddlewareBase`](../../agentscope/src/agentscope/middleware/_base.py#L13) 定义 7 个可选钩子：

| 钩子 | 位置 | 模式 | 包裹的对象 |
|---|---|---|---|
| `on_reply` | [`_base.py:68`](../../agentscope/src/agentscope/middleware/_base.py#L68) | Onion | 整个回复过程 |
| `on_reasoning` | [`_base.py:101`](../../agentscope/src/agentscope/middleware/_base.py#L101) | Onion | 推理/模型调用阶段 |
| `on_check_permission` | [`_base.py:170`](../../agentscope/src/agentscope/middleware/_base.py#L170) | Onion | 单个工具调用的权限检查 |
| `on_acting` | [`_base.py:124`](../../agentscope/src/agentscope/middleware/_base.py#L124) | Onion | 单个工具调用的**裸执行** |
| `on_model_call` | [`_base.py:213`](../../agentscope/src/agentscope/middleware/_base.py#L213) | Onion | 原始模型 API 调用 |
| `on_compress_context` | [`_base.py:241`](../../agentscope/src/agentscope/middleware/_base.py#L241) | Onion | 上下文压缩 |
| `on_system_prompt` | [`_base.py:264`](../../agentscope/src/agentscope/middleware/_base.py#L264) | Transformer | 系统提示字符串 |

辅助接口：

| 符号 | 位置 | 说明 |
|---|---|---|
| `is_implemented(hook_name)` | [`_base.py:55`](../../agentscope/src/agentscope/middleware/_base.py#L55) | 比较类上的基类方法与子类方法是否不同 |
| `list_tools()` | [`_base.py:286`](../../agentscope/src/agentscope/middleware/_base.py#L286) | 返回中间件提供的工具；**Agent 不会自动注册**，见 §3 第 6 条 |
| `get_middleware_key()` | [`_base.py:296`](../../agentscope/src/agentscope/middleware/_base.py#L296) | 中间件在 `AgentState.middle_context` 中的键，默认类名 |

### 2.2 内置中间件

| 类 | 位置 | 实现的钩子 | 用途 |
|---|---|---|---|
| `ReplyBudgetControlMiddleware` | [`_budget.py:66`](../../agentscope/src/agentscope/middleware/_budget.py#L66) | `on_reply`、`on_reasoning` | 单次回复的加权 token 预算 |
| `ModelRouterMiddleware` | [`_model_router.py:42`](../../agentscope/src/agentscope/middleware/_model_router.py#L42) | `on_reply` | 按用户输入选择模型 |
| `SteeringMiddleware` | [`_steering.py:25`](../../agentscope/src/agentscope/middleware/_steering.py#L25) | `on_reply`、`on_reasoning` | 在推理边界注入转向输入 |
| `TracingMiddleware` | [`_tracing/_trace.py:117`](../../agentscope/src/agentscope/middleware/_tracing/_trace.py#L117) | `on_reply`、`on_model_call`、`on_acting` | OpenTelemetry 追踪 |
| `RAGMiddleware` | [`_rag.py:671`](../../agentscope/src/agentscope/middleware/_rag.py#L671) | `on_reply`、`on_reasoning`、`list_tools` | 知识库检索 |
| `AgenticMemoryMiddleware` | [`_longterm_memory/_agentic_memory/_middleware.py:359`](../../agentscope/src/agentscope/middleware/_longterm_memory/_agentic_memory/_middleware.py#L359) | `on_system_prompt`、`on_reply`、`on_reasoning` | Agentic 长期记忆 |
| `Mem0Middleware` | [`_longterm_memory/_mem0/_middleware.py:101`](../../agentscope/src/agentscope/middleware/_longterm_memory/_mem0/_middleware.py#L101) | `on_reply`、`on_system_prompt`、`list_tools` | Mem0 长期记忆 |
| `ReMeMiddleware` | [`_longterm_memory/_reme/_middleware.py:88`](../../agentscope/src/agentscope/middleware/_longterm_memory/_reme/_middleware.py#L88) | `on_reply`、`on_reasoning`、`on_system_prompt`、`list_tools` | ReMe 长期记忆 |
| `TTSMiddleware` | [`_tts_middleware.py:25`](../../agentscope/src/agentscope/middleware/_tts_middleware.py#L25) | `on_reply` | 语音合成 |

## 3. Invariants（必须保持的约束）

1. **钩子是可选的，检测靠类上的方法覆盖。**
   `is_implemented` 比较 `getattr(type(self), hook_name)` 与 `MiddlewareBase.hook` 是否为同一对象（[`_base.py:64`](../../agentscope/src/agentscope/middleware/_base.py#L64)）。只实现需要的钩子即可；未实现的钩子在基类里会抛 `RuntimeError`。实例级 `setattr` 不会被识别。

2. **中间件只在 Agent 构造时分桶一次。**
   `Agent.__init__` 按 `is_implemented` 生成 7 个列表（[`_agent.py:237`](../../agentscope/src/agentscope/agent/_agent.py#L237)）。构造后往 `middlewares` 列表里加对象、或修改类方法，都不会进入已生成的分桶；必须重建 Agent。

3. **Onion 钩子的顺序是“先注册的最外层”。**
   Agent 按 `middlewares` 列表顺序执行链：第一个中间件最先执行前置逻辑，最后执行后置逻辑（[`_agent.py:963`](../../agentscope/src/agentscope/agent/_agent.py#L963)、[`_agent.py:2815`](../../agentscope/src/agentscope/agent/_agent.py#L2815)）。

4. **`on_system_prompt` 是顺序变换，不是洋葱。**
   每个中间件接收上一个的输出并返回新字符串（[`_agent.py:3362`](../../agentscope/src/agentscope/agent/_agent.py#L3362)）。

5. **`on_reply` 可以吞掉 `ReplyEndEvent`，但有防忙循环保护。**
   吞掉事件会强制再来一轮；连续两次无推理/行动进展会抛 `RuntimeError`（[`_agent.py:1198`](../../agentscope/src/agentscope/agent/_agent.py#L1198)）。中断结束不能被吞掉继续。

6. **`list_tools` 不会自动进入 Toolkit。**
   `Agent` 构造时不会遍历中间件注册工具；SDK 用法需要显式 `Toolkit(tools=await mw.list_tools())`，服务层在 [`app/_service/_toolkit.py:283`](../../agentscope/src/agentscope/app/_service/_toolkit.py#L283) 才自动收集。

7. **中间件运行状态应放在 `agent.state.middle_context`。**
   内置预算中间件明确把自己设计成“实例无状态、状态按 `get_middleware_key()` 存进 `middle_context`”（[`_budget.py:81`](../../agentscope/src/agentscope/middleware/_budget.py#L81)），因此同一实例可被多个 Agent 共享，也能跨 HITL 恢复。

8. **`on_acting` 只包裹 `toolkit.call_tool`。**
   权限、输入校验、上下文写入都在它外面（[`_base.py:130`](../../agentscope/src/agentscope/middleware/_base.py#L130)）。DENY 和外部工具都不经过 `on_acting`。

9. **`on_check_permission` 收到的是深拷贝。**
   Agent 在进入链前 `deepcopy` 了 `tool_call` 和 `tool_input`（[`_agent.py:2412`](../../agentscope/src/agentscope/agent/_agent.py#L2412)）；修改副本不会改变最终调用。不调用 `next_handler` 就等于绕过内置权限引擎。

10. **`Agent` 实例不是并发安全的。**
    中间件共享 `agent.model`、`agent.state` 等可变字段；不能靠中间件解决同一 Agent 的并发 `reply()` 问题。

## 4. Side Effects（可观察副作用）

- 修改 `agent.state.middle_context`（预算、路由、记忆等跨回复状态）。
- 修改 `agent.model`（模型路由在回复期间临时替换，`finally` 恢复，[`_model_router.py:89`](../../agentscope/src/agentscope/middleware/_model_router.py#L89)）。
- 向 `agent.state.context` 注入 `HintBlock` / `Msg`（预算、转向、记忆）。
- 改写系统提示（`on_system_prompt`）。
- 调用外部系统（分类模型、RAG 向量库、Mem0/ReMe、Tracing exporter、TTS）。

## 5. Verification（验证锚点）

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/middleware_test.py tests/middleware_budget_test.py \
       tests/middleware_model_router_test.py tests/middleware_steering_queue_test.py \
       tests/middleware_rag_test.py tests/middleware_filesystem_memory_test.py \
       tests/middleware_background_acting_test.py tests/compress_context_test.py
```

对应测试文件：

- [`tests/middleware_test.py`](../../agentscope/tests/middleware_test.py)
- [`tests/middleware_budget_test.py`](../../agentscope/tests/middleware_budget_test.py)
- [`tests/middleware_model_router_test.py`](../../agentscope/tests/middleware_model_router_test.py)
- [`tests/middleware_steering_queue_test.py`](../../agentscope/tests/middleware_steering_queue_test.py)
- [`tests/middleware_rag_test.py`](../../agentscope/tests/middleware_rag_test.py)
- [`tests/middleware_filesystem_memory_test.py`](../../agentscope/tests/middleware_filesystem_memory_test.py)
- [`tests/middleware_background_acting_test.py`](../../agentscope/tests/middleware_background_acting_test.py)
- [`tests/compress_context_test.py`](../../agentscope/tests/compress_context_test.py)
