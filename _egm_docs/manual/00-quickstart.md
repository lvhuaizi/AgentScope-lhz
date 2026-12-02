# 00 · 最小可运行骨架

> 目标：先跑通一个 Agent，再读后面的机制章节。安装命令从仓库根目录（与 `agentscope/` 同级）执行；运行/测试命令在 `agentscope/` 下执行。

## 1. 前置条件

- Python **3.11+**（[`pyproject.toml:20`](../../agentscope/pyproject.toml#L20)）。
- 一个可用的模型凭证。下面的示例使用 DashScope；换成 OpenAI/Anthropic 时只需替换模型类与凭证类。
- 如果使用 MCP 的 stdio 示例，需要 Node.js / `npx`；如果用 Docker/K8s 等工作空间后端，需要对应环境。

## 2. 安装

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

基础依赖已经包含 `openai`、`anthropic`、`dashscope`、`mcp` 等（[`pyproject.toml:21`](../../agentscope/pyproject.toml#L21)）。只有在使用 Gemini/Ollama/xAI 等可选适配时才需要额外 extras：

```bash
uv pip install -e ".[models]"
```

## 3. 配置凭证

在 [DashScope 控制台](https://dashscope.console.aliyun.com/) 创建 API key，然后设置环境变量：

```bash
# Linux / macOS
export DASHSCOPE_API_KEY="sk-..."

# Windows PowerShell
$env:DASHSCOPE_API_KEY="sk-..."
```

如果不用 DashScope，把 `DashScopeChatModel` / `DashScopeCredential` 换成对应厂商的模型/凭证类；可用 [`model/__init__.py`](../../agentscope/src/agentscope/model/__init__.py) 和 [`credential/__init__.py`](../../agentscope/src/agentscope/credential/__init__.py) 的导出列表确认类名。

## 4. 最小 Agent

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

- `UserMsg` 会把字符串自动包成 `TextBlock`（[`UserMsg`](../../agentscope/src/agentscope/message/_base.py#L585)）。
- `reply` 返回最终 `Msg`；`get_text_content()` 只拼接顶层文本块（[`get_text_content`](../../agentscope/src/agentscope/message/_base.py#L160)）。
- 这个最小示例**不挂工具**，确保第一次运行就能拿到回复。工具调用、用户确认与 HITL 往返见 [01-agent-loop.md](01-agent-loop.md) §5。
- 如果一定要在示例里用 `Bash`：只有**非只读**命令才会触发确认；`ls` / `find` 等只读命令会走只读快速路径自动 `ALLOW`。Windows 上 `Bash` 实际走 `cmd /c`，可以改用 `PowerShell()`。SDK 脚本没有交互确认 UI；需要确认时按 01 §5 用 `UserConfirmResultEvent` 完成往返。

## 5. 流式消费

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

- `reply_stream` 默认过滤最终 `Msg`；只有 `yield_final_msg=True` 才会把它交给调用方（[`reply_stream`](../../agentscope/src/agentscope/agent/_agent.py#L283)）。
- `AgentEvent` 是联合类型别名，基类是 `EventBase`（[`event/_event.py:69`](../../agentscope/src/agentscope/event/_event.py#L69)、[`event/_event.py:591`](../../agentscope/src/agentscope/event/_event.py#L591)）。完整事件表见 [01-agent-loop.md](01-agent-loop.md) §3。

## 6. 最小自定义工具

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

`FunctionTool` 从函数签名和 docstring 自动生成 JSON schema（[`FunctionTool.__init__`](../../agentscope/src/agentscope/tool/_adapters.py#L57)）。**非只读**的自定义函数工具默认 `ASK`；示例里的 `get_weather` 标了 `is_read_only=True`，会走只读快速路径自动 `ALLOW`，所以不会触发确认（[`permission/_engine.py:659`](../../agentscope/src/agentscope/permission/_engine.py#L659)）。如果要强制确认，不要标只读，或用权限规则/中间件拦截。

## 7. 接下来读什么

- 循环、事件、HITL：[01-agent-loop.md](01-agent-loop.md)
- 中间件：[02-middleware.md](02-middleware.md)
- Skill：[03-skill.md](03-skill.md)
- MCP：[04-mcp.md](04-mcp.md)
- 完整可运行示例：[`examples/console`](../../agentscope/examples/console/README.md)
