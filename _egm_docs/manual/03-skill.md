# 03 · Skill：按需展开的领域能力

> 目标：你能写一个可被 Agent 发现的 `SKILL.md`，理解它为什么“不是工具”，并知道从加载到执行、以及信任边界上的完整链路。
> 前置：先读 [01-agent-loop.md](01-agent-loop.md) 和 [02-middleware.md](02-middleware.md)。

## 1. 本章解决什么问题

你有一份领域知识、操作手册或固定流程，希望 Agent 在需要时遵循，但又不想把整份文档写入每次请求的系统提示。Skill 的解法是 **渐进式披露**：

1. system prompt 里只放技能目录（名称 + 描述 + 目录路径）；
2. 模型判断需要时，调用 `Skill` 工具读取完整 Markdown；
3. 模型按 Markdown 里的指令，使用已有工具或目录内资源。

注意：这里的“按需”只延迟了**首次注入成本**。一旦 `Skill` 工具返回正文，它会作为工具结果留在对话上下文中，之后每个模型步都会携带它，直到上下文压缩。技能描述写得不好导致模型不调用/调错，也是这套设计的失败模式。

`skill/` 目录本身只有 **数据模型 + 加载器**；真正的执行在 `tool` 和 `agent` 两个模块。

## 2. 一张图

```mermaid
flowchart LR
    A["SKILL.md<br/>YAML frontmatter + body"] --> B["LocalSkillLoader<br/>list_skills()"]
    B --> C["ToolGroup.skills_or_loaders"]
    C --> D["Toolkit._get_available_skills(groups)"]
    D --> E["Toolkit.get_skill_instructions()"]
    E --> F["Agent._get_system_prompt()<br/>技能目录注入"]
    F --> G["模型决定调用 Skill 工具"]
    G --> H["SkillViewer.call(skill)"]
    H --> I["返回 skill.markdown"]
    I --> J["模型按 Markdown 执行<br/>使用已有工具/目录资源"]
```

## 3. 关键对象与职责

| 对象 | 位置 | 职责 |
|---|---|---|
| `Skill` | [`skill/_base.py:7`](../../agentscope/src/agentscope/skill/_base.py#L7) | 数据类：`name`、`description`、`dir`、`markdown`、`updated_at` |
| `SkillLoaderBase` | [`skill/_base.py:23`](../../agentscope/src/agentscope/skill/_base.py#L23) | 抽象加载器，只有 `list_skills()` |
| `LocalSkillLoader` | [`skill/_local_loader.py:41`](../../agentscope/src/agentscope/skill/_local_loader.py#L41) | 扫描目录、解析 `SKILL.md` |
| `ToolGroup` | [`tool/_tool_group.py:10`](../../agentscope/src/agentscope/tool/_tool_group.py#L10) | 持有技能/加载器，按组管理 |
| `Toolkit` | [`tool/_toolkit.py:66`](../../agentscope/src/agentscope/tool/_toolkit.py#L66) | 汇总技能、生成目录提示、暴露 `Skill` 工具 |
| `SkillViewer` | [`tool/_builtin/_skill.py:18`](../../agentscope/src/agentscope/tool/_builtin/_skill.py#L18) | 模型实际调用的 `Skill` 工具 |
| `ResetTools` | [`tool/_builtin/_meta.py:21`](../../agentscope/src/agentscope/tool/_builtin/_meta.py#L21) | 内置元工具，模型用它激活/停用工具组 |

## 4. 调用链：从注册到执行

### 4.1 注册：字符串自动变成加载器

`Toolkit` 构造参数 `skills_or_loaders` 接受三种形态：

| 输入 | 行为 |
|---|---|
| `str` | 包成 `LocalSkillLoader(directory=path)`（[`_tool_group.py:89`](../../agentscope/src/agentscope/tool/_tool_group.py#L89)）；**默认只扫描该目录根层，不递归** |
| `Skill` | 直接使用 |
| `SkillLoaderBase` | 直接使用 |

`Toolkit.__init__` 把它交给 `basic` 工具组（[`_toolkit.py:127`](../../agentscope/src/agentscope/tool/_toolkit.py#L127)）。

### 4.2 发现：按激活组汇总

`Toolkit._get_available_skills(groups)`（[`_toolkit.py:394`](../../agentscope/src/agentscope/tool/_toolkit.py#L394)）：

1. 过滤条件永远是 `["basic"] + groups`；
2. 对每个工具组调用 `group.list_skills()`；
3. 同名技能后者覆盖前者，并记录 warning。

`ToolGroup.list_skills`（[`_tool_group.py:101`](../../agentscope/src/agentscope/tool/_tool_group.py#L101)）对 `Skill` 直接收集，对加载器 `await loader.list_skills()`。

### 4.3 加载：解析 `SKILL.md`

[`LocalSkillLoader._load_single_skill`](../../agentscope/src/agentscope/skill/_local_loader.py#L58)：

1. 找 `SKILL.md`（大小写不敏感，[`_find_skill_md`](../../agentscope/src/agentscope/skill/_local_loader.py#L16)）。
2. 取 `mtime`，命中缓存且 `updated_at` 相同就直接返回（[`_local_loader.py:71`](../../agentscope/src/agentscope/skill/_local_loader.py#L71)）。
3. 用 `utf-8-sig` 读取（兼容 BOM），`frontmatter.loads` 解析 YAML 前置元数据（[`_local_loader.py:81`](../../agentscope/src/agentscope/skill/_local_loader.py#L81)）。
4. 必须有 `name` 和 `description`，否则记录 warning 后跳过（[`_local_loader.py:95`](../../agentscope/src/agentscope/skill/_local_loader.py#L95)）。
5. 构造 `Skill(name=..., description=..., dir=skill_root, markdown=content.content, updated_at=...)`。

`list_skills` 会把根目录和（可选的）子目录 manifest 收集起来，用 `asyncio.gather` 并发加载（[`_local_loader.py:144`](../../agentscope/src/agentscope/skill/_local_loader.py#L144)、[`_local_loader.py:169`](../../agentscope/src/agentscope/skill/_local_loader.py#L169)）。**注意：每次调用都会重新发现 manifest**，`scan_subdir=True` 时还会 `os.walk`；技能树很大时这是每步推理的固定成本。

### 4.4 注入：只放目录，不放正文

`Agent._get_system_prompt`（[`_agent.py:3343`](../../agentscope/src/agentscope/agent/_agent.py#L3343)）调用：

```python
skill_instructions = await self.toolkit.get_skill_instructions(
    self.state.tool_context.activated_groups,
)
if skill_instructions:
    prompt.append(skill_instructions)
```

`get_skill_instructions`（[`_toolkit.py:431`](../../agentscope/src/agentscope/tool/_toolkit.py#L431)）用 `DEFAULT_SKILL_INSTRUCTION` 模板渲染：

```text
<agent-skills>
Skills are a collection of instructions, scripts, and resources ...
**IMPORTANT**: Skills are NOT tools, and you cannot call a skill directly.
To use a skill, you MUST use the `Skill` tool ...
# Available Skills:
<skill>
<name>...</name>
<description>...</description>
<dir>...</dir>
</skill>
</agent-skills>
```

没有技能时返回 `None`，不会注入空块（[`_toolkit.py:462`](../../agentscope/src/agentscope/tool/_toolkit.py#L462)）。

### 4.5 暴露：有技能才注册 `Skill` 工具

`Toolkit._get_available_tools`（[`_toolkit.py:473`](../../agentscope/src/agentscope/tool/_toolkit.py#L473)）先收集技能；只有存在技能时才把内置 `SkillViewer` 放进可用工具表（[`_toolkit.py:496`](../../agentscope/src/agentscope/tool/_toolkit.py#L496)）。

`SkillViewer` 的关键属性：

- `name = "Skill"`（[`_skill.py:21`](../../agentscope/src/agentscope/tool/_builtin/_skill.py#L21)）
- `is_concurrency_safe = True`、`is_read_only = True`、`is_state_injected = True`（[`_skill.py:44`](../../agentscope/src/agentscope/tool/_builtin/_skill.py#L44)）
- `SkillViewer.check_permissions` 恒返回 `ALLOW`（[`_skill.py:79`](../../agentscope/src/agentscope/tool/_builtin/_skill.py#L79)），但上游的 deny/ask 规则仍可覆盖它。

### 4.6 执行：返回完整 Markdown

模型调用 `Skill(skill="my-skill")` 后，`Toolkit.call_tool` 会：

1. 校验工具可用（`Skill` 是否在当前激活组里）；
2. 解析参数；
3. 因为 `is_state_injected=True` 且不是 MCP/外部工具，注入 `_agent_state`（[`_toolkit.py:306`](../../agentscope/src/agentscope/tool/_toolkit.py#L306)）；
4. 调用 `SkillViewer.call(skill=..., _agent_state=...)`。

`SkillViewer.call`（[`_skill.py:90`](../../agentscope/src/agentscope/tool/_builtin/_skill.py#L90)）：

```python
skills = await self._get_skills_method(_agent_state.tool_context.activated_groups)
target_skill = skills.get(skill)
if not target_skill:
    return ToolChunk(... SkillNotFoundError ...)
return ToolChunk(content=[TextBlock(text=target_skill.markdown)])
```

返回的是 `target_skill.markdown`，**不包含** frontmatter。模型拿到正文后，按其中的指令调用已有工具或读取 `dir` 下的资源。

## 5. `SKILL.md` 示例

```markdown
---
name: release-checklist
description: 发布 AgentScope 新版本前的检查清单。当用户要求“发版/发布/release”时使用。
---

# Release Checklist

1. 运行 `pytest tests/`。
2. 检查 `docs/changelog.md` 是否有本次条目。
3. 确认 `pyproject.toml` 版本号与 tag 一致。
4. 在 `#release` 频道通知。

本技能目录下的 `scripts/verify.sh` 可用于第 1 步。
```

对应目录：

```text
skills/
└── release-checklist/
    ├── SKILL.md
    └── scripts/verify.sh
```

> 注意：这个目录结构默认**加载不到**。`LocalSkillLoader` 默认 `scan_subdir=False`，只扫描传入目录的根层。要么把 `SKILL.md` 放在 `skills/SKILL.md`，要么显式 `LocalSkillLoader("./skills", scan_subdir=True)`。

## 6. 开发配方

### 6.1 创建一个本地技能

1. 建目录 `skills/<name>/`。
2. 写 `SKILL.md`，frontmatter 必须有 `name`、`description`。
3. 在正文里写“什么时候用、按什么步骤做、需要哪些工具/文件”。
4. 资源文件放在同目录，正文用相对路径引用；模型拿到的 `dir` 就是技能根目录。

### 6.2 注册到 Agent

```python
from agentscope.agent import Agent
from agentscope.skill import LocalSkillLoader
from agentscope.tool import Toolkit

# 方式 A：每个技能目录单独注册
agent = Agent(
    ...,
    toolkit=Toolkit(skills_or_loaders=[
        LocalSkillLoader("./skills/release-checklist"),
    ]),
)

# 方式 B：扫描父目录的子目录
agent = Agent(
    ...,
    toolkit=Toolkit(skills_or_loaders=[
        LocalSkillLoader("./skills", scan_subdir=True),
    ]),
)
```

直接传字符串 `"./skills"` 只会扫描根层，不会递归；上面的 §5 示例必须用 `scan_subdir=True` 或单独注册子目录。

### 6.3 按工具组按需加载技能

```python
from agentscope.agent import Agent
from agentscope.tool import ToolGroup, Toolkit

toolkit = Toolkit(
    tool_groups=[
        ToolGroup(
            name="release",
            description="发布相关工具与技能",
            skills_or_loaders=["./skills/release"],
        ),
    ],
)
agent = Agent(..., toolkit=toolkit)
```

模型只有在激活 `release` 组后，才能看到该组技能目录并调用 `Skill` 读取；`basic` 组永远可用（[`_toolkit.py:412`](../../agentscope/src/agentscope/tool/_toolkit.py#L412)）。

**这不是安全隔离**：模型可以调用内置 `reset_tools` 自行激活任意非 `basic` 组，而且 `reset_tools` 的 schema 会列出所有非 basic 组的名称和描述（[`_meta.py:59`](../../agentscope/src/agentscope/tool/_builtin/_meta.py#L59)）。组只节省上下文，不控制权限。真正的隔离需要：不要把该组注册给这个 Agent，或用权限规则/中间件按工具名拦截。

### 6.4 自定义加载器（数据库/远程仓库）

```python
from agentscope.skill import Skill, SkillLoaderBase

class MyLoader(SkillLoaderBase):
    async def list_skills(self) -> list[Skill]:
        rows = await db.fetch_all_skills()
        return [
            Skill(
                name=row.name,
                description=row.description,
                dir=row.dir,
                markdown=row.markdown,
                updated_at=row.updated_at,
            )
            for row in rows
        ]
```

直接传给 `Toolkit(skills_or_loaders=[MyLoader()])`。`db` 是占位符，需要替换成你的数据源。

### 6.5 技能需要额外工具

Skill 本身**不会**注册任何工具。如果技能要求 Agent 使用某个工具：

- 把该工具放在同一个 `ToolGroup` 的 `tools` 里；
- 或通过 MCP 注册（见 [04-mcp.md](04-mcp.md)）；
- 或在技能正文里明确“调用现有的 `Bash` / `Read` / `Grep`”。

### 6.6 调试技能是否被看到

```python
# 1. 看目录提示
prompt = await toolkit.get_skill_instructions(agent.state.tool_context.activated_groups)

# 2. 看当前可用技能
skills = await toolkit._get_available_skills(agent.state.tool_context.activated_groups)
print(skills.keys())

# 3. 看 `Skill` 工具是否注册
schemas = await toolkit.get_tool_schemas(agent.state.tool_context.activated_groups)
```

## 7. 信任边界

Skill 的正文本质是**进入模型上下文的指令**。这会带来两个风险：

1. **指令注入**：如果技能来自用户上传、远程仓库或第三方市场，正文可以要求模型忽略系统提示、泄露上下文、调用危险工具。AgentScope 的上传/归档接口会做路径和文件结构校验，但不会审查正文语义。
2. **持久占用**：`Skill` 工具返回的完整 Markdown 会作为工具结果留在上下文里，之后每个模型步都会携带，直到压缩。

建议：

- 只加载可信来源的技能；对上传/远程技能做内容审查或静态扫描。
- 不要把技能当作权限边界；技能里让模型调用的工具仍走各自的权限检查。
- 对不可信技能，考虑在独立 Agent / 独立工具组中运行，并收紧该 Agent 的权限规则。

## 8. 常见坑

1. **把 Skill 当工具直接调用。**
   模型不能 `skill(...)`；必须先调用名为 `Skill` 的工具读取内容。系统提示模板明确写了这一点。

2. **`name` / `description` 缺失会被跳过。**
   `_load_single_skill` 记录 warning 后返回 `None`，不抛异常（[`_local_loader.py:95`](../../agentscope/src/agentscope/skill/_local_loader.py#L95)）。技能“没出现”时先检查 frontmatter。

3. **`scan_subdir` 默认 False。**
   技能放在 `skills/foo/SKILL.md` 而根目录没有 `SKILL.md` 时，默认加载不到；要么设 `scan_subdir=True`，要么把每个技能目录作为 `directory` 分别注册。

4. **mtime 缓存可能读到旧内容。**
   修改 `SKILL.md` 后如果 mtime 没变（例如某些同步/还原工具），加载器会命中旧缓存。

5. **同名技能会被覆盖。**
   多组技能合并时，后者覆盖前者并记录 warning（[`_toolkit.py:419`](../../agentscope/src/agentscope/tool/_toolkit.py#L419)）。给技能加命名空间前缀。

6. **`SkillViewer` 只认当前激活组。**
   如果技能在未激活的组里，即使系统提示里曾经出现过，`Skill` 工具也会返回 `SkillNotFoundError`。

7. **技能目录会进系统提示，但正文不会。**
   这是设计目的；不要指望模型在没调用 `Skill` 前就知道正文细节。描述要写得足够“可被检索”。

8. **技能不解决权限。**
   `SkillViewer.check_permissions` 恒返回 `ALLOW`，但上游 deny/ask 规则仍可覆盖；技能正文里让模型调用的工具也照常走权限检查。

9. **渐进式披露不是零成本。**
   它降低的是“首次请求前的常驻占用”；正文一旦加载就会留在上下文，按需展开只是延迟成本。

## 9. 测试锚点

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/skill_loader_test.py tests/toolkit_skill_test.py
```

- [`tests/skill_loader_test.py`](../../agentscope/tests/skill_loader_test.py) —— 加载器、frontmatter、缓存、大小写
- [`tests/toolkit_skill_test.py`](../../agentscope/tests/toolkit_skill_test.py) —— 提示注入、`Skill` 工具、组过滤

另外，[`tests/workspace_skill_archive_test.py`](../../agentscope/tests/workspace_skill_archive_test.py) 验证的是 **app/workspace 层的技能归档安装**（zip/tar、路径穿越、大小限制），不是 `skill` 模块的加载/注入行为。

## 10. 下一步

Skill 是“把知识给模型”，MCP 是“把外部工具给模型”。继续读 [04-mcp.md](04-mcp.md)，看 `MCPClient` 如何处理连接、工具发现、权限与进度流。
对应契约：[contracts/skill.md](../contracts/skill.md)。
