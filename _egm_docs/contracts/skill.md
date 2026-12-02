# `skill` 模块契约

> EGM Peanut。描述 `agentscope/src/agentscope/skill/` 及其执行链路的公开边界。
> 注意：`skill/` 目录本身只有数据模型与本地加载器；真正的“执行”发生在 `tool` 与 `agent` 模块。
> 对应手册：[manual/03-skill.md](../manual/03-skill.md)；仓库地图：[00-repo-map.md](../00-repo-map.md)。

## 1. 模块职责

Skill 是**按需展开的领域知识/流程包**：一个目录下放 `SKILL.md`（YAML frontmatter + Markdown 指令）和可选资源文件。Agent 的系统提示里只出现技能目录（名称、描述、目录路径），模型需要时调用 `Skill` 工具读取完整 Markdown，再按指令使用工具或资源。

公开入口见 [`skill/__init__.py`](../../agentscope/src/agentscope/skill/__init__.py#L1)。

## 2. Interface（公开接口）

| 符号 | 位置 | 说明 |
|---|---|---|
| `Skill` | [`skill/_base.py:7`](../../agentscope/src/agentscope/skill/_base.py#L7) | 数据类：`name`、`description`、`dir`、`markdown`、`updated_at` |
| `SkillLoaderBase` | [`skill/_base.py:23`](../../agentscope/src/agentscope/skill/_base.py#L23) | 抽象基类，唯一方法 `list_skills()` |
| `LocalSkillLoader` | [`skill/_local_loader.py:41`](../../agentscope/src/agentscope/skill/_local_loader.py#L41) | 从本地目录加载 `SKILL.md` |
| `SkillViewer` | [`tool/_builtin/_skill.py:18`](../../agentscope/src/agentscope/tool/_builtin/_skill.py#L18) | 模型可见的 `Skill` 工具，按名称返回完整 Markdown |
| `Toolkit.get_skill_instructions` | [`tool/_toolkit.py:431`](../../agentscope/src/agentscope/tool/_toolkit.py#L431) | 渲染技能目录到系统提示 |
| `Toolkit._get_available_skills` | [`tool/_toolkit.py:394`](../../agentscope/src/agentscope/tool/_toolkit.py#L394) | 按激活工具组合并技能 |
| `ToolGroup.skills_or_loaders` | [`tool/_tool_group.py:35`](../../agentscope/src/agentscope/tool/_tool_group.py#L35) | 工具组内的技能/加载器 |

### 2.1 `SKILL.md` 约定

`LocalSkillLoader._load_single_skill`（[`_local_loader.py:58`](../../agentscope/src/agentscope/skill/_local_loader.py#L58)）要求：

- 文件名大小写不敏感地匹配 `SKILL.md`（[`_find_skill_md`](../../agentscope/src/agentscope/skill/_local_loader.py#L16)）。
- 文件用 `frontmatter` 解析 YAML 前置元数据，必须有 `name` 和 `description`（[`_local_loader.py:95`](../../agentscope/src/agentscope/skill/_local_loader.py#L95)）；缺一就记录 warning 后跳过。
- 读取使用 `utf-8-sig`，兼容 Windows 编辑器写入的 BOM（[`_local_loader.py:87`](../../agentscope/src/agentscope/skill/_local_loader.py#L87)）。
- `markdown` 字段保存 frontmatter 之后的内容；`dir` 保存技能根目录，供技能引用同目录资源。

## 3. Invariants（必须保持的约束）

1. **Skill 不是 Tool。**
   系统提示模板明确写“Skills are NOT tools, and you cannot call a skill directly”（[`_toolkit.py:51`](../../agentscope/src/agentscope/tool/_toolkit.py#L51)）。模型必须先调用 `Skill` 工具读取指令。

2. **技能目录只在有技能时注入。**
   `get_skill_instructions` 在没有技能时返回 `None`（[`_toolkit.py:462`](../../agentscope/src/agentscope/tool/_toolkit.py#L462)）；`_get_available_tools` 也只有在存在技能时才注册 `SkillViewer`（[`_toolkit.py:496`](../../agentscope/src/agentscope/tool/_toolkit.py#L496)）。没有技能时模型看不到 `Skill` 工具。

3. **技能按工具组过滤，`basic` 永远包含。**
   `_get_available_skills` 使用 `groups_filter = ["basic"] + (groups or [])`（[`_toolkit.py:412`](../../agentscope/src/agentscope/tool/_toolkit.py#L412)）；停用某个组会同时隐藏该组的技能目录。但工具组不是安全边界：模型可调用 `reset_tools` 自行激活非 basic 组，且 schema 会列出所有非 basic 组的名称/描述。

4. **同名技能后者覆盖前者，并记录 warning。**
   [`_toolkit.py:419`](../../agentscope/src/agentscope/tool/_toolkit.py#L419) 起按遍历顺序写入 `OrderedDict`；重复名称会覆盖。

5. **加载器缓存按 `mtime` 失效。**
   `_load_single_skill` 用文件修改时间判断缓存是否有效（[`_local_loader.py:71`](../../agentscope/src/agentscope/skill/_local_loader.py#L71)）。如果内容变了但 mtime 没变（例如某些同步工具），会命中旧缓存。

6. **`scan_subdir` 默认关闭。**
   `LocalSkillLoader(directory, scan_subdir=False)` 默认只看目录本身；要扫描子目录必须显式打开（[`_local_loader.py:44`](../../agentscope/src/agentscope/skill/_local_loader.py#L44)）。

7. **`SkillViewer` 是只读、并发安全、状态注入工具。**
   类属性在 [`_skill.py:44`](../../agentscope/src/agentscope/tool/_builtin/_skill.py#L44) 起：`is_concurrency_safe=True`、`is_read_only=True`、`is_state_injected=True`；`check_permissions` 恒返回 `ALLOW`（[`_skill.py:79`](../../agentscope/src/agentscope/tool/_builtin/_skill.py#L79)）。但上游 deny/ask 规则仍可覆盖它。

8. **`SkillViewer` 只返回当前激活组里的技能。**
   它把 `_agent_state.tool_context.activated_groups` 传给 `_get_skills_method`（[`_skill.py:112`](../../agentscope/src/agentscope/tool/_builtin/_skill.py#L112)）；找不到返回 `SkillNotFoundError`。

9. **渐进式披露只延迟首次成本。**
   `SkillViewer` 返回完整 `markdown`（[`_skill.py:127`](../../agentscope/src/agentscope/tool/_builtin/_skill.py#L127)）；正文作为工具结果留在上下文，之后每个模型步都会携带，直到压缩。

10. **技能正文是信任边界。**
    技能可能来自本地上传、远程仓库或第三方市场。正文会原样进入模型上下文，具备指令注入能力。上传/归档接口只校验路径和文件结构，不审查语义；不要把不可信技能直接加载进高权限 Agent。

## 4. Side Effects（可观察副作用）

- **读文件系统**：`LocalSkillLoader.list_skills()` 会 `os.walk`（可选）并并发读取所有 `SKILL.md`（[`_local_loader.py:144`](../../agentscope/src/agentscope/skill/_local_loader.py#L144)、[`_local_loader.py:169`](../../agentscope/src/agentscope/skill/_local_loader.py#L169)）。每次调用都会重新发现 manifest。
- **改写系统提示**：`Agent._get_system_prompt` 把技能目录追加到 prompt（[`_agent.py:3348`](../../agentscope/src/agentscope/agent/_agent.py#L3348)）。
- **工具调用结果**：`Skill` 工具返回一个 `ToolChunk`，内容是一段 `TextBlock`（完整 Markdown），不是事件流。

## 5. Verification（验证锚点）

在仓库的 `agentscope/` 目录下执行：

```bash
cd agentscope
pytest tests/skill_loader_test.py tests/toolkit_skill_test.py
```

对应测试文件：

- [`tests/skill_loader_test.py`](../../agentscope/tests/skill_loader_test.py) —— 加载器、frontmatter、缓存、大小写
- [`tests/toolkit_skill_test.py`](../../agentscope/tests/toolkit_skill_test.py) —— 提示注入、`Skill` 工具、组过滤

> [`tests/workspace_skill_archive_test.py`](../../agentscope/tests/workspace_skill_archive_test.py) 验证的是 app/workspace 层的技能归档安装（zip/tar、路径穿越、大小限制），不是本模块的加载/注入行为。
