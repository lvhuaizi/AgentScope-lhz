# 基于 deepagents 开发 Claude Code 式 Harness AI 应用 —— 落地指南

> 这份文档和旁边那份 `AgentScope-EGM-开发手册.md` 不是一类东西：那份是"读源码、写结论"的分析报告；这份是"照着做"的落地指南。
>
> 目标就一句话：**讲清楚在真实应用开发里，怎么用 deepagents 的 harness，一步步把 Claude Code 那样的 AI 应用搭出来**。只讲"调哪个 API、传哪个参数、源码在哪、怎么验证"，不写完整代码。
>
> 版本锚定：deepagents **0.7.44**。下文所有源码路径都相对于 deepagents 仓库的 `libs/deepagents/deepagents/` 目录（下称 `deepagents/`），例如 `deepagents/graph.py:296`。行号随上游更新会漂移，以你本地的 `_version.py` 为准。

---

## Part 0 · 先纠正三个认知（不然又会读成一堆漂亮话）

1. **deepagents 里没有一个叫 `Harness` 的类。** 它说的 "harness" 是 `create_deep_agent` 这个工厂函数：它把模型、工具、一组 middleware、后端拼起来，返回一个 LangGraph 编译好的图（`CompiledStateGraph`）。真正的"循环"是 LangGraph 的 agent loop 在跑。同样要澄清：**Claude Agent SDK 里也没有 `Harness` 类**——`HarnessProfile` 是 deepagents 自己的概念（beta），Claude API 那边的 `tool_runner` 是另一个帮助器。别被"harness"这个词绕进去。

2. **Claude Code 的本质可以拆成六件事，deepagents 把这六件事做成了可插拔的 building block。** Claude Code = 一个循环 + 工具集 + 子代理 + 权限/HITL + 记忆(CLAUDE.md) + 技能/MCP。deepagents 的对应物分别是：`create_deep_agent`（循环）、`FilesystemMiddleware`（工具）、`SubAgent`（子代理）、`FilesystemPermission` + `interrupt_on`（权限）、`memory=`（记忆）、`skills=`（技能）。**你开发一款 harness 应用，本质就是"选这六块积木、排好顺序、再套一层自己的壳"。**

3. **你的目标不是复刻 Claude Code 的界面，而是复用它的架构思想。** 界面（终端 REPL / Web UI）是最后、也最不重要的那层壳；核心价值都在 harness 的组装方式上。本文后面七步里，前六步全是"内核组装"，只有第七步才是"包壳"。

---

## Part 1 · 一张对照表（全文的骨架）

这张表是把 Claude Code 映射到 deepagents 的完整骨架，后面每一步都从这里的某一行展开：

| Claude Code 里的东西 | deepagents 里的对应物 | 源码位置（`deepagents/`） |
|---|---|---|
| 核心循环（模型 ↔ 工具 反复调用） | `create_deep_agent(...)` 返回的 `CompiledStateGraph` | `graph.py:296` |
| 文件工具 Read / Write / Edit / Glob / Grep | `FilesystemMiddleware` 提供 `ls` / `read_file` / `write_file` / `edit_file` / `glob` / `grep` | `middleware/filesystem.py` |
| Bash（跑命令） | `execute` 工具，仅当后端实现 `SandboxBackendProtocol` 时可用 | `backends/protocol.py`、`backends/sandbox.py` |
| 子代理（Task / Agent 工具） | `SubAgent` 规格 + `SubAgentMiddleware` 暴露的 `task` 工具 | `middleware/subagents.py:121`、`:1036` |
| 权限 allow / deny / ask + hooks | `FilesystemPermission(mode=allow/deny/interrupt)` + `interrupt_on=` | `middleware/filesystem.py:383`、`graph.py` 的 `interrupt_on` 参数 |
| CLAUDE.md / 项目记忆 | `create_deep_agent(memory=[...])` + `MemoryMiddleware` | `middleware/memory.py:198` |
| Skills（SKILL.md 渐进披露） | `create_deep_agent(skills=[...])` + skill 中间件 | `middleware/skills.py`、`middleware/_skill_tools.py` |
| 会话持久化 / `--continue` | `checkpointer=` + `thread_id` | `graph.py` 的 `checkpointer` 参数 |
| 流式输出 token + tool 事件 | `.stream(stream_mode="messages")` | LangGraph 图本身 |
| 部署成服务 | `deepagents deploy` + `agent.json`（声明式） | `examples/deploy-coding-agent/agent.json` |

看懂这张表，你就已经理解了 deepagents 的"地形"。剩下的是动手顺序。

---

## Part 2 · 环境与模型（Step 0，先能跑起来）

**装什么：** 一个独立 venv，装 `deepagents`，再按你要用的模型装一个 provider 包——用 Claude 就装 `langchain-anthropic`，用 OpenAI 兼容端点（DeepSeek / 通义 / Kimi / Moonshot 等）就装 `langchain-openai`。

**模型怎么给（两种，二选一）：**

- **字符串形式**：`provider:model`，例如 `anthropic:claude-sonnet-4-6`、`openai:gpt-5.5`、`deepseek:deepseek-chat`。deepagents 内部用 LangChain 的 `init_chat_model` 解析。
- **实例形式**：直接传一个已初始化的 `BaseChatModel` 对象。当你需要自定义 base_url、temperature、或用本地模型时用这个。

**一个必须知道的坑**：`create_deep_agent` 的 `model` 参数从 0.5.3 起，传 `None` 已被标记为 deprecated（默认回退到某个 Claude 模型），1.0 会移除这个默认值。**动手时显式传 model，别靠默认值。**

**验证 Step 0 成功：** 用官方文档/仓库里最短的例子，让 agent 回答一句"列出当前目录有什么"——它能调 `ls` 就说明模型 + 默认工具链都通了。

---

## Part 3 · 七步从 0 搭出"本地编码 agent"

> 每一步都按"做什么 / 调哪个 API 传什么 / 源码看哪 / 怎么验证"四段写。这就是实践过程本体。

### Step 1 · 最小 harness（跑通循环）

**做什么：** 只调 `create_deep_agent(model=..., system_prompt=...)`，拿到一个能跑的图。

**传什么：** `model`（Step 0 里给的模型）、`system_prompt`（一句系统指令）。**什么都不用再加**——默认就挂上了文件工具（`ls`/`read_file`/`write_file`/`edit_file`/`glob`/`grep`）、`execute`（但要沙箱后端才真能跑）、以及 `task`（子代理）。

**源码看哪：** `create_deep_agent` 的 docstring（`graph.py:296` 起）明确列了默认工具清单，以及"`execute` 只在后端实现 `SandboxBackendProtocol` 时可用，否则返回错误"这句话。

**怎么验证：** 让 agent "读一下某文件然后总结"，观察它连续两次调用（先 `read_file`、再基于结果回答）。这一步验证的是**循环本身**——模型能触发工具、工具结果能回到下一轮模型。

**这一步回答了"harness 到底是什么"：** 它把"你负责喂输入、它负责在模型和工具之间来回跑"这件最枯燥的事包了。

### Step 2 · 接真实文件系统（从内存态切到磁盘）

**做什么：** 默认后端是**内存态**（`StateBackend`），文件操作不落到你的磁盘。要让它像 Claude Code 一样真的读写你的项目，把后端换成 `FilesystemBackend`。

**传什么：** `create_deep_agent(..., backend=FilesystemBackend(root_dir="/你的/项目/路径"))`。

**源码看哪：** `FilesystemBackend.__init__` 在 `backends/filesystem.py:140`。**关键语义**：传了 `root_dir`，路径穿越（`..`、`~`）和越出 `root_dir` 的绝对路径会被挡住；**不传 `root_dir` 就退化成 `Path.cwd()`，且没有任何越界防护**（docstring 原话：`This provides no security against an agent choosing paths outside root_dir`）。

**怎么验证：** 让 agent 在你的项目里新建一个测试文件，然后你自己在磁盘上确认文件真的出现了、且路径被限制在 `root_dir` 之内。

**这一步回答"harness 应用和普通聊天机器人的区别"：** 它有了一个**受限但真实的文件系统**作为执行环境。

### Step 3 · 加权限与 HITL（让写操作停下来问人）

**做什么：** 像 Claude Code 那样，读可以自动放行，写/删要停下来让人确认。

**传什么（两条路，可组合）：**

- **声明式权限**：`create_deep_agent(..., permissions=[FilesystemPermission(operations=[...], paths=[...], mode="allow"|"deny"|"interrupt")])`。
- **中断式 HITL**：`create_deep_agent(..., interrupt_on={"edit_file": True, "write_file": True})`，把这些工具设为"执行前暂停，等人确认"。

**源码看哪：** `FilesystemPermission` 的字段在 `middleware/filesystem.py:383`，只有 `operations`、`paths`、`mode` 三个，`mode` 默认 `allow`。**评估规则是"声明顺序 first-match-wins"**（`middleware/filesystem.py:717`）——所以 deny 规则要写在 allow 规则前面。`interrupt_on` 是 `graph.py` 的公开参数，声明式子代理会继承顶层 `interrupt_on`，除非它自己显式给一个。

**怎么验证：** 配置成"`edit_file` 走 interrupt"，让 agent 改一个文件，确认流程在写之前停住、要你点头才继续。

**这一步回答"Claude Code 的 allow/ask/deny 怎么实现"：** 三个 mode 一一对应，`interrupt` 就是 `ask`；真要复刻它的 `PreToolUse` hook，就写一个自定义 middleware 挂在工具调用前拦截，这是同一套扩展点。

### Step 4 · 加子代理（把大任务派给隔离的上下文）

**做什么：** 让主 agent 通过 `task` 工具，把子任务派给一个**独立上下文**的子代理，子代理只返回摘要。这就是 Claude Code 的 Task/Agent 工具。

**传什么：** `create_deep_agent(..., subagents=[SubAgent(name=..., description=..., system_prompt=..., tools=[...], model=...)])`。主 agent 会拿到一个 `task` 工具，模型按 `description` 选子代理。

**源码看哪：** `SubAgent` 是 `TypedDict`，字段在 `middleware/subagents.py:121`（`name`/`description` 必填；`tools`/`model`/`middleware`/`interrupt_on`/`skills`/`permissions`/`system_prompt`/`mode` 可选）。`task` 工具的真实入参是 `description` + `subagent_type`（`TaskToolSchema`，`middleware/subagents.py:503`）。`SubAgentMiddleware.__init__`（`:1096`）会往主 agent 的系统提示里追加"有哪些子代理、什么时候用"的说明。

**怎么验证：** 建一个"code-reviewer"子代理，让主 agent 对一段代码"先审再改"，观察 `task` 被触发、子代理单独跑、结果作为摘要回到主线。

**这一步回答"为什么要子代理"：** 隔离上下文 = 子代理的中间推理不占主线的 token，且它能拥有和主线**不同**的工具集和模型。

### Step 5 · 加记忆与技能（落地 CLAUDE.md 和 SKILL.md）

**做什么：** 让 agent 启动时自动加载项目约定（对应 `CLAUDE.md` / `AGENTS.md`），并按需展开技能（对应 `SKILL.md`）。

**传什么（两个独立参数）：**

- `memory=[...]`：一串文件路径或 glob，内容作为长期记忆注入，对应 Claude Code 的 CLAUDE.md 记忆层。
- `skills=[...]`：一串技能目录，每个目录一个 `SKILL.md`；启动时只注入"名称+描述"，模型调用时才加载正文——这就是渐进披露。

**源码看哪：** `MemoryMiddleware` 在 `middleware/memory.py:198`（`before_agent` 钩子在 `:297`，把记忆内容格式化进系统提示）；技能相关在 `middleware/skills.py` 和 `middleware/_skill_tools.py`。

**怎么验证：** 放一个 `SKILL.md` 定义"我的代码规范"，让 agent 写代码，确认它只有在相关时才加载技能正文，而不是一开始就把全文塞进上下文。

**这一步回答"华而不实 vs 落地"的分水岭：** 记忆和技能决定你的应用**懂不懂你的项目**，而不是只会通用回答。

### Step 6 · 流式输出 + 会话恢复

**做什么：** 把 token 和 tool 事件实时吐给前端，并让会话能跨进程恢复（对应 Claude Code 的 `--continue`）。

**传什么：**

- 流式：对编译好的图调 `.stream(输入, stream_mode="messages")`，拿到的就是增量消息流。
- 恢复：`create_deep_agent(..., checkpointer=<某个 checkpointer>)`，之后每次调用用同一个 `thread_id`（config 里指定）就能接上历史。

**源码看哪：** `create_deep_agent` 的 `checkpointer` 和 `store` 参数（`graph.py:296`）；流式是 LangGraph 图自带能力。

**怎么验证：** 起两个进程，第一个进程里聊两句，第二个进程用同一 `thread_id` 继续，确认它记得上文。

**这一步回答"服务化要补什么"：** 流式是体验，checkpointer 是状态。二者都齐了，你才具备把它套成 Web 服务的前提。

### Step 7 · 包成 CLI / 服务（最不重要、也最自由的一层）

**做什么：** 把前面六步组装好的图，套进你自己的壳——终端 REPL、FastAPI、或复用 deepagents 自己的部署通道。

**两条路：**

- **自己包**：用你的交互层调用图的 `.stream`，自己渲染 token 和 HITL 确认框。这是最可控、也最贴合"开发一款自己的应用"的路径。
- **声明式部署**：deepagents 自带 `deepagents deploy`，读一个 `agent.json`（只声明 `name` 和 `runtime.model.model_id`），把 agent 部署到 LangSmith 沙箱。参见官方例子 `examples/deploy-coding-agent/agent.json`。

**怎么验证：** 任选一条路，端到端跑通"给任务 → 计划 → 改代码 → 自测 → 提交"。

---

## Part 4 · 踩坑清单（实践过程里真的会撞上）

每条都带源码依据，写在这里是为了让你少走弯路：

1. **`execute` 工具默认是摆设。** 只有后端实现了 `SandboxBackendProtocol` 才能跑 shell；内存态和普通 `FilesystemBackend` 下，`execute` 直接返回错误（`graph.py` docstring）。想跑命令要用沙箱后端（`backends/sandbox.py`、`backends/local_shell.py`）。

2. **权限是"先声明先赢"，且规则冲突会直接报错。** 匹配规则 first-match-wins（`middleware/filesystem.py:717`）；更隐蔽的是，`FilesystemMiddleware` 自己带的 `permissions` 和 agent 级的 `permissions` 如果冲突，`create_deep_agent` 会抛 ValueError（`graph.py:253`），提示"用同一套规则，或中间件别传权限"。

3. **`FilesystemMiddleware` 和 `SubAgentMiddleware` 是内建兜底，删不掉。** `HarnessProfile.excluded_middleware` 试图排除它们会被拒绝，报错里明说它们"back filesystem tools, subagent dispatch, and permission enforcement —— 要控制可见性请用 `excluded_tools`"（`profiles/harness/harness_profiles.py:74-77`）。想藏某个工具，用 `excluded_tools`，不是删中间件。

4. **中间件顺序敏感。** `create_deep_agent` 会按固定顺序组装 middleware 栈，自定义 middleware 插进去的位置会影响它看到的是"模型调用前"还是"工具结果后"。读 `graph.py` 里 `_apply_custom_middleware`（`graph.py:223`）理解插入点。

5. **单个 agent 实例不是并发安全的。** 这是 LangGraph 系（也是 AgentScope 系）的通病：一份编译图 + 一份状态，并发调用会互相踩。多用户场景要么每会话一个实例，要么用 checkpointer 按 `thread_id` 隔离会话。

6. **长对话会爆上下文。** 默认不会自动压缩，要挂 `summarization` 中间件（`middleware/summarization.py`）做滚动摘要，否则长任务跑到后面 token 会失控。

7. **`root_dir` 不传就没有沙箱。** 见 Step 2：`FilesystemBackend` 不传 `root_dir` 时退化成 `cwd` 且无越界防护（`backends/filesystem.py:140` 附近 docstring）。给一个会"改真实文件"的 agent 用，**一定要传**。

---

## Part 5 · 现成源码参照（别从零写，先读这四个官方例子）

这四个例子就是"源码参照"，分别对应上面某几步，直接读它们比看任何二手教程都准：

| 官方例子 | 对应本文哪几步 | 该读哪个文件 |
|---|---|---|
| `examples/deploy-coding-agent/` | Step 0 / 5 / 7：一个"计划→实现→审查→交付"的编码 agent | `agent.json`（声明式部署）、`AGENTS.md`（记忆）、`skills/code-review/SKILL.md`（技能 + 附带 lint 脚本） |
| `examples/better-harness/` | 全文核心：官方"怎么造一个更好的 harness" | `better_harness/agent.py`、`core.py`、`patching.py`、`runners.py`——**这份最该读**，它就是在 `create_deep_agent` 之上做定制 harness 的范本 |
| `examples/deep_research/` | Step 4 / 6：多阶段研究 agent | `research_agent/prompts.py`、`tools.py` |
| `examples/content-builder-agent/` | Step 4 / 5：声明式子代理 + 技能 | `subagents.yaml`（把 `SubAgent` 声明成 YAML）、`skills/**/SKILL.md` |

读 `better-harness` 时重点看三件事：它怎么在 `create_deep_agent` 结果之上**再包一层控制逻辑**、怎么**patch** 默认行为、以及它提供的 runner 抽象——这三件事就是"开发一款 harness 应用"时你要自己写的全部内容。

---

## 结尾 · 你可以按这三条自测

1. 装包 + 给模型：`pip install deepagents` + provider 包，显式传一个 `model` 字符串。
2. 跑通最小循环：`create_deep_agent(model, system_prompt)`，让 agent 调一次 `ls` 或 `read_file`。
3. 对照官方例子里对应的文件，把 Step 2~5 各加一块（backend → permissions/interrupt_on → subagents → memory/skills），每加一块就验证一次。

跑通这三条，你就不再是"读过 deepagents"，而是"用 deepagents 的 harness 组装过一个应用"。

## 参考资料

- deepagents 源码：https://github.com/langchain-ai/deepagents
- deepagents 官方文档：https://docs.langchain.com/oss/python/deepagents/overview
- Claude Code 工作原理（用于上面的概念对照）：https://code.claude.com/docs/en/how-claude-code-works
- Claude Code 权限模型：https://code.claude.com/docs/en/permissions
