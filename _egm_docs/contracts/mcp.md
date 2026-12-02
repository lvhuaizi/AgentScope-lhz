# `mcp` 模块契约

> EGM Peanut。描述 `agentscope/src/agentscope/mcp/` 及其在 `tool` 中的适配层。
> 对应手册：[manual/04-mcp.md](../manual/04-mcp.md)；仓库地图：[00-repo-map.md](../00-repo-map.md)。

## 1. 模块职责

MCP 模块把外部 MCP Server 的工具接入 AgentScope：

1. 用 `MCPClient` 管理连接（stdio / SSE / Streamable HTTP，stateful / stateless）。
2. 发现、缓存、过滤工具。
3. 把每个 MCP 工具包装成 `MCPTool`，使其满足 `ToolBase` 协议并进入 `Toolkit`。

公开入口见 [`mcp/__init__.py`](../../agentscope/src/agentscope/mcp/__init__.py#L1)。

## 2. Interface（公开接口）

| 符号 | 位置 | 说明 |
|---|---|---|
| `StdioMCPConfig` | [`mcp/_config.py:9`](../../agentscope/src/agentscope/mcp/_config.py#L9) | `command`、`args`、`env`、`cwd`、`encoding_error_handler` |
| `HttpMCPConfig` | [`mcp/_config.py:44`](../../agentscope/src/agentscope/mcp/_config.py#L44) | `url`、`headers`、`timeout` |
| `MCPClient` | [`mcp/_mcp_client.py:32`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L32) | 统一客户端 |
| `MCPClient.connect` | [`_mcp_client.py:397`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L397) | stateful 连接；stateless 为空操作 |
| `MCPClient.close` | [`_mcp_client.py:477`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L477) | 关闭 stateful 连接 |
| `MCPClient.list_raw_tools` | [`_mcp_client.py:537`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L537) | 返回过滤前的原始 `mcp.types.Tool` |
| `MCPClient.list_tools` | [`_mcp_client.py:618`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L618) | 返回 `list[ToolBase]`，实际元素为 `MCPTool` |
| `MCPClient.get_tool` | [`_mcp_client.py:634`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L634) | 按名称取单个 `MCPTool` |
| `MCPClient.set_runtime_headers` | [`_mcp_client.py:317`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L317) | 仅 Streamable HTTP；热更新请求头 |
| `MCPTool` | [`tool/_adapters.py:236`](../../agentscope/src/agentscope/tool/_adapters.py#L236) | MCP 工具的 `ToolBase` 适配器 |
| `GatewayMCPClient` | [`workspace/_gateway_client.py:189`](../../agentscope/src/agentscope/workspace/_gateway_client.py#L189) | 沙箱网关客户端，继承 `MCPClient` |
| `GatewayMCPTool` | [`workspace/_gateway_client.py:57`](../../agentscope/src/agentscope/workspace/_gateway_client.py#L57) | 沙箱网关工具，实现 `ToolBase`，**不是** `MCPTool` 子类 |

### 2.1 `MCPClient` 关键字段

| 字段 | 位置 | 语义 |
|---|---|---|
| `name` | [`_mcp_client.py:93`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L93) | 服务器名；必须匹配 `[a-zA-Z0-9_-]+` |
| `is_stateful` | [`_mcp_client.py:98`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L98) | 是否需要显式 `connect()` / `close()`；**属于客户端，不属于配置类** |
| `mcp_config` | [`_mcp_client.py:107`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L107) | 以 `type` 为判别字段的联合类型 |
| `enable_tools` / `disable_tools` | [`_mcp_client.py:113`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L113) | 工具白/黑名单，不能重叠 |
| `execution_timeout` | [`_mcp_client.py:122`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L122) | 单次工具调用超时 |
| `stream_progress` | [`_mcp_client.py:125`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L125) | 是否返回 progress 流 |
| `trust_annotations` | [`_mcp_client.py:134`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L134) | 是否信任服务器的 `readOnlyHint` |

## 3. Invariants（必须保持的约束）

1. **`name` 必须是 `[a-zA-Z0-9_-]+`。**
   因为工具名会拼成 `mcp__{server}__{sanitized_tool}`，模型厂商对工具名有字符限制；非法名称在 `model_post_init` 直接 `ValueError`（[`_mcp_client.py:175`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L175)）。

2. **STDIO 必须 stateful。**
   `stdio_mcp` + `is_stateful=False` 会在构造时被拒绝（[`_mcp_client.py:183`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L183)）。

3. **stateful 客户端必须在进入 Toolkit 前连接。**
   `Toolkit.__init__` 检查每个 stateful MCP 的 `is_connected`，未连接就 `ValueError`（[`_toolkit.py:145`](../../agentscope/src/agentscope/tool/_toolkit.py#L145)）。

4. **传输方式由配置类型和 URL 路径决定。**
   - `stdio_mcp` → `stdio_client`（[`_mcp_client.py:217`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L217)、[`_mcp_client.py:223`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L223)）。
   - `http_mcp` 且路径以 `/sse` 或 `/messages/` 结尾 → `sse_client`（[`_mcp_client.py:277`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L277)）。
   - 其余 `http_mcp` → Streamable HTTP（[`_mcp_client.py:286`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L286)）。
   URL 推断只是兼容约定，不是协议保证。

5. **工具缓存会在两种情况下失效。**
   - 服务器发 `notifications/tools/list_changed`（[`_mcp_client.py:246`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L246)）。
   - `set_runtime_headers` 改变了有效请求头（[`_mcp_client.py:393`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L393)）。
   `_fetch_tools` 会在这两种 generation 变化时重试一次，仍变化则抛 `RuntimeError`（[`_mcp_client.py:592`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L592)）。

6. **一个不可达的 MCP 不能拖垮整次回复。**
   `Toolkit._get_available_tools` 对 `client.list_tools()` 的异常只记录 warning 并跳过该服务器（[`_toolkit.py:535`](../../agentscope/src/agentscope/tool/_toolkit.py#L535)）。代价是该服务器的工具在本轮消失。

7. **`MCPTool` 禁止状态注入。**
   `is_state_injected=False`（[`_adapters.py:246`](../../agentscope/src/agentscope/tool/_adapters.py#L246)），避免把内部 `AgentState` 交给外部服务器。

8. **`MCPTool` 默认不并发。**
   `is_concurrency_safe=False`（[`_adapters.py:321`](../../agentscope/src/agentscope/tool/_adapters.py#L321)），因此 `_batch_tool_calls` 会把 MCP 工具放进顺序批。

9. **工具名会被消毒。**
   MCP 工具名里的非法字符替换为 `x`，最终名称是 `mcp__{server}__{sanitized_tool}`（[`_adapters.py:299`](../../agentscope/src/agentscope/tool/_adapters.py#L299)）。服务端调用仍用原始 `tool.name`。

10. **只读提示只对可信服务器生效。**
    MCP 服务器的注解是 `readOnlyHint`；`MCPTool` 内部字段是 `is_read_only`。只有 `trust_annotations=True` 时才把前者转成后者（[`_adapters.py:324`](../../agentscope/src/agentscope/tool/_adapters.py#L324)）；否则 MCP 工具默认 `ASK`（[`_adapters.py:358`](../../agentscope/src/agentscope/tool/_adapters.py#L358)）。

11. **最终权限由权限模式决定，不是无条件 ASK。**
    `MCPTool.check_permissions` 对非只读工具返回 `ASK`，但 `PermissionEngine` 会按模式分派（[`permission/_engine.py:104`](../../agentscope/src/agentscope/permission/_engine.py#L104)）：
    - `DEFAULT`：无 allow 规则时 `ASK`；
    - `ACCEPT_EDITS`：通常 `ASK`；
    - `EXPLORE`：无 deny/ask 规则时，非只读操作 `DENY`（[`_engine.py:288`](../../agentscope/src/agentscope/permission/_engine.py#L288)）；ask 规则可转为 `ASK`（[`_engine.py:259`](../../agentscope/src/agentscope/permission/_engine.py#L259)）；
    - `BYPASS`：`ALLOW`，除非命中 deny/ask 规则（[`_engine.py:485`](../../agentscope/src/agentscope/permission/_engine.py#L485)）；
    - `DONT_ASK`：无匹配 allow 规则时，`ASK` 转 `DENY`（[`_engine.py:583`](../../agentscope/src/agentscope/permission/_engine.py#L583)）；只读快速路径和 allow 规则仍可 `ALLOW`（[`_engine.py:550`](../../agentscope/src/agentscope/permission/_engine.py#L550)、[`_engine.py:576`](../../agentscope/src/agentscope/permission/_engine.py#L576)）。

12. **progress 是尽力而为，不是无损日志。**
    最多保留 1024 条待发 progress，溢出丢最旧的；最终结果单独发送（[`_adapters.py:419`](../../agentscope/src/agentscope/tool/_adapters.py#L419)）。

13. **事件转换不在 `Toolkit`。**
    `Toolkit.call_tool` 只 yield `ToolChunk` / `ToolResponse`（[`_toolkit.py:225`](../../agentscope/src/agentscope/tool/_toolkit.py#L225)）；转成 `ToolResult*Event` 的是 Agent 的 `_convert_tool_chunk_to_event`（[`_agent.py:4067`](../../agentscope/src/agentscope/agent/_agent.py#L4067)）。

14. **stateful 没有自动重连。**
    `MCPClient` 不提供健康检查或自动重连；生命周期任务异常后，`_is_connected` 不会自动复位，通常需要显式 `close()` 再 `connect()`（[`_mcp_client.py:397`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L397)、[`_mcp_client.py:477`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L477)）。

15. **MCP 内容处于信任边界之外。**
    服务器提供的工具描述、输入 schema、工具结果会原样进入模型上下文（[`_adapters.py:308`](../../agentscope/src/agentscope/tool/_adapters.py#L308)、[`_adapters.py:536`](../../agentscope/src/agentscope/tool/_adapters.py#L536)）。`trust_annotations=False` 只关闭 `readOnlyHint`，不审查内容；stdio 还会执行配置里的命令（[`mcp/_config.py:9`](../../agentscope/src/agentscope/mcp/_config.py#L9)）。

## 4. Side Effects（可观察副作用）

- **进程/网络**：stdio 会启动子进程；HTTP 会发起网络请求。
- **连接生命周期**：stateful 连接由后台 `_lifecycle_task` 持有（[`_mcp_client.py:426`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L426)）。
- **缓存与每步发现**：`_cached_tools`、`_tool_list_generation`、`_runtime_headers_generation`；每个推理步的 `get_tool_schemas` 都会对激活组的 MCP 调 `list_tools()`，stateful 走 `cache_mode="refresh"`（[`_toolkit.py:526`](../../agentscope/src/agentscope/tool/_toolkit.py#L526)、[`_mcp_client.py:606`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L606)）。
- **运行时请求头**：`set_runtime_headers` 会改 `_http_client.headers`（[`_mcp_client.py:392`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L392)）。
- **工具结果**：`MCPTool._stream_call` 把 MCP 的 `TextContent` / 图片/音频/嵌入资源转成 AgentScope 的 `TextBlock` / `DataBlock`（[`_adapters.py:536`](../../agentscope/src/agentscope/tool/_adapters.py#L536)）。

## 5. Verification（验证锚点）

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

- [`tests/mcp_client_reconnect_test.py`](../../agentscope/tests/mcp_client_reconnect_test.py)
- [`tests/mcp_client_list_changed_test.py`](../../agentscope/tests/mcp_client_list_changed_test.py)
- [`tests/mcp_streamable_http_client_test.py`](../../agentscope/tests/mcp_streamable_http_client_test.py)
- [`tests/mcp_sse_client_test.py`](../../agentscope/tests/mcp_sse_client_test.py)
- [`tests/mcp_progress_test.py`](../../agentscope/tests/mcp_progress_test.py)
- [`tests/mcp_rename_test.py`](../../agentscope/tests/mcp_rename_test.py)
- [`tests/mcp_annotation_trust_test.py`](../../agentscope/tests/mcp_annotation_trust_test.py)
- [`tests/mcp_tool_result_test.py`](../../agentscope/tests/mcp_tool_result_test.py)
- [`tests/mcp_runtime_headers_test.py`](../../agentscope/tests/mcp_runtime_headers_test.py)
- [`tests/mcp_gateway_headers_discovery_test.py`](../../agentscope/tests/mcp_gateway_headers_discovery_test.py)

MCP 测试可能依赖外部服务器、`npx`、网络或容器；以测试文件内的 skip 条件为准。
