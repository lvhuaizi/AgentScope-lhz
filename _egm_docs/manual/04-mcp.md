# 04 · MCP：连接、发现、包装与权限

> 目标：你能为场景选择正确的 stdio/HTTP、stateful/stateless 组合，理解工具从“服务器发现”到“模型调用”的完整路径，并知道权限模式、生命周期和信任边界上的约束。
> 前置：先读 [01-agent-loop.md](01-agent-loop.md) 的权限与 HITL 小节。

## 1. 本章解决什么问题

先定义几个词：

- **MCP（Model Context Protocol）**：让 Agent 通过统一协议使用外部工具的协议。
- **SSE（Server-Sent Events）**：服务器推送事件的长连接 HTTP 传输。
- **Streamable HTTP**：MCP 的 HTTP 传输方式；AgentScope 通过 `HttpMCPConfig` 配置，具体走 SSE 还是 Streamable HTTP 由 URL 路径推断。

AgentScope 的接入目标：

- 不要求你为每个 MCP Server 写适配器；
- 同时支持本地子进程（stdio）和远程 HTTP；
- 既支持长连接（stateful），也支持每次调用临时连接（stateless）；
- 把 MCP 工具包装成 `ToolBase`，直接进入 `Toolkit`、权限引擎和工具组。

## 2. 两张图：装配期与运行期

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

## 3. 关键对象

| 对象 | 位置 | 职责 |
|---|---|---|
| `StdioMCPConfig` | [`mcp/_config.py:9`](../../agentscope/src/agentscope/mcp/_config.py#L9) | 本地子进程配置 |
| `HttpMCPConfig` | [`mcp/_config.py:44`](../../agentscope/src/agentscope/mcp/_config.py#L44) | HTTP 配置（SSE / Streamable HTTP 共用） |
| `MCPClient` | [`mcp/_mcp_client.py:32`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L32) | 连接、发现、缓存、工具获取 |
| `MCPClient.connect` | [`_mcp_client.py:397`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L397) | stateful 连接；stateless 为空操作 |
| `MCPClient.close` | [`_mcp_client.py:477`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L477) | 关闭 stateful 连接 |
| `MCPClient.list_raw_tools` | [`_mcp_client.py:537`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L537) | 返回过滤前的原始 `mcp.types.Tool` |
| `MCPClient.list_tools` | [`_mcp_client.py:618`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L618) | 返回 `list[ToolBase]`，实际元素是 `MCPTool` |
| `MCPClient.get_tool` | [`_mcp_client.py:634`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L634) | 按名称取单个 `MCPTool` |
| `MCPTool` | [`tool/_adapters.py:236`](../../agentscope/src/agentscope/tool/_adapters.py#L236) | 把 MCP 工具包装成 `ToolBase` |
| `Toolkit` | [`tool/_toolkit.py:66`](../../agentscope/src/agentscope/tool/_toolkit.py#L66) | 注册 MCP 客户端并汇总工具 |

## 4. 组合选择：stateful / stateless × stdio / HTTP

`is_stateful` 是 **`MCPClient` 的字段**，不在 `StdioMCPConfig` / `HttpMCPConfig` 上。

| 组合 | 客户端参数 | 配置类 | 生命周期 |
|---|---|---|---|
| 本地 stdio | `is_stateful=True`（必须） | `StdioMCPConfig(command, args, env, cwd)` | `connect()` / `close()` |
| 远程 HTTP + stateful | `is_stateful=True` | `HttpMCPConfig(url, headers, timeout)` | `connect()` / `close()` |
| 远程 HTTP + stateless | `is_stateful=False` | `HttpMCPConfig(url, headers, timeout)` | 无需 connect/close |

传输选择：

- `stdio_mcp` → `stdio_client`（[`_mcp_client.py:217`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L217)、[`_mcp_client.py:223`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L223)）。
- `http_mcp` 且 URL 路径以 `/sse` 或 `/messages/` 结尾 → `sse_client`（[`_mcp_client.py:277`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L277)、[`_mcp_client.py:268`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L268)）。
- 其余 `http_mcp` → Streamable HTTP（[`_mcp_client.py:286`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L286)）。

**判断规则**：

- 需要复用会话、服务器端有状态、或要接收 `tools/list_changed` 通知 → stateful。
- 一次性查询、无状态 API、不想管理生命周期 → stateless（仅 HTTP）。
- URL 推断只是 AgentScope 的兼容约定；如果服务器给出非 `/sse` 的 SSE 地址，会被当成 Streamable HTTP。部署时应确认服务器实际支持的传输。

## 5. 调用链

### 5.1 连接

[`MCPClient.connect`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L397)：

1. 非 stateful 直接返回。
2. 已连接 / 正在连接 → `RuntimeError`。
3. 创建 SDK client（`mode="auto"` 自动协商协议，[`_mcp_client.py:234`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L234)）。
4. 启动 `_lifecycle_task` 持有 `async with client` 上下文（[`_mcp_client.py:426`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L426)）。
5. 等待 ready，设置 `_is_connected=True`。

关闭：[`MCPClient.close`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L477) 设置 `close_requested`，等待生命周期任务退出，清空 `_client`、`_cached_tools`、`_is_connected`。

### 5.2 工具发现、缓存与每步成本

[`MCPClient.list_raw_tools`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L537)：

1. `_discover_tools()`。
2. 按 `enable_tools` / `disable_tools` 过滤。

`_discover_tools`（[`_mcp_client.py:567`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L567)）：

- stateful：直接 `_fetch_tools()`。
- stateless：多个调用者共享一个 `_discovery_task`，用 `asyncio.shield` 防止一个调用者的取消影响其他调用者。

`_fetch_tools`（[`_mcp_client.py:592`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L592)）用 `cache_mode="refresh"` 拉取；如果 `_tool_list_generation` 或 `_runtime_headers_generation` 在拉取期间变化，重试一次，仍变化则抛 `RuntimeError`。

缓存失效的两个来源：

1. 服务器通知 `notifications/tools/list_changed` → `_handle_server_message` 清空 `_cached_tools`（[`_mcp_client.py:246`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L246)）。
2. `set_runtime_headers` 改变有效请求头 → 同样清空缓存（[`_mcp_client.py:393`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L393)）。

**性能注意**：缓存并不能避免每步发现。每个推理步都会调用 `_prepare_model_input` → `get_tool_schemas` → `_get_available_tools`，后者对每个激活组的 MCP 调 `client.list_tools()`（[`_agent.py:3397`](../../agentscope/src/agentscope/agent/_agent.py#L3397)、[`_toolkit.py:526`](../../agentscope/src/agentscope/tool/_toolkit.py#L526)）。stateful MCP 的 `_discover_tools` 无条件走 `_fetch_tools()`，并 `cache_mode="refresh"`。`Toolkit.call_tool` 每次工具调用还会再构建一次可用工具表。MCP 数量多、服务器慢时，这会直接增加每步延迟。

### 5.3 包装成 `MCPTool`

[`MCPClient.get_tool`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L634) 根据连接类型创建 `MCPTool`：

- stateless：传 `client_gen=self._get_client_gen`；
- stateful：先 `_validate_connection()`，再传 `session=self._client`。

`MCPTool.__init__`（[`_adapters.py:249`](../../agentscope/src/agentscope/tool/_adapters.py#L249)）做四件关键事：

1. **工具名消毒**：`mcp__{server}__{sanitized_tool}`，非法字符替换为 `x`（[`_adapters.py:299`](../../agentscope/src/agentscope/tool/_adapters.py#L299)）。服务端调用仍用原始 `tool.name`。
2. **保留完整 schema**：包括 `$defs`、`anyOf` 等（[`_adapters.py:310`](../../agentscope/src/agentscope/tool/_adapters.py#L310)）。
3. **只读标注**：MCP 服务器的注解是 `readOnlyHint`；`MCPTool` 内部字段是 `is_read_only`。只有 `trust_annotations=True` 时才把前者转成后者（[`_adapters.py:324`](../../agentscope/src/agentscope/tool/_adapters.py#L324)）。
4. **并发与状态**：`is_concurrency_safe = False`（[`_adapters.py:321`](../../agentscope/src/agentscope/tool/_adapters.py#L321)），所以 MCP 工具总是进入顺序批；`is_state_injected = False`（[`_adapters.py:246`](../../agentscope/src/agentscope/tool/_adapters.py#L246)），不把 `AgentState` 交给外部服务器。

### 5.4 进入 Toolkit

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

`Toolkit.__init__` 会校验 stateful 客户端已连接（[`_toolkit.py:145`](../../agentscope/src/agentscope/tool/_toolkit.py#L145)）。

`_get_available_tools`（[`_toolkit.py:473`](../../agentscope/src/agentscope/tool/_toolkit.py#L473)）对每个激活组里的 MCP 客户端：

```python
cache_tools.extend(sorted(await client.list_tools(), key=lambda tool: tool.name))
```

排序是为了稳定 prompt 缓存（[`_toolkit.py:528`](../../agentscope/src/agentscope/tool/_toolkit.py#L528)）。**一个 MCP 不可达只会被跳过并记录 warning，不会拖垮整次回复**（[`_toolkit.py:535`](../../agentscope/src/agentscope/tool/_toolkit.py#L535)）——代价是该服务器的工具在本轮消失。

如果注册了自定义工具组，`Toolkit` 还会加入内置 `reset_tools` 元工具；模型通过它自行激活/停用非 `basic` 组（[`tool/_builtin/_meta.py:21`](../../agentscope/src/agentscope/tool/_builtin/_meta.py#L21)、[`_toolkit.py:503`](../../agentscope/src/agentscope/tool/_toolkit.py#L503)）。`reset_tools` 的 schema 会列出所有非 basic 组的名称和描述（[`_meta.py:59`](../../agentscope/src/agentscope/tool/_builtin/_meta.py#L59)），所以**工具组不是安全边界**，只是按需加载。

### 5.5 权限：默认值不是无条件 ASK

`MCPTool.check_permissions`（[`_adapters.py:358`](../../agentscope/src/agentscope/tool/_adapters.py#L358)）：

- `is_read_only=True` → `ALLOW`；
- 否则 → `ASK`（“MCP tools must be explicitly allowed by the user.”）。

但最终决策由 `PermissionMode` 和规则决定（[`permission/_engine.py:104`](../../agentscope/src/agentscope/permission/_engine.py#L104)）。非只读 MCP 工具的实际行为：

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

### 5.6 执行

模型返回的 tool call 名是 `mcp__{server}__{tool}`，`Toolkit.call_tool` 找到对应 `MCPTool` 后：

1. `is_state_injected=False`，不注入 `_agent_state`（[`_toolkit.py:306`](../../agentscope/src/agentscope/tool/_toolkit.py#L306)）；
2. 调用 `tool(**kwargs)`；
3. `MCPTool.call`（[`_adapters.py:381`](../../agentscope/src/agentscope/tool/_adapters.py#L381)）：
   - `stream_progress=False` → 收集最终 chunk；
   - `stream_progress=True` → 返回 `_stream_call` 异步生成器。
4. `_stream_call`（[`_adapters.py:413`](../../agentscope/src/agentscope/tool/_adapters.py#L413)）：
   - 创建 `progress_queue`（最多 1024 条，[`_adapters.py:419`](../../agentscope/src/agentscope/tool/_adapters.py#L419)）；
   - 用 `client.call_tool(self._tool.name, arguments=kwargs, read_timeout_seconds=timeout, progress_callback=...)` 调用原始工具（[`_adapters.py:464`](../../agentscope/src/agentscope/tool/_adapters.py#L464)）；
   - 把 MCP 的 `TextContent` / 图片 / 音频 / 嵌入资源转成 `TextBlock` / `DataBlock`（[`_adapters.py:536`](../../agentscope/src/agentscope/tool/_adapters.py#L536)）；
   - `result.is_error` → `ToolResultState.ERROR`。

**事件转换不在 `Toolkit` 里**：`Toolkit.call_tool` 只 yield `ToolChunk` / `ToolResponse`（[`_toolkit.py:225`](../../agentscope/src/agentscope/tool/_toolkit.py#L225)）。把 `ToolChunk` 转成 `ToolResultTextDeltaEvent` 等事件的是 Agent 的 [`_convert_tool_chunk_to_event`](../../agentscope/src/agentscope/agent/_agent.py#L4067)，由 `_execute_tool_call` 和批执行器调用。

## 6. 生命周期与失败语义

### 6.1 stateful

- 需要显式 `connect()` / `close()`；`close()` 默认忽略清理错误（[`_mcp_client.py:477`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L477)）。
- **没有自动重连或健康检查**。生命周期任务异常退出后，`_is_connected` 不会自动复位；后续 `connect()` 可能因“already connected/in progress”拒绝，通常需要先 `close()` 再 `connect()`。
- 谁 `connect` 谁 `close`。服务层通常由工作空间/生命周期管理器持有；SDK 里要自己用 `try/finally`。

### 6.2 stateless

- 不需要 `connect()` / `close()`。
- 每次工具调用创建一个临时 SDK client；工具发现由 `_discovery_task` 在并发调用者之间共享。
- 取消一个调用者不会取消共享的发现任务（`asyncio.shield`）。

### 6.3 失败表现

- `list_tools` 失败：`Toolkit` 跳过该服务器并 warning，工具在本轮消失（[`_toolkit.py:535`](../../agentscope/src/agentscope/tool/_toolkit.py#L535)）。
- 工具调用失败：`Toolkit.call_tool` 捕获 `mcp.shared.exceptions.MCPError`，返回 `ToolResultState.ERROR` 的 `ToolChunk`（[`_toolkit.py:343`](../../agentscope/src/agentscope/tool/_toolkit.py#L343)）。
- 调用超时：由 `execution_timeout` 控制，传给 `client.call_tool(read_timeout_seconds=...)`。

## 7. 信任边界

MCP 的安全问题不只在权限：

1. **权限边界**：谁能调用哪个工具，由 `PermissionMode` + 规则 + `MCPTool.check_permissions` 决定。
2. **内容信任边界**：MCP 服务器提供的工具描述、输入 schema、工具结果会**原样进入模型上下文**（[`_adapters.py:308`](../../agentscope/src/agentscope/tool/_adapters.py#L308)、[`_adapters.py:536`](../../agentscope/src/agentscope/tool/_adapters.py#L536)）。`trust_annotations=False` 只关闭 `readOnlyHint`，不是内容信任开关。恶意服务器可以在描述或结果里做提示注入。
3. **进程/供应链边界**：stdio 会执行配置里的 `command` / `args` / `env` / `cwd`（[`mcp/_config.py:9`](../../agentscope/src/agentscope/mcp/_config.py#L9)）。如果 MCP 配置来自 Hub 卡片或用户输入，就可能变成“远程指定本地命令执行”。

建议：

- 只接入可信服务器；对第三方 MCP 做白名单、固定命令与版本。
- 不要把 `trust_annotations=True` 当成“内容可信”；它只影响只读自动放行。
- 对无人值守场景，优先 `DONT_ASK`，并显式配置 allow 规则。
- 对工具结果做必要的审查/截断，尤其是来自不可信服务器的文本。

## 8. 开发配方

### 8.1 接入本地 stdio MCP Server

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

### 8.2 接入无状态 HTTP MCP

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

### 8.3 接入有状态 HTTP MCP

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

### 8.4 只暴露部分工具

```python
client = MCPClient(
    ...,
    enable_tools=["read_file", "list_directory"],
    # 或 disable_tools=["delete_file"],
)
```

两者不能重叠（[`_mcp_client.py:207`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L207)）。

### 8.5 控制只读与信任

```python
client = MCPClient(
    ...,
    trust_annotations=False,
)
```

- `trust_annotations=True`（默认）：带 `readOnlyHint` 的工具在权限引擎里可被当成只读并自动 `ALLOW`。
- `trust_annotations=False`：只读提示被忽略，MCP 工具走普通 `ASK`/模式决策。
- 它**不**审查工具描述、schema 或结果内容。

### 8.6 流式 progress

```python
client = MCPClient(..., stream_progress=True)
```

`MCPTool.call` 返回异步生成器；Agent 的工具执行层再把 `ToolChunk` 转成 `ToolResultTextDeltaEvent` 等事件。

注意：

- progress 是**快照**，最多保留 1024 条，溢出丢最旧；
- 不能假设每条 progress 都送达；
- 最终结果单独发送，不受 progress 丢弃影响（[`_adapters.py:387`](../../agentscope/src/agentscope/tool/_adapters.py#L387)）。

### 8.7 按请求更新 HTTP 请求头

```python
await client.set_runtime_headers({"Authorization": f"Bearer {token}"})
```

限制：

- 仅 Streamable HTTP；SSE 或 stdio 会 `ValueError`（[`_mcp_client.py:352`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L352)）；
- 不能设置 `connection` / `content-length` / `host` / `transfer-encoding`（[`_mcp_client.py:84`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L84)）；
- 已经开始的调用保留旧头；长连接的 GET 流头在建立时固定；
- 改变有效头会清空工具缓存。

### 8.8 沙箱内的 MCP（Phase 1 预留）

> 本节不是可运行配方。Pilot 不展开 `workspace` / 沙箱；Phase 1 的 workspace 章节才会给出完整的网关接入示例。下面只说明类型关系，避免把它误写成 `MCPTool`。

工作空间提供网关：

- [`GatewayMCPClient`](../../agentscope/src/agentscope/workspace/_gateway_client.py#L189) 继承 `MCPClient`；
- [`GatewayMCPTool`](../../agentscope/src/agentscope/workspace/_gateway_client.py#L57) 实现 `ToolBase`。

它们在接口上兼容，但 `GatewayMCPTool` **不是** `MCPTool` 的子类；`isinstance(tool, MCPTool)` 为 False。对上层来说仍然按 `MCPClient` / `ToolBase` 使用，传输由工作空间代理。详见 Phase 1 的 `workspace` 章节。

## 9. 常见坑

1. **`name` 里有非法字符。**
   只允许 `[a-zA-Z0-9_-]+`（[`_mcp_client.py:175`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L175)）。中文、点号、冒号都会构造失败。

2. **stdio 配了 stateless。**
   直接 `ValueError`。stdio 必须 stateful（[`_mcp_client.py:183`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L183)）。

3. **忘了 `connect()` 就放进 Toolkit。**
   `Toolkit.__init__` 会检查 stateful 的 `is_connected` 并报错（[`_toolkit.py:145`](../../agentscope/src/agentscope/tool/_toolkit.py#L145)）。

4. **以为 SSE 由 `type` 决定。**
   不是。`HttpMCPConfig` 只有 `type="http_mcp"`；SSE 由 URL 路径推断（[`_mcp_client.py:277`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L277)）。

5. **一个 MCP 服务器不可达，以为整次回复会失败。**
   `Toolkit` 会跳过不可达的客户端并 warning（[`_toolkit.py:535`](../../agentscope/src/agentscope/tool/_toolkit.py#L535)），但该服务器的工具会从本轮消失。`MCPClient` 不会自动重连。

6. **工具名对不上。**
   模型看到的是 `mcp__{server}__{sanitized_tool}`；服务端调用用的是原始 `tool.name`。权限规则/日志按原始名匹配会匹配不到。

7. **以为 MCP 工具默认一定 ASK。**
   默认模式且无 allow 规则时才是 ASK；`DONT_ASK` 会转 DENY，`BYPASS` 会放行，`EXPLORE` 会拒绝非只读工具。见 §5.5。

8. **`stream_progress` 期待无损日志。**
   它是快照，不是事件日志；最多 1024 条，溢出丢最旧。事件转换发生在 Agent 层，不在 `Toolkit`。

9. **运行时头用在 SSE 上。**
   `set_runtime_headers` 只支持 Streamable HTTP（[`_mcp_client.py:352`](../../agentscope/src/agentscope/mcp/_mcp_client.py#L352)）。

10. **MCP 工具拿不到 `AgentState`。**
    `is_state_injected=False` 是安全设计；需要上下文的逻辑放在 Agent 中间件或包装工具里。

11. **以为 MCP 工具可以并发。**
    `MCPTool.is_concurrency_safe=False`（[`_adapters.py:321`](../../agentscope/src/agentscope/tool/_adapters.py#L321)），总是进入顺序批。

12. **以为工具组能隔离 MCP 工具。**
    模型可以调用 `reset_tools` 自行激活非 basic 组；组只省上下文，不控权限。

## 10. 测试锚点

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/mcp_client_reconnect_test.py tests/mcp_client_list_changed_test.py \
       tests/mcp_streamable_http_client_test.py tests/mcp_sse_client_test.py \
       tests/mcp_progress_test.py tests/mcp_rename_test.py \
       tests/mcp_annotation_trust_test.py tests/mcp_tool_result_test.py \
       tests/mcp_runtime_headers_test.py tests/mcp_gateway_headers_discovery_test.py
```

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

## 11. 下一步

Pilot 的四个模块到此结束。Phase 1 会扩展 `workspace` / 沙箱、`permission` / HITL、`rag` / 长期记忆、`tool` 内置工具，以及 `app` 服务层。路线图以 [README.md](../README.md) 为准。
对应契约：[contracts/mcp.md](../contracts/mcp.md)。
