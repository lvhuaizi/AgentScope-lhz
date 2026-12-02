# 用 AgentScope 搭一个 Claude Code 式 Harness

> 面向：想做一个自己的 CLI coding agent 的工程师。
> 这份文档不讲"AgentScope 有哪些 API"，而是按一个真实应用从空目录到可用的顺序，讲清楚每一步装哪块、源码在哪、怎么验证。
>
> 基座：本仓库的 AgentScope `2.0.13dev`（[`_version.py`](agentscope/src/agentscope/_version.py)）。不依赖 LangChain 的 `deepagents`。如果你之前看过 deepagents 的方案，§9 有一张概念对照表，但本文的实现全部落在 AgentScope 的 `Agent / Toolkit / Workspace / PermissionEngine / Middleware` 上。

---

## 0. 先把 "harness" 这个词钉死

AgentScope 里没有 `Harness` 类。所谓 harness，不是某个对象，而是**把下面六件事组装成一个应用**：

| Claude Code 里的部件 | 在 AgentScope 里是什么 | 源码入口 |
|---|---|---|
| 推理-行动循环 | `Agent.reply_stream()` 里的 ReAct 循环 | [`_agent.py:283`](agentscope/src/agentscope/agent/_agent.py#L283)、[`_agent.py:1060`](agentscope/src/agentscope/agent/_agent.py#L1060)、[`_agent.py:3670`](agentscope/src/agentscope/agent/_agent.py#L3670) |
| Read / Write / Edit / Glob / Grep / Bash | `Workspace.list_tools()` 返回的六个 builtin tool | [`_base.py:595`](agentscope/src/agentscope/workspace/_base.py#L595)、[`_local_workspace.py:143`](agentscope/src/agentscope/workspace/_local_workspace.py#L143) |
| 权限 allow / ask / deny | `PermissionEngine` + `PermissionContext` + `PermissionRule` | [`_engine.py:17`](agentscope/src/agentscope/permission/_engine.py#L17)、[`_context.py:24`](agentscope/src/agentscope/permission/_context.py#L24) |
| HITL（写之前停下来问人） | `RequireUserConfirmEvent` / `UserConfirmResultEvent` | [`_event.py:446`](agentscope/src/agentscope/event/_event.py#L446)、[`_event.py:486`](agentscope/src/agentscope/event/_event.py#L486) |
| CLAUDE.md / 长期记忆 | `AgenticMemoryMiddleware` + `MEMORY.md`；项目约定也可以直接拼进 system prompt | [`_middleware.py:359`](agentscope/src/agentscope/middleware/_longterm_memory/_agentic_memory/_middleware.py#L359) |
| SKILL.md 渐进披露 | `LocalSkillLoader` + `SkillViewer`（工具名 `Skill`） | [`_local_loader.py:41`](agentscope/src/agentscope/skill/_local_loader.py#L41)、[`_skill.py:18`](agentscope/src/agentscope/tool/_builtin/_skill.py#L18) |
| 子代理 / Task 工具 | **核心层没有内置**；用自定义 `ToolBase` 包一个子 `Agent`，或用 app 层的 `AgentCreate` | [`_base.py:100`](agentscope/src/agentscope/tool/_base.py#L100)、[`_agent_create.py:146`](agentscope/src/agentscope/app/_tool/_agent_create.py#L146) |
| 流式 UI | `AgentEvent` 流 + `launch_console` / `launch_tui` | [`_console.py:251`](agentscope/src/agentscope/console/_console.py#L251)、[`_launcher.py:309`](agentscope/src/agentscope/tui/_launcher.py#L309) |

有两个容易踩的认知坑，先说清楚：

1. **`Agent` 不会自动给你挂工具。** 构造时 `self.toolkit = toolkit or Toolkit()`（[`_agent.py:220`](agentscope/src/agentscope/agent/_agent.py#L220)）。你不传 `Toolkit`，它就只会聊天。Claude Code 的"默认有一组文件工具"这件事，在 AgentScope 里等价于"你先 `await workspace.list_tools()`，再塞进 `Toolkit`"。
2. **`LocalWorkspace` 不是安全沙箱。** 它只是把 `Bash` 的 `cwd` 指到 `workdir`，绝对路径和 `cd ..` 仍然可达（[`_local_workspace.py:122`](agentscope/src/agentscope/workspace/_local_workspace.py#L122)、[`_backend.py:936`](agentscope/src/agentscope/tool/_builtin/_backend.py#L936)）。真正的隔离靠 `DockerWorkspace` / `E2BWorkspace` / `K8sWorkspace` 这些 backend。权限引擎是策略层，不是内核隔离层。

本文的目标应用先按"单机 CLI"做，最后再讲怎么换沙箱、怎么上服务层。

如果你只想先跑起来，按这个顺序读：**§1（循环）→ §2（workspace）→ §3.5（HITL 循环）→ §8.2（装配）**。其余章节是按需查阅。

---

## 1. 最小循环：先证明"模型 → 工具 → 模型"能转起来

### 做什么

只装配 `Agent` + 一个只读工具 `Glob`，让模型自己决定调用它。先不要权限、不要工作区、不要 UI。

```python
import asyncio

from agentscope.agent import Agent
from agentscope.credential import OpenAICredential
from agentscope.model import OpenAIChatModel
from agentscope.tool import Glob, Toolkit
from agentscope.message import UserMsg


async def main() -> None:
    model = OpenAIChatModel(
        credential=OpenAICredential(
            api_key="...",
            base_url="https://api.deepseek.com/v1",  # 任何 OpenAI 兼容端点
        ),
        model="deepseek-chat",
        stream=True,
        context_size=64_000,
    )

    agent = Agent(
        name="coder",
        system_prompt="You are a coding agent. Use tools when they help.",
        model=model,
        toolkit=Toolkit(tools=[Glob()]),
    )

    async for evt in agent.reply_stream(
        UserMsg("user", "列出当前目录下的 Python 文件"),
    ):
        print(type(evt).__name__, evt)


asyncio.run(main())
```

### 源码看哪

- `reply_stream` 的签名接受 `Msg`、`UserConfirmResultEvent`、`UserInterruptEvent`、`ExternalExecutionResultEvent`，说明一次 reply 可以在 HITL 处暂停后再续（[`_agent.py:283`](agentscope/src/agentscope/agent/_agent.py#L283)）。
- 真正的循环在 `_reply_impl`：`_next_action` 每轮返回 `Reasoning`、`Acting` 或 `Exit`（[`_agent.py:3670`](agentscope/src/agentscope/agent/_agent.py#L3670)），`_reply_impl` 按这三种分支推进（[`_agent.py:1175`](agentscope/src/agentscope/agent/_agent.py#L1175)）。
- `Reasoning` 调 `_reasoning`，`Acting` 调 `_execute_sequential_tool_calls` / `_execute_concurrent_tool_calls`，`Exit` 产出 `ReplyEndEvent` 和最终 `Msg`。
- 工具是否并发执行由 `is_concurrency_safe` 决定（[`_agent.py:2136`](agentscope/src/agentscope/agent/_agent.py#L2136)）。`Read` / `Glob` / `Grep` 是并发安全的；`Write` / `Edit` / `Bash` 不是。

### 怎么验证

跑上面的脚本，事件序列里应该能看到至少两次 `ModelCallStartEvent`：

1. 第一次模型决定调用 `Glob`；
2. `ToolCallEndEvent` → `ToolResultStartEvent` → `ToolResultEndEvent`；
3. 第二次 `ModelCallStartEvent`，模型基于工具结果给出文本；
4. `TextBlockDeltaEvent` → `ReplyEndEvent`。

如果只看到一次模型调用、没有任何 `ToolCall*`，通常是工具名没注册进 `Toolkit`，或者模型不知道该用工具。先把 `system_prompt` 写清楚，再确认 `Toolkit(tools=[...])` 里的实例确实有 `name` 和 `input_schema`。

---

## 2. 接真实文件系统：Workspace 决定"手和脚"

### 做什么

把 `LocalWorkspace` 作为工具来源和上下文 offloader。它是 Claude Code 里"项目目录"这一层的对应物。

```python
from agentscope.tool import AskUser, Toolkit
from agentscope.workspace import LocalWorkspace

async with LocalWorkspace(workdir="./workspace") as workspace:
    agent = Agent(
        name="coder",
        system_prompt="You are a coding agent working inside the workspace.",
        model=model,
        toolkit=Toolkit(
            tools=[*(await workspace.list_tools()), AskUser()],
            skills_or_loaders=await workspace.list_skills(),
        ),
        offloader=workspace,
    )
    await launch_console(agent)
```

`async with` 会调用 `initialize()`（[`_base.py:572`](agentscope/src/agentscope/workspace/_base.py#L572)），必须在 `list_tools()` 之前完成。`list_tools()` 返回的六个工具都绑定到 workspace 的 backend，文件 I/O 和命令执行都走同一套环境（[`_base.py:595`](agentscope/src/agentscope/workspace/_base.py#L595)）。

### 源码看哪

- `LocalWorkspace.__init__` 把 `workdir` 解析成绝对路径，并创建 `LocalBackend(workdir=...)`（[`_local_workspace.py:79`](agentscope/src/agentscope/workspace/_local_workspace.py#L79)、[`_local_workspace.py:129`](agentscope/src/agentscope/workspace/_local_workspace.py#L129)）。
- Windows 下 `list_tools()` 用 `PowerShell` 替代 `Bash`（[`_local_workspace.py:152`](agentscope/src/agentscope/workspace/_local_workspace.py#L152)）。这是跨平台应用要处理的第一个真实差异。
- `WorkspaceBase` 固定了目录布局：`data/`、`skills/`、`sessions/`、`.mcp`（[`_base.py:36`](agentscope/src/agentscope/workspace/_base.py#L36)）。你不需要自己设计这些目录。
- `Bash` 的 `cwd` 由 workspace 注入（[`_base.py:617`](agentscope/src/agentscope/workspace/_base.py#L617)），但 `LocalBackend.exec_shell` 是直接在宿主机 `create_subprocess_exec`（[`_backend.py:991`](agentscope/src/agentscope/tool/_builtin/_backend.py#L991)），不是 jail。
- 想换隔离环境，不改工具代码，只换 workspace：`DockerWorkspace`（[`_docker_workspace.py:43`](agentscope/src/agentscope/workspace/_docker/_docker_workspace.py#L43)）、`E2BWorkspace`（[`_e2b_workspace.py:75`](agentscope/src/agentscope/workspace/_e2b/_e2b_workspace.py#L75)）、`K8sWorkspace`、`OpenSandboxWorkspace`。它们都继承 `SandboxedWorkspaceBase`，对上层暴露同样的 `list_tools()` / `get_backend()`。

### 怎么验证

1. 让 agent "在当前目录创建一个 `note.md`，内容是 hello"，然后去磁盘确认文件真的出现；
2. 让 agent "运行 `pwd`"（Windows 上是 `Get-Location`），确认输出等于 workspace 的绝对路径；
3. 把 `workdir` 换成一个空目录，确认 `skills/`、`sessions/` 被自动创建；
4. 如果要验证隔离，换 `DockerWorkspace` 后让 agent `cat /etc/passwd`，确认读到的是容器内的文件，而不是宿主机。

---

## 3. 权限与 HITL：Claude Code 的 allow / ask / deny 怎么落地

这是整个 harness 里最值得认真做的一层。AgentScope 给的是一台可编程的策略引擎，不是几个布尔开关。

### 3.1 数据结构

```python
from agentscope.permission import (
    AdditionalWorkingDirectory,
    PermissionBehavior,
    PermissionContext,
    PermissionMode,
    PermissionRule,
)
from agentscope.state import AgentState

state = AgentState(
    session_id="session-1",
    permission_context=PermissionContext(
        mode=PermissionMode.DEFAULT,
        working_directories={
            "/abs/path/to/project": AdditionalWorkingDirectory(
                path="/abs/path/to/project",
                source="projectSettings",
            ),
        },
        allow_rules={
            "Bash": [
                PermissionRule(
                    tool_name="Bash",
                    rule_content="git status",
                    behavior=PermissionBehavior.ALLOW,
                    source="projectSettings",
                ),
            ],
        },
        deny_rules={},
        ask_rules={},
    ),
)
agent = Agent(..., state=state)
```

`PermissionContext` 只有 `mode`、`working_directories`、`allow_rules`、`deny_rules`、`ask_rules` 五个字段（[`_context.py:24`](agentscope/src/agentscope/permission/_context.py#L24)）。规则按工具名分组，`rule_content` 的语义由工具自己解释（[`_rule.py:8`](agentscope/src/agentscope/permission/_rule.py#L8)）。

### 3.2 五种模式分别解决什么问题

`PermissionMode` 的定义和适用场景在 [`_types.py:18`](agentscope/src/agentscope/permission/_types.py#L18)，这里只提炼工程上的用法：

| 模式 | 行为 | 你什么时候用 |
|---|---|---|
| `DEFAULT` | 除只读调用、匹配 allow 规则、工具自身返回 ALLOW 外，一律 ASK | 默认交互式 CLI，最安全 |
| `ACCEPT_EDITS` | 工作目录内的 Write/Edit 自动放行；文件系统类 Bash 命令只有在所有目标路径都在工作目录内时才自动放行 | 用户坐在旁边、快速迭代 |
| `EXPLORE` | 只读；任何修改类调用直接 DENY，allow 规则也救不回来 | "先看代码、别改"的规划模式 |
| `BYPASS` | 跳过所有安全 ASK，只保留用户显式 deny/ask 规则 | 只在容器/VM 里、完全信任 agent 时用 |
| `DONT_ASK` | 所有 ASK 转 DENY；工作目录内编辑仍自动放行 | 定时任务、后台运行、没人能回答确认框 |

`BYPASS` 和 `DONT_ASK` 的区别值得记一下：前者是"别烦我，直接干"，后者是"没人回答，默认拒绝"。后台任务用错模式，要么静默执行危险操作，要么把所有正常写入都拒掉。

### 3.3 求值顺序（决定你写的规则会不会生效）

每个模式都有自己的 `_check_<mode>` 方法，以 `DEFAULT` 为例（[`_engine.py:117`](agentscope/src/agentscope/permission/_engine.py#L117)）：

1. **Deny 规则** → DENY（最高优先级）
2. **Ask 规则** → ASK
3. **只读快速路径** → ALLOW
4. **工具自己的 `check_permissions`**：
   - 返回 ALLOW / DENY → 直接采用
   - 返回 `bypass_immune=True` 的安全 ASK → 采用，allow 规则不能覆盖
   - 返回普通 ASK / PASSTHROUGH → 继续
5. **Allow 规则** → ALLOW
6. **兜底** → ASK

这里有两个容易写错的点：

- **Deny 永远在 Allow 前面**。你以为"我把 allow 写得更具体就能覆盖 deny"，不会。要放行，只能删掉 deny 规则。
- **Allow 规则对复合操作要求"全覆盖"**。`Bash` 的 `get_permission_inputs` 会把 `a && b` 拆成子命令，allow 规则必须覆盖每一个子命令（[`_bash.py:453`](agentscope/src/agentscope/tool/_builtin/_bash.py#L453)、[`_engine.py:765`](agentscope/src/agentscope/permission/_engine.py#L765)）。这是为了防止 `touch ./a && curl ... | sh` 借道放行。

`bypass_immune` 是工具给"真正的危险操作"留的后门：写 `~/.bashrc`、`rm -rf /`、带命令替换的注入模式等。它在 `DEFAULT` / `ACCEPT_EDITS` 下不能被 allow 规则压掉；在 `BYPASS` 下被刻意忽略；在 `DONT_ASK` 下转 DENY（[`_decision.py:33`](agentscope/src/agentscope/permission/_decision.py#L33)）。

### 3.4 工具侧的匹配语义

不同工具的 `rule_content` 不是一套规则：

- `Read` / `Write` / `Edit`：`fnmatch` 风格 glob，匹配 `file_path`。比如 `src/**`（[`_read.py:193`](agentscope/src/agentscope/tool/_builtin/_read.py#L193)、[`_write.py:166`](agentscope/src/agentscope/tool/_builtin/_write.py#L166)、[`_edit.py:189`](agentscope/src/agentscope/tool/_builtin/_edit.py#L189)）。
- `Bash`：支持前缀通配、`*` 通配、子串匹配；`git:*` 匹配 `git` 开头的命令（[`_bash.py:464`](agentscope/src/agentscope/tool/_builtin/_bash.py#L464)）。
- `rule_content=None`：工具级规则，匹配该工具的所有调用。
- 自定义工具：默认只支持工具级规则；要做细粒度匹配，重写 `match_rule`（[`_base.py:337`](agentscope/src/agentscope/tool/_base.py#L337)）。

### 3.5 HITL 的真实事件流

这是应用层必须自己接的一段，AgentScope 只提供协议，不提供循环。

1. 模型产出工具调用；
2. `_execute_tool_call` 解析并校验输入，调 `_check_permission`（[`_agent.py:2470`](agentscope/src/agentscope/agent/_agent.py#L2470)）；
3. 决策是 ASK：把工具调用状态置为 `ASKING`，`yield RequireUserConfirmEvent(tool_calls=[...])`（[`_agent.py:2586`](agentscope/src/agentscope/agent/_agent.py#L2586)）；
4. `_reply_impl` 跳出 Acting，`_next_action` 看到有 `ASKING` 调用，返回 `Exit(exit_events=None)`，yield 一条"我在等你确认"的 `AssistantMsg` 后结束本次流（[`_agent.py:3706`](agentscope/src/agentscope/agent/_agent.py#L3706)）。注意：这里**没有** `ReplyEndEvent`，因为 reply 只是挂起，不是完成；
5. 应用层收集用户选择，构造 `ConfirmResult(confirmed=..., tool_call=..., rules=...)`，再包成 `UserConfirmResultEvent(reply_id=..., confirm_results=[...])`，重新调用 `agent.reply_stream(event)`；
6. `_handle_incoming_event` 把确认的调用置为 `ALLOWED`，拒绝的转成 DENIED 工具结果；如果用户选了 "always"，把 `rules` 加进权限引擎（[`_agent.py:1984`](agentscope/src/agentscope/agent/_agent.py#L1984)、[`_agent.py:2010`](agentscope/src/agentscope/agent/_agent.py#L2010)）；
7. 循环继续执行已允许的工具，然后重新进入推理。

应用层的最小循环长这样（和 console 的 `_run_reply` 同构，[`_console.py:40`](agentscope/src/agentscope/console/_console.py#L40)）：

```python
pending = None

async def run_turn(inputs):
    global pending
    async for evt in agent.reply_stream(inputs):
        render(evt)
        if isinstance(evt, RequireUserConfirmEvent):
            pending = evt
    if pending is None:
        return None
    results = [
        ConfirmResult(
            confirmed=ask_user(tc),
            tool_call=tc,
            rules=tc.suggested_rules if ask_always(tc) else None,
        )
        for tc in pending.tool_calls
    ]
    return UserConfirmResultEvent(
        reply_id=pending.reply_id,
        confirm_results=results,
    )
```

外层再套一个 `while True: inputs = await run_turn(inputs); if inputs is None: break`。

`launch_console` 已经帮你实现了这段，包括 `y` / `n` / `a`（always）的提示（[`_console.py:123`](agentscope/src/agentscope/console/_console.py#L123)）。TUI 的实现走的是另一条路：`ChatUI` 在本地渲染确认卡片，用户确认后发 `Confirmed` 事件，launcher 把 `UserConfirmResultEvent` 送回 `reply_stream`（[`_launcher.py:177`](agentscope/src/agentscope/tui/_launcher.py#L177)）。

### 3.6 怎么验证

- `DEFAULT` 下让 agent 写文件：应出现 `RequireUserConfirmEvent`，回答 `n` 后应看到 `ToolResultEndEvent(state=DENIED)`，模型收到拒绝结果并改变策略；
- 回答 `a`（always）：后续同目录写入不应再问，因为 `suggested_rules` 被加进了引擎；
- `ACCEPT_EDITS` 下写工作目录内文件：不应询问；写工作目录外文件：应询问；
- `EXPLORE` 下让 agent 改文件：直接 DENY，不应出现确认框；
- 在 `allow_rules` 里加一条 `Write: /abs/project/**`，确认它确实能放行，但 `rm -rf /` 这类 `bypass_immune` 的 ASK 仍然会弹。

AgentScope 自带这些场景的测试，可以直接拿来当行为基线：

```bash
cd agentscope
pytest tests/permission_mode_test.py tests/permission_engine_test.py tests/hitl_user_confirmation_test.py -q
```

---

## 4. 流式 UI：不要自己发明事件协议

### 4.1 事件就是应用和 Agent 之间的唯一契约

`Agent.reply_stream()` 产出的是 `AgentEvent`，不是字符串。常用事件都在 [`event/_event.py`](agentscope/src/agentscope/event/_event.py)：

- 生命周期：`ReplyStartEvent`、`ReplyEndEvent`
- 模型：`ModelCallStartEvent`、`ModelCallEndEvent`
- 文本/思考：`TextBlockDeltaEvent`、`ThinkingBlockDeltaEvent`
- 工具：`ToolCallStartEvent`、`ToolCallDeltaEvent`、`ToolCallEndEvent`、`ToolResultStartEvent`、`ToolResultTextDeltaEvent`、`ToolResultEndEvent`
- HITL：`RequireUserConfirmEvent`、`UserConfirmResultEvent`、`RequireExternalExecutionEvent`、`ExternalExecutionResultEvent`
- 运行时提示：`HintBlockEvent`

你的 UI 只需要做两件事：**把事件映射成视图**，**把用户输入映射回 `Msg` 或 HITL 事件**。

### 4.2 三种现成的壳

1. **`launch_console(agent)`**：适合 v0 和调试。流式渲染、工具确认、`AskUser`、Ctrl+C 中断都已经接好（[`_console.py:251`](agentscope/src/agentscope/console/_console.py#L251)）。缺点是**不持久化**，进程结束会话就没了。
2. **`launch_tui(agent)`**：Textual 全屏 UI，支持 Markdown、工具卡片、确认卡片、回复期间继续输入（排队串行执行）。入口 [`_launcher.py:309`](agentscope/src/agentscope/tui/_launcher.py#L309)，组件 `ChatUI` / `MessagesUI`（[`_chat.py:340`](agentscope/src/agentscope/tui/_chat.py#L340)、[`_messages.py:705`](agentscope/src/agentscope/tui/_messages.py#L705)）。
3. **自己的循环 + `ConsoleRenderer`**：如果你要接管会话存储、配置、审计，用 `ConsoleRenderer` 只做渲染，循环自己写（[`_renderer.py:78`](agentscope/src/agentscope/console/_renderer.py#L78)）。

### 4.3 中断

- 正在生成的回复：取消 `reply_stream` 所在的 task，Agent 在 `CancelledError` 分支里关闭未完成的工具调用、产出 `ToolResultEndEvent(state=INTERRUPTED)` 和最终的 `AssistantMsg`（[`_agent.py:1002`](agentscope/src/agentscope/agent/_agent.py#L1002)、[`_agent.py:1304`](agentscope/src/agentscope/agent/_agent.py#L1304)）。
- 已经挂在 HITL 上的回复：发送 `UserInterruptEvent(reply_id=...)`，Agent 会关闭所有等待中的调用并结束 reply（[`_event.py:499`](agentscope/src/agentscope/event/_event.py#L499)）。
- TUI 已经区分了这两种情况：挂起时发 `UserInterruptEvent`，运行中直接 `task.cancel()`（[`_launcher.py:218`](agentscope/src/agentscope/tui/_launcher.py#L218)）。

### 4.4 怎么验证

跑 `examples/console/main.py`，依次做：

1. 说 "list the python files in this directory"，确认只读工具不弹确认；
2. 说 "create a note.md summarizing our conversation"，确认写操作弹确认；回答 `a`，再让它写第二个文件，确认不再弹；
3. 在回复生成到一半时按 Ctrl+C，确认 UI 显示中断，且下一次输入不会带着半截工具调用。

---

## 5. Skill：让 agent 按需展开领域知识

### 5.1 一个 skill 就是一个目录 + `SKILL.md`

```text
skills/
└── pdf-report/
    ├── SKILL.md
    └── templates/
        └── report.md
```

`SKILL.md` 必须带 frontmatter，至少 `name` 和 `description`：

```markdown
---
name: pdf-report
description: 从 PDF 提取数据并生成 Markdown 报告
---

## 使用步骤
1. 先调用 Read 读取 PDF；
2. ...
```

`LocalSkillLoader` 会扫描目录，解析 frontmatter，`name` 或 `description` 缺失就跳过（[`_local_loader.py:58`](agentscope/src/agentscope/skill/_local_loader.py#L58)）。

### 5.2 渐进披露发生在哪

`Toolkit` 启动时不会把整篇 `SKILL.md` 塞进上下文。它只把 `name`、`description`、`dir` 渲染进 system prompt（模板 [`_toolkit.py:51`](agentscope/src/agentscope/tool/_toolkit.py#L51)，注入点 [`_agent.py:3347`](agentscope/src/agentscope/agent/_agent.py#L3347)）。模型真正要用时，调用 `Skill` 工具，`SkillViewer.call` 才返回完整 Markdown（[`_skill.py:90`](agentscope/src/agentscope/tool/_builtin/_skill.py#L90)）。

### 5.3 接进应用

```python
from agentscope.skill import LocalSkillLoader

toolkit = Toolkit(
    tools=[*(await workspace.list_tools()), AskUser()],
    skills_or_loaders=[
        LocalSkillLoader("./skills", scan_subdir=True),
    ],
)
```

如果用 workspace 管理 skill，直接 `skills_or_loaders=await workspace.list_skills()`。workspace 会把 `skill_paths` 复制到 `skills/.seed`，每个 agent 首次访问时再复制到自己分区（[`_base.py:454`](agentscope/src/agentscope/workspace/_base.py#L454)、[`_local_workspace.py:184`](agentscope/src/agentscope/workspace/_local_workspace.py#L184)）。这就是"agent 可以改自己的 skill，但不会污染别的 agent"的边界。

### 5.4 怎么验证

1. 启动后问一个和 skill 无关的问题，检查 system prompt 里只有 skill 的 name/description，没有正文；
2. 问一个命中 skill 的任务，确认模型先调用 `Skill` 工具，再按 `SKILL.md` 的步骤调用 Read/Write；
3. 手动删掉 `SKILL.md` 的 `description`，确认该 skill 不再出现（loader 会跳过它）。

---

## 6. 上下文、记忆、会话：三件不同的事

很多方案把这三件事混成"memory"，最后既贵又不可控。AgentScope 把它们拆得很清楚。

### 6.1 上下文压缩：`ContextConfig`

`ContextConfig` 的默认值在 [`_config.py:51`](agentscope/src/agentscope/agent/_config.py#L51)：

- `trigger_ratio=0.8`：上下文用到模型窗口的 80% 触发压缩；
- `reserve_ratio=0.1`：压缩时保留最近 10% 的上下文；
- `compression_prompt` / `summary_schema`：压缩不是简单截断，而是让模型生成结构化摘要（Task Overview / Current State / Important Discoveries / Next Steps / Context to Preserve）；
- `tool_result_limit=50000`：单个工具结果超过这个 token 数会被拆分；
- `compression_tool_enabled=False`：是否给 agent 暴露一个主动压缩工具。

压缩实现看 [`_agent.py:489`](agentscope/src/agentscope/agent/_agent.py#L489)：先数 token，超过阈值后把上下文拆成"要压缩的"和"要保留的"，调 `model.generate_structured_output` 生成摘要，写进 `state.summary`。摘要失败时默认回退到截断最旧上下文（`compression_fallback_to_truncation=True`）。

工具结果超过限制时，`_execute_tool_call` 会把超出部分 offload 到 workspace，并在给模型的工具结果里留一条路径提示（[`_agent.py:2697`](agentscope/src/agentscope/agent/_agent.py#L2697)、[`_base.py:1133`](agentscope/src/agentscope/workspace/_base.py#L1133)）。文件落在 `sessions/<session_id>/tool_result-<id>.txt`。

**验证**：把 `context_size` 调小（比如 8k），把 `trigger_ratio` 调到 0.5，跑一个长任务，观察 `state.summary` 是否出现、`ReplyEndEvent` 是否正常。AgentScope 有 `tests/compress_context_test.py` 和 `tests/compress_tool_result_test.py` 可以直接参考。

### 6.2 长期记忆：`AgenticMemoryMiddleware`

它不是"自动记住一切"，而是给 agent 一套文件系统记忆的工作流：

- `on_system_prompt` 追加记忆指令和 `MEMORY.md` 的内容（超过 `memory_max_tokens` 会截断，并提示用 `Read` 读剩余部分）（[`_middleware.py:519`](agentscope/src/agentscope/middleware/_longterm_memory/_agentic_memory/_middleware.py#L519)）；
- `on_reply` 启动一个异步检索任务，用 LLM 判断哪些记忆文件与当前输入相关（[`_middleware.py:574`](agentscope/src/agentscope/middleware/_longterm_memory/_agentic_memory/_middleware.py#L574)）；
- 记忆文件本身由 agent 用普通的 `Read` / `Write` 工具维护。`MEMORY.md` 只是索引，主题文件放在同目录。

```python
from agentscope.middleware import AgenticMemoryMiddleware

memory = AgenticMemoryMiddleware(
    workdir="./workspace",
    backend=workspace.get_backend(),
)
agent = Agent(..., middlewares=[memory])
```

注意：**项目约定（CLAUDE.md / AGENTS.md）和这个长期记忆不是一回事。** AgentScope 没有"启动自动读 AGENTS.md"的开关。最直接的做法是启动时读文件、拼进 `system_prompt`；要在每次 reply 前重新读，就写一个 `on_system_prompt` middleware：

```python
class ProjectRules(MiddlewareBase):
    async def on_system_prompt(self, agent, current_prompt):
        return current_prompt + "\n\n" + Path("AGENTS.md").read_text()
```

这比把项目规则伪装成"记忆"更可控，也更容易做缓存（文件没变就不重复注入）。

### 6.3 会话持久化：`AgentState` 是 Pydantic 模型

`AgentState` 包含 `session_id`、`summary`、`context`、`reply_context`、`permission_context`、`tool_context`、`tasks_context`（[`_state.py:226`](agentscope/src/agentscope/state/_state.py#L226)）。它是可以序列化的：

```python
Path("session.json").write_text(agent.state.model_dump_json())

# 下次启动
state = AgentState.model_validate_json(Path("session.json").read_text())
agent = Agent(..., state=state)
```

`permission_context` 也在 state 里，所以"用户这次会话里点过的 always"会跟着 state 一起持久化。`launch_console` 不做这件事；它明确说了 "no session management, no persistence"（[`_console.py:259`](agentscope/src/agentscope/console/_console.py#L259)）。要做 `--continue`，就在自己的循环里监听 `ReplyEndEvent`，结束后写 state。

生产级实现可以参考 app 层的 `ChatService._save_checkpoint`（[`_chat.py:2373`](agentscope/src/agentscope/app/_service/_chat.py#L2373)）：它把消息和 `AgentState` 一起写进 storage，并在 HITL 挂起时记录 requester，保证重连后还能恢复。但那是服务层，依赖 `StorageBase` / `MessageBus`，单机 CLI 不需要一上来就用。

### 6.4 运行时状态注入

`InjectionConfig` 会在上下文里注入当前时间、未完成任务、上下文使用率，以及"同一个工具调用连续失败 N 次"的提醒（[`_agent.py:1394`](agentscope/src/agentscope/agent/_agent.py#L1394)、[`_config.py:225`](agentscope/src/agentscope/agent/_config.py#L225)）。这是长任务里非常实用的一层，默认开启。它注入的是 `HintBlock`，不会破坏 system prompt 的缓存。

---

## 7. 子代理：核心层没有 Task 工具，得自己包

Claude Code 的 `Task` 工具本质是：**主 agent 把一段任务描述交给一个独立上下文的子 agent，只拿回摘要**。AgentScope 核心层的 `Agent` 不内置这个能力，但用 `ToolBase` 包一层就够了。

### 7.1 最小实现思路

```python
class Task(ToolBase):
    name = "Task"
    description = "Delegate a self-contained subtask to a subagent. Returns a summary."
    input_schema = {
        "type": "object",
        "properties": {
            "description": {"type": "string"},
            "subagent_type": {"type": "string"},
        },
        "required": ["description", "subagent_type"],
    }
    is_concurrency_safe = False
    is_read_only = False
    is_state_injected = True  # 需要拿父 agent 的 permission_context

    def __init__(self, build_child):
        super().__init__()
        self._build_child = build_child  # async (type, state) -> Agent

    async def check_permissions(self, tool_input, context):
        return PermissionDecision(
            behavior=PermissionBehavior.ALLOW,
            message="Task delegation is allowed; the child enforces its own tool permissions.",
        )

    async def call(self, description, subagent_type, _agent_state):
        child_state = AgentState(
            session_id=_generate_id(),
            permission_context=_agent_state.permission_context.model_copy(deep=True),
        )
        child = await self._build_child(subagent_type, child_state)
        reply = await child.reply(UserMsg("user", description))
        return ToolChunk(content=[TextBlock(text=reply.get_text_content())])
```

关键点：

- **子 agent 用新的 `AgentState`**，它的 `context` 和父 agent 隔离。父 agent 只看到 `ToolChunk` 里的摘要，子 agent 的中间推理不会占父上下文。这就是"上下文隔离"的实现方式。
- **构造子 agent 时就把 `state` 传进去**，不要构造完再替换 `child.state`。`Agent.__init__` 会用 `state.permission_context` 创建 `PermissionEngine`（[`_agent.py:212`](agentscope/src/agentscope/agent/_agent.py#L212)），事后替换 state 不会自动重建引擎。
- **子 agent 的工具权限要提前定好**。如果子 agent 的工具返回 ASK，而 `child.reply()` 没有 UI 去回答，它会挂起并返回一条"等待确认"的消息。子 agent 更适合用 `DONT_ASK` + 沙箱，或者继承父 agent 已经确认过的 allow 规则。
- **不要让子 agent 再拿到 `Task` 工具**，否则可以无限递归。给子 agent 一个过滤过的 `Toolkit`。
- `is_concurrency_safe=False` 让多个 Task 调用串行执行。如果你确定子 agent 之间不会冲突，可以改成 `True`，但要自己处理 workspace 的文件竞争。

### 7.2 服务层的现成参考

如果你要做的是多 agent 服务，而不是单机 CLI，app 层已经有更完整的实现：

- `AgentCreate`（[`_agent_create.py:146`](agentscope/src/agentscope/app/_tool/_agent_create.py#L146)）：从 `SubAgentTemplate` 创建团队成员，继承 leader 的权限和 working directory；
- `SubAgentTemplate`（[`_types.py:114`](agentscope/src/agentscope/app/_types.py#L114)）：控制子 agent 的 system prompt、权限继承策略；
- `TeamPipeline`（[`_team_pipeline.py:111`](agentscope/src/agentscope/pipeline/_team_pipeline.py#L111)）：一个 leader + 多个成员的协作管线；
- `GoalPipeline`（[`_goal_pipeline.py:55`](agentscope/src/agentscope/pipeline/_goal_pipeline.py#L55)）：executor / verifier 两段式，适合"先做再验"的任务。

这些依赖 `StorageBase` / `MessageBus` / workspace manager，学习成本比自定义 `Task` 高。单机 CLI 先用 §7.1 就够了。

### 7.3 怎么验证

让主 agent "先让 code-reviewer 审这段代码，再按它的意见改"，观察：

1. 主 agent 调用 `Task`，子 agent 的事件**不应该**出现在主 agent 的 `reply_stream` 里；
2. 父 agent 的 `state.context` 只增加了一条 `ToolResultBlock`（摘要），没有子 agent 的中间消息；
3. 子 agent 如果被配置成 `DONT_ASK`，不应挂起；如果继承了父 agent 的 allow 规则，也不应重复弹确认。

---

## 8. 把上面这些组装成一个真实应用

### 8.1 目录结构

```text
mycoder/
├── main.py              # 入口：参数、装配、启动
├── config.py            # 配置加载 + PermissionContext 构造
├── tools/
│   └── task.py          # 自定义 Task 工具
├── skills/              # SKILL.md 目录
├── AGENTS.md            # 项目约定（可选）
└── workspace/           # 运行时的 workspace（data/skills/sessions）
```

### 8.2 启动顺序

```python
async def build_agent(args):
    cfg = load_config(args.config)                 # 1. 配置
    workspace = LocalWorkspace(workdir=cfg.workdir)  # 2. 环境
    await workspace.initialize()

    state = AgentState(
        session_id=cfg.session_id or _generate_id(),
        permission_context=build_permission_context(cfg),  # 3. 权限
    )
    if args.continue_session:
        state = AgentState.model_validate_json(
            Path(cfg.session_file).read_text(),
        )

    toolkit = Toolkit(
        tools=[
            *(await workspace.list_tools()),        # 4. 文件/命令工具
            AskUser(),                              # 5. 结构化提问
            Task(build_child=make_subagent_factory(cfg, workspace)),
        ],
        skills_or_loaders=await workspace.list_skills(),  # 6. 技能
        tool_groups=cfg.tool_groups,                # 7. 可选：按需激活的工具组
    )

    return Agent(
        name="coder",
        system_prompt=build_system_prompt(cfg),     # 8. 项目约定
        model=build_model(cfg),                     # 9. 模型
        toolkit=toolkit,
        state=state,
        middlewares=[
            AgenticMemoryMiddleware(
                workdir=cfg.memory_dir,
                backend=workspace.get_backend(),
            ),
            # TracingMiddleware(...),               # 10. 审计
            # ReplyBudgetControlMiddleware(...),     # 11. 预算
        ],
        offloader=workspace,                        # 12. 上下文 offload
        context_config=cfg.context_config,
        react_config=cfg.react_config,
        injection_config=cfg.injection_config,
    )
```

这段顺序不是随便排的：

- `workspace.initialize()` 必须在 `list_tools()` / `list_skills()` 之前，否则 `get_backend()` 会抛 `RuntimeError`（[`_base.py:553`](agentscope/src/agentscope/workspace/_base.py#L553)）。
- `state` 必须在 `Agent` 构造时传进去，因为权限引擎是构造时绑定的。
- `offloader=workspace` 让压缩后的上下文和超长工具结果有地方落盘；不传也能跑，但长任务会把上下文撑爆。
- `middlewares` 的顺序会影响 `on_system_prompt` 的拼接顺序和 `on_reply` 的洋葱顺序，建议按"记忆 → 审计 → 预算"排。

### 8.3 配置层要自己写

AgentScope 给你的是 `PermissionContext` 数据结构，不是配置文件格式。真实应用里你至少需要三层：

1. **用户级**：`~/.mycoder/config.json`，放默认模型、默认模式、全局 allow；
2. **项目级**：`./.mycoder.json`，放项目 working directory、项目 allow/deny；
3. **会话级**：命令行参数或 UI 切换，放 `--mode explore`、`--yes`。

映射到 `PermissionContext` 时，注意：

- `working_directories` 的 key 和 `AdditionalWorkingDirectory.path` 都必须是绝对路径；
- 每条规则带上 `source`（`userSettings` / `projectSettings` / `session`），出问题时能查是哪层加的；
- 合并策略是"deny 取并集、ask 取并集、allow 取并集"，不要做"后者覆盖前者"，否则项目级 allow 会悄悄绕过用户级 deny；
- 规则顺序在同一个 behavior 内是 first-match-wins（[`_engine.py:711`](agentscope/src/agentscope/permission/_engine.py#L711)），所以更具体的规则要排在更宽泛的前面。

### 8.4 三个版本，按需选

| 版本 | 入口 | 适合 | 你需要补什么 |
|---|---|---|---|
| v0 调试 | `launch_console(agent)` | 验证循环、权限、技能 | 无，直接跑 |
| v1 可用 CLI | 自己的 `while` 循环 + `ConsoleRenderer` | 需要 `--continue`、配置、审计 | 会话 state 持久化、HITL 循环、信号处理 |
| v2 全屏/服务 | `launch_tui(agent)` 或 `agentscope.app` | 团队使用、Web/IDE 接入 | TUI 集成或 app 层 storage/message bus |

`agentscope.app` 不是本文重点，但要知道它存在：`ChatService` 负责会话、SSE、HITL 恢复、中断、检查点；`StorageBase` 有 Redis/SQL 实现；`create_app` 组装 FastAPI。如果你要做的是"公司内部的 coding agent 服务"，最终大概率会走到这一层，而不是自己维护 CLI 循环。

最接近本文结构的可运行参考是 [`examples/console/main.py`](agentscope/examples/console/main.py) 和 [`examples/tui/main.py`](agentscope/examples/tui/main.py)。前者把 workspace、工具、技能、长期记忆、console 串起来；后者把同一套 agent 换成全屏 TUI。先把这两个跑通，再按本文补权限配置和会话持久化。

### 8.5 生产前必须补的几件事

1. **隔离**：`LocalWorkspace` 不是安全边界。面向不可信代码，换 `DockerWorkspace` / `E2BWorkspace` / `K8sWorkspace`，并把 `LocalWorkspace` 只用于"用户自己的项目目录"。
2. **环境变量**：`LocalBackend` 的 `exec_shell` 继承宿主进程环境（[`_backend.py:1021`](agentscope/src/agentscope/tool/_builtin/_backend.py#L1021)）。不要把模型 API key 暴露给 agent 可执行的命令；在沙箱里跑，或者给 Bash 换一个受控 backend。
3. **预算**：用 `ReplyBudgetControlMiddleware`（[`_budget.py:66`](agentscope/src/agentscope/middleware/_budget.py#L66)）限制单次 reply 的 token 花费；用 `ReActConfig.max_iters`（默认 50，[`_config.py:395`](agentscope/src/agentscope/agent/_config.py#L395)）限制循环次数。
4. **模型降级**：`ModelRouterMiddleware`（[`_model_router.py:42`](agentscope/src/agentscope/middleware/_model_router.py#L42)）或 `ModelConfig.fallback_model` 可以在主模型失败时切换。
5. **审计**：`TracingMiddleware` 把工具调用和模型调用接到 OpenTelemetry；至少要把 `RequireUserConfirmEvent` 和 `UserConfirmResultEvent` 记进审计日志，否则事后无法回答"谁批准了这条 `rm`"。
6. **测试**：把权限矩阵写成表驱动测试。AgentScope 的 `tests/permission_mode_test.py` 就是现成模板。

---

## 9. 和 Claude Code / deepagents 的对照

前面说过，本文不依赖 deepagents。但如果你已经看过那套方案，下面这张表可以帮你把概念迁移过来。**这是概念对照，不是 API 对照**；deepagents 的源码不在本仓库，本文不引用它的行号。

| Claude Code / deepagents 的概念 | AgentScope 里的对应物 | 状态 |
|---|---|---|
| `create_deep_agent` 返回的图 | `Agent` + `reply_stream` 的 ReAct 循环 | 内置 |
| `FilesystemMiddleware` 的 Read/Write/Edit/Glob/Grep | `Workspace.list_tools()` + 六个 builtin tool | 内置 |
| `execute` / Bash | `Bash`（POSIX）/ `PowerShell`（Windows），绑定 workspace backend | 内置 |
| `SubAgent` + `task` 工具 | 自定义 `ToolBase` 包子 `Agent`；或 app 层 `AgentCreate` | 需组装 |
| `FilesystemPermission` + `interrupt_on` | `PermissionEngine` + `PermissionContext` + `RequireUserConfirmEvent` | 内置，需接 UI |
| `memory=` + `MemoryMiddleware` | `AgenticMemoryMiddleware`（`MEMORY.md` + 主题文件） | 内置 |
| `skills=` + SKILL.md 渐进披露 | `LocalSkillLoader` + `SkillViewer` | 内置 |
| `checkpointer` + `thread_id` | `AgentState` 序列化；或 app 层 `StorageBase` | 需组装 |
| `.stream(stream_mode="messages")` | `AgentEvent` 流 | 内置 |
| `deepagents deploy` / `agent.json` | `agentscope.app.create_app` + storage/message bus | 服务层可选 |

**AgentScope 已经替你做的**：循环、事件协议、HITL 挂起/恢复、权限引擎、五个权限模式、六个文件/命令工具、Bash 危险命令解析、workspace 抽象、Docker/E2B/K8s 沙箱、skill 渐进披露、上下文压缩、工具结果 offload、长期记忆、MCP、console/TUI、服务层骨架。

**你必须自己做的**：

- CLI 参数和三层配置合并；
- 权限规则的持久化（AgentScope 只给运行时对象）；
- 子 agent 的 `Task` 工具（核心层没有）；
- `--continue` 的 state 存取（除非直接用 app 层）；
- 项目约定文件的加载（没有内置 CLAUDE.md 开关）；
- trace/审计/预算策略的具体接线；
- 面向不可信代码的隔离方案。

这份清单就是"做一个产品"和"跑一个 demo"之间的差距。

---

## 10. 验收清单

按顺序做完，基本就有一个能用的 Claude Code 式 harness：

- [ ] `Agent + Toolkit([Glob()])` 能触发一次工具调用，并在第二轮基于结果回答；
- [ ] `LocalWorkspace.list_tools()` 能读、写、改、搜、跑命令，Windows 下自动用 PowerShell；
- [ ] `DEFAULT` 模式下 `Write` 弹确认，`Read` 不弹；
- [ ] `UserConfirmResultEvent` 能正确恢复挂起的 reply，`n` 后模型收到 DENIED；
- [ ] 选 `always` 后 `suggested_rules` 进入引擎，后续同类调用不再问；
- [ ] `ACCEPT_EDITS` 只放行 working directory 内的写入；
- [ ] `EXPLORE` 直接拒绝修改，不弹确认；
- [ ] Ctrl+C 能中断运行中的 reply，并清理未完成的工具调用；
- [ ] `SKILL.md` 只以 name/description 进入 system prompt，调用 `Skill` 后才加载正文；
- [ ] 长上下文能触发 `ContextConfig` 压缩，`state.summary` 出现；
- [ ] `AgentState.model_dump_json()` / `model_validate_json()` 能恢复会话；
- [ ] 自定义 `Task` 工具的子 agent 事件不进入父 agent 的 context；
- [ ] 把 `LocalWorkspace` 换成 `DockerWorkspace` 后，工具代码不改，行为一致；
- [ ] 跑通现有测试：

```bash
cd agentscope
pytest tests/agent_basic_test.py \
       tests/hitl_user_confirmation_test.py \
       tests/permission_mode_test.py \
       tests/workspace_local_test.py \
       tests/console_test.py -q
```

最后一条建议：**先做 v0，用 `launch_console` 把循环、权限、技能跑通，再写自己的会话循环。** 不要一上来就搭服务层；harness 的难点在"模型什么时候该调工具、权限什么时候该拦、上下文什么时候该压"，不在 Web 框架。
