# Pilot Goldfish 评审报告

> 日期：2026-12-02。
> 评审对象：`_egm_docs/README.md`、`00-repo-map.md`、`contracts/{agent,middleware,skill,mcp}.md`、`manual/{01-agent-loop,02-middleware,03-skill,04-mcp}.md`。
> 方法：5 个新鲜上下文 Goldfish 评审员，分别从**代码准确性、可理解性、文档结构、技术写作、架构判断**五个角度评审；评审员只读，不修改文件。
> 结论：**无未解决的 blocker**。修订后所有相对链接与 `#L行号` 锚点均可解析；遗留项见 §5。

## 1. 评审发现总览

| 严重度 | 发现数 | 已修正 | 部分修正 | 遗留 |
|---|---|---|---|---|
| Blocker | 7 | 7 | 0 | 0 |
| Major | 24 | 19 | 5 | 0 |
| Minor | 30+ | 大部分 | 若干 | 见 §5 |

> 数量按去重后的独立问题估算；同一问题可能被多位评审员从不同角度提出。

## 2. Blocker 与修正

| # | 发现 | 来源 | 修正 |
|---|---|---|---|
| B1 | `README.md` 引用不存在的 `reviews/pilot-review.md`，目录树与磁盘不一致 | 结构 / 文风 / 代码 / 可理解性 | 已创建本文件；README 目录树已同步 |
| B2 | `manual/01` 把 `event/_event.py:69` 的 `EventBase` 误写成 `AgentEvent` 基类 | 代码准确性 | 已改为：`EventBase` 是基类（`:69`），`AgentEvent` 是联合类型别名（`:591`）；并补充“不要继承 `AgentEvent`” |
| B3 | `manual/04` 说 `Toolkit.call_tool` 把 `ToolChunk` 转成 `ToolResult*Event` | 代码准确性 | 已改为：`Toolkit.call_tool` 只 yield `ToolChunk`/`ToolResponse`；转换在 Agent 的 `_convert_tool_chunk_to_event`（`_agent.py:4067`） |
| B4 | `manual/04` 把 MCP 工具写成“无条件 ASK，每次都要用户确认” | 代码准确性 / 架构 | 已改为按 `PermissionMode` 的矩阵：`DEFAULT` ASK、`DONT_ASK` DENY、`BYPASS` ALLOW、`EXPLORE` 拒绝非只读 |
| B5 | 没有最小可运行骨架；配方默认读者已有可工作的 Agent | 可理解性 | 新增 [manual/00-quickstart.md](../manual/00-quickstart.md)：安装、凭证、`Msg`/`UserMsg`、`Agent`、`reply`、`reply_stream`、`FunctionTool` |
| B6 | 多个配方缺少 import / 使用未定义符号，照抄会 `NameError` | 可理解性 | 配方已补 import；占位符（`db`、`MyTool`、`...`）已标注需替换 |
| B7 | HITL 从未展开；`Exit(exit_events=None)` 的“挂起”与“结束”没区分 | 可理解性 | 新增 [manual/01-agent-loop.md](../manual/01-agent-loop.md) §5：权限模式、挂起语义、`UserConfirmResultEvent` 恢复示例、中断、schema 忽略 |

## 3. Major 与修正

### 3.1 结构调整

| 发现 | 修正 |
|---|---|
| 02-middleware 缺少“关键对象与职责”，章节模板与其余三章不一致 | 已补“关键对象与职责”表；核心槽位统一为“问题 → 图 → 对象 → 调用链/机制 → 配方 → 坑 → 测试 → 下一步”。02/03/04 保留机制深潜小节，因此顶层节数仍不完全相同 |
| 手册与契约零互链 | 每份手册末尾加“对应契约”；每份契约开头加“对应手册 / 仓库地图” |
| “中间件构造时分桶一次”只写在 agent 契约 | 已移入 [contracts/middleware.md](../contracts/middleware.md) §3 第 2 条；agent 契约保留交叉引用 |
| 同一机制在契约与手册中重复表述 | 已把契约定位为权威表述；手册保留操作摘要并链接契约。仍有少量重复，见 §5 |
| Verification 命令与测试文件清单不一致 | agent/middleware/skill/mcp 四份契约的命令与清单已对齐；测试命令统一加 `cd agentscope` 前缀 |
| README 的 Phase 1 路线图与 repo-map 的 Phase 2 冲突 | 统一为：Phase 1 = 核心 SDK（不含 `app`）；Phase 2 = `app` + `examples`；README 与 repo-map 已同步 |
| EGM 映射表漏了 `Verification` | 已补 |

### 3.2 事实与语义

| 发现 | 修正 |
|---|---|
| `_next_action` 被写成“模型决定下一步” | 已改为：模型产出文本/工具调用，`_next_action` 是确定性状态机 |
| agent 契约称“只负责编排”，低估职责 | 已改为“编排 + 运行时策略（权限、压缩、结构化输出、输入校验、事件/中断）” |
| 结构化输出不变量写成无条件 | 已限定“有 `structured_schema` 时”；无 schema 时按最终文本退出 |
| `_execute_tool_call` 路径缺 DENY / external 分支 | 已补四个出口：ASK、DENY、ALLOW+外部、ALLOW+本地 |
| HITL 恢复忽略新 `structured_schema` 未记录 | 已在 01 §4.3 / §5.2 记录 |
| MCP 状态表把 `is_stateful` 放在配置类上 | 已改为“`is_stateful` 是 `MCPClient` 字段”，配置类只列 command/args/url/headers/timeout |
| MCP 调用顺序图把权限画在模型选择工具之前 | 已拆成“装配期 / 运行期”两张图，运行期顺序为：模型返回 tool call → 权限 → `Toolkit.call_tool` → `MCPTool.call` |
| Skill 的 `scan_subdir` 示例会加载不到技能 | §5 与 §6.2 已改为 `LocalSkillLoader(..., scan_subdir=True)` 或单独注册子目录，并在示例后提示默认只扫根层 |
| 中间件 `setattr` 建议错误 | 已改为：钩子必须定义在类/子类上；实例级 `setattr` 无效；构造后修改类也要重建 Agent |
| 工具组被写成安全隔离 | 已改为“按需加载/节省上下文”；补充 `reset_tools` 会列出所有非 basic 组、模型可自行激活 |
| MCP 工具并发属性缺失 | 已补 `is_concurrency_safe=False`（`_adapters.py:321`），MCP 工具总是顺序执行 |
| stateful HTTP 配方缺 `close()` | 已补 `try/finally: await client.close()` |
| stdio 配方缺平台说明 | 已补 Node.js/npx 前置、Windows 路径示例 |
| 沙箱 MCP 被写成 `MCPTool` | 已改为点名 `GatewayMCPClient` / `GatewayMCPTool`，说明 `GatewayMCPTool` 不是 `MCPTool` 子类 |
| `AgentEvent` 表错误 | 同 B2 |
| `SkillViewer` 权限“永远 ALLOW” | 已限定：`SkillViewer.check_permissions` 恒 ALLOW，但上游 deny/ask 规则可覆盖 |
| `ContentBlockedError` 处理被合并成一句 | 已按源码拆成三种情况：`partial_output`/`requires_review`、非输出阶段、输出阶段无部分输出 |
| `list_tools` 返回类型写成 `list[MCPTool]` | 已改为 `list[ToolBase]`（实际元素为 `MCPTool`） |
| `readOnlyHint` / `read_only_hint` 混用 | 已说明前者是 MCP 服务器注解，后者是内部字段 |
| `agent_config_grouping_test.py` 被当作 agent 测试 | 已从 agent 契约移除，并注明它属于 app 存储层 |
| `workspace_skill_archive_test.py` 被当作 skill 模块测试 | 已标注为 app/workspace 层的技能归档安装测试 |
| 259 个“测试文件”含辅助模块 | 已改为“259 个 `*.py` 文件（含测试与辅助模块）” |
| “8 个后端子包”表述不准 | 已改为“7 个后端子包 + Local 实现” |
| repo-map 对 `app` 体量的判断不公平 | 已改为 SDK/服务层分层取舍：列出 `app` 提供的会话锁、持久化、鉴权、渠道、调度等能力，以及 SDK-only 需自建的清单 |
| repo-map 缺并发、MCP 生命周期、信任边界、每步发现成本 | 已新增 §6“运行时约束”，覆盖并发、中间件状态、MCP 生命周期、信任边界、每步发现成本 |

### 3.3 可理解性补充

| 发现 | 修正 |
|---|---|
| 没有最小运行骨架 | 新增 `00-quickstart.md` |
| Tool 协议没有最小定义 | 新增 `00-quickstart.md` §6 与 `01-agent-loop.md` §6.7：`ToolBase` 字段 + `FunctionTool` 示例 |
| 事件分类缺失、`reply_stream` 无消费示例 | `01-agent-loop.md` §3.1 增加事件分类表与最小消费示例 |
| `ReAct`、`SSE`、`Streamable HTTP`、`frontmatter` 未定义 | README 增加术语表；01/04 首次出现处给出定义 |
| `offloader` / `workspace` 未解释 | repo-map §2/§3 说明 `workspace` 是沙箱抽象；01 与 04 标明 offloader 是可选的上下文卸载接口，Pilot 不展开 |
| 工具组如何激活未说明 | 03 §6.3、04 §5.4 补充 `reset_tools` 元工具及其 schema 行为 |
| HITL 恢复示例缺失 | 01 §5.2 给出完整的 `UserConfirmResultEvent` + `ConfirmResult` + `ToolCallBlock` 示例 |

## 4. 校验结果

- **链接与行号**：机器检查通过——所有相对链接存在，所有 `#L<行号>` 不超过目标文件行数。
- **语义锚点**：对代码准确性评审点名的偏移锚点做了逐条修正（如 `_agent.py:998`、`:1194`、`:3728`、`_local_loader.py:95`、`_tool_group.py:89`、`_mcp_client.py:223`、`_adapters.py:419`、`_mcp_client.py:392`、`_model_router.py:155`）。
- **测试锚点**：四份契约的 pytest 命令与文件清单已对齐；`agent_config_grouping_test.py` 与 `workspace_skill_archive_test.py` 的模块归属已调整。
- **安全语义**：MCP 权限矩阵、信任边界、stdio 命令执行、Skill 指令注入面已写入手册与契约。

## 5. 遗留项与 Phase 1 建议

以下不是 blocker，但在进入 Phase 1 前应逐步处理：

1. **术语逐篇统一**：README 已有术语表，但正文仍有 `Skill/技能`、`system prompt/系统提示`、`workspace/沙箱` 混用。建议 Phase 1 做一次全量术语替换。
2. **语气统一**：部分口语化表达（“塞进”“跑在”“挂了”）仍在 03/04 少量出现；契约与手册的语气尚未完全一致。
3. **重复表述**：契约是权威表述，手册保留操作摘要；但 `on_acting` 边界、`ReplyEndEvent` 吞事件、MCP 不可达跳过等规则仍在多处出现。Phase 1 可统一为“手册只写场景差异 + 链接契约条目”。
4. **章节模板未完全一致**：02/03/04 为机制深潜保留了额外 H2（如“中间件状态放在哪里”“生命周期与失败语义”），与 01 的 8 节模板不完全相同。若要求严格统一，可在 Phase 1 决定“模板槽位 + 可选深潜节”的固定写法。
5. **文件级链接行号**：README 约定允许文件级链接省略行号；若团队要求所有源码链接都带行号，需要再统一一轮。
6. **`app` 与 `examples` 未覆盖**：Pilot 只覆盖四个模块；服务层（65k 行）与 11 个示例的映射是 Phase 2 的主体。
7. **Drift Report 未跑**：本次只做了人工/评审员核对与机器链接检查；正式发布前建议跑 `egm-drift-report`，对契约与源码做逐条一致性检查。

## 6. 总体判断

修订后的 Pilot 已经达到“可读、可跳转、可照着做最小示例”的水平：

- 四条主链路（Agent 循环、中间件、Skill、MCP）都有真实源码锚点；
- 权限模式、HITL、并发、MCP 生命周期、信任边界等关键约束已写入；
- 所有配方都有 import 或明确的占位符说明；
- 遗留问题主要是术语/语气/重复表述的打磨，以及 Phase 2 的服务层覆盖。

建议以本 Pilot 的格式为模板进入 Phase 1，但在写 `app` 之前先完成一次术语统一和 `egm-drift-report`，避免把风格问题放大到 226 个文件的服务层章节。

## 7. 第二轮复审（新手可执行性）

第二轮只复核修订点，发现 2 个新的 blocker，均已修正：

| 发现 | 修正 |
|---|---|
| HITL 恢复示例用 `<pending tool call id>` 和硬编码 `ToolCallBlock`，读者拿不到 pending call；且 `ConfirmResult.tool_call` 会覆盖挂起调用的 `name`/`input` | [manual/01-agent-loop.md](../manual/01-agent-loop.md) §5.2 改为 `reply_stream` 捕获 `RequireUserConfirmEvent`，用 `event.tool_calls[0]` 原样构造 `ConfirmResult`；补“修改 `tool_call` 等于改命令”的警告 |
| quickstart 用 `Bash` 跑“列文件”，Windows 上 `dir` 触发 `ASK`，`reply` 返回等待消息，脚本没有确认入口 | [manual/00-quickstart.md](../manual/00-quickstart.md) §4 改为无工具 `Toolkit()` + 简单提示；`Bash`/Windows 注意事项放入说明，工具调用与确认指向 01 §5 |
| 安装缺 `uv`/venv/回退方案 | 00-quickstart §2 补 `pip install uv`、`uv venv`、Windows/macOS 激活、`python -m venv` 回退 |
| Skill §6.3 丢弃 Toolkit | [manual/03-skill.md](../manual/03-skill.md) §6.3 改为 `toolkit = Toolkit(...)` + `agent = Agent(..., toolkit=toolkit)` |
| 02 §8 多条配方不自包含 | [manual/02-middleware.md](../manual/02-middleware.md) §8 补 import 与最小骨架；`MyTool`/`"text"` 标注为占位符/工具特有输入 |
| quickstart 对 `is_read_only=True` 的权限描述错误 | 改为“非只读默认 `ASK`；只读快速路径自动 `ALLOW`” |
| 04 §8.8 指向不存在的 Phase 1 章节 | [manual/04-mcp.md](../manual/04-mcp.md) §8.8 标注“Phase 1 预留，不是可运行配方” |
| 04 §8.1 Windows 路径写死 | 改为 `sys.platform` 选择路径，并补 Windows `npx` shim 说明 |
| quickstart 缺 DashScope key 入口/OpenAI 替代 | 补控制台链接与模型/凭证 `__init__.py` 指针 |

第二轮复核确认通过：README 目录树/Phase 划分、quickstart import、01 §5 的“挂起/结束/schema”说明。

## 8. 第三轮复审（代码准确性）

第三轮只核对修订点，**未发现新的 blocker**；3 个 major 与 3 个 minor 已修正：

| 发现 | 修正 |
|---|---|
| 结构化输出宽限耗尽被不变量写成不存在 | [contracts/agent.md](../contracts/agent.md) §3 第 8 条与 [manual/01-agent-loop.md](../manual/01-agent-loop.md) §4.4 补 `EXCEED_MAX_ITERS` 分支（`_agent.py:3750`、`:3773`） |
| `DONT_ASK` 下 MCP 工具被写成“直接不可用” | [manual/04-mcp.md](../manual/04-mcp.md) §5.5 与 [contracts/mcp.md](../contracts/mcp.md) 第 11 条补“无匹配 allow 规则时”；只读快速路径与 allow 规则仍可用 |
| `DONT_ASK` 权限表漏工作目录编辑/allow 规则出口 | [manual/01-agent-loop.md](../manual/01-agent-loop.md) §5.1 补工作目录自动允许、allow 规则、只读路径 |
| `EXPLORE` 的 ask 规则优先级 | 01 / 04 / contracts/mcp 补“无 deny/ask 规则时”，并注明 ask 规则可把只读调用转为 `ASK` |
| quickstart 的 `Bash`/`FunctionTool` 权限说明 | 改为“非只读命令/工具才确认”；说明 `ls`/`find` 与 `is_read_only=True` 会走只读快速路径自动 `ALLOW` |
| contracts/mcp 两处行号锚点 | `DONT_ASK` 改 `:583` / `:550` / `:576`；stateful 的 `cache_mode` 改 `:606` |

第三轮核对通过项：quickstart 导入、HITL 全链路、§4.6 四个出口、02/03 的 `setattr`/`scan_subdir`、04 的并发/生命周期/网关类型、四份契约的测试清单。

## 9. 冻结结论

截至第三轮，**未发现未解决的 blocker**；3 个 major 与 3 个 minor 已修正。Pilot 文档可进入冻结，遗留的术语/语气/重复表述问题见 §5，建议在 Phase 1 开始前统一处理一次。
