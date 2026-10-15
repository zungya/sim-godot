# event-layer：事件层、门与开发阶段格式规则

- 任务 ID：event-layer
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：待用户确认
- 依据：用户 2026-10-15 对话中的需求与答复（含「完成版本升级后直接删掉旧项目」的补充要求），逐条记录在「需求与决策」；[后续规划](../../roadmap.md#对象放置与专用属性)
- Git 基线：81a28a96e4c9aef496bbc500a76ecdc3ff3d9020
- 下一接手者：用户确认后由 Codex 执行

## 需求与决策

### 用户已确认

| ID | 决策 |
| --- | --- |
| D1 | 门是一片格子，行为像墙，绑定的 PassEvent 执行后可以通行。门与 terrain 合并：terrain 增加 PassEvent 绑定，为空时就是普通地形；删除 entrance 对象类型，门作为地形种类库中的一个预设 |
| D2 | 新增分类节点 Event，不在画布上绘制，下面暂时只能创建 PassEvent 和 SignalEvent |
| D3 | 三层分工：Trigger 汇总「发生这件事后要调用哪些 Event」；Event 负责执行，PassEvent 把绑定它的门的 IndependentOccupy 变为 false，同层角色即可通过；Signal 向外输出信息，例如输出到终端，以后还有阵营情报箱 |
| D4 | detection 从 trigger 移到 semantic |
| D5 | 旧项目作废重建，不写迁移代码。修改 AGENTS.md：当前是开发阶段，没有必须保留的项目或导出文件，避免兼容规则长期残留造成混乱 |
| D6 | eventTrigger 这次增加事件列表，补全「对象 → eventTrigger → Event」的关系链 |
| D7 | SignalEvent 只输出到 noticeCli，带一段文字，先作测试用 |
| D8 | 完成版本升级后，直接删除本机的旧项目 |

### 默认处理（确认计划时可改）

| ID | 处理 |
| --- | --- |
| P1 | 不兼容变更仍然增加版本号，但不迁移：旧版本文件被明确拒绝，提示版本不受支持，而不是报出一串缺节点、未知类型的错误。本次为 sim-node 3、sim-project 3、sim-scene 2。升项目版本是为了让旧项目在打开时就被一条消息拒绝，而不是每张地图都以损坏文本打开 |
| P2 | 新增属性在磁盘缺失时补默认值并报 warning 的现有规则保留；它不涉及旧数据迁移，也不会造成混乱 |
| P3 | 类型名用 passEvent、signalEvent，与 eventTrigger、noticeCli 同为小驼峰；用户提到的 OpenEvent 即 passEvent |
| P4 | event 分类节点放在 trigger 与 signal 之间，对应「触发 → 执行 → 输出」 |
| P5 | 门的预设名为 entrance_preset：Layer、Mask、IndependentOccupy、可摧毁等数值与 wall_preset 相同，颜色改为棕色 [0.55, 0.38, 0.22]。所有地形种类都有 PassEvent 字段，为空即普通地形 |
| P6 | eventTrigger 的事件列表有序、不重复，最多 100 项，可以为空；触发时按顺序调用 |
| P7 | signalEvent 的文字沿用现有 string 规则（单行、1–256 个码位），默认「测试信号」；输出目标可以为空，表示不输出 |
| P8 | F5 开发预览改用新目录 `user://workspace_preview_v3` |
| P9 | 删除仍被 eventTrigger 事件列表引用的事件时拒绝，并沿用阶段 2 R2 的具名提示 |
| P10 | D8 的删除是执行时的一次性清理，不做成编辑器功能，编辑器仍不会自动删除任何项目。范围限于 Godot 用户数据目录 `~/Library/Application Support/Godot/app_userdata/sim-front/` 下的：旧 F5 预览项目 `workspace_preview_v2`；早期测试残留的临时目录（`calibration_check_*`、`document_integration_*`、`map_tabs_check_*`、`project_manager_checks_*`、`storage_*`、`store_check_*`、`workspace_fixture_*`）；早期人工截图输出 `previews`。不动 `logs`、`shader_cache`、`vulkan`、`objectdb_snapshots` 等引擎数据。用户在其他位置用项目管理页建的项目不在范围内，由用户另行处理 |

## 范围与行为

### 做

- AGENTS.md 与 scene_format.md 的格式演进规则改为开发阶段规则，删除已无意义的兼容说明（laser 的文本修复方式、旧 camera 补默认值后冲突的已知边界）及对应的过时测试。
- 版本号升级与旧版本拒绝；F5 预览目录更换。
- 全部验证通过后，按 P10 一次性删除本机旧项目与测试残留。
- 新增 event 分类节点与 passEvent、signalEvent 两种对象。
- detection 改挂 semantic。
- 删除 entrance 类型；terrain 增加 pass_event；地形种类库增加 entrance_preset。
- 新增 node_refs kind，用于 eventTrigger 的事件列表，并提供 Inspector 列表编辑。
- 把事件链的语义约定写进 scene_format.md，供外部 RL 程序参考。

### 不做

- 任何执行语义：编辑器不运行触发、事件或信号。
- timer 的事件列表；object、character、area、timer、noticeCli 的专用属性。
- 关门（让门恢复占位）的语义、信号文字模板、noticeCli 以外的输出目标。
- 迁移或读取旧版本文件。

### 场景树

| 分类 | 可创建对象 |
| --- | --- |
| staticEntity | terrain（含门）、object |
| dynamicEntity | character、camera |
| semantic | area、jump、detection |
| trigger | timer、eventTrigger |
| event（新） | passEvent、signalEvent |
| signal | noticeCli |

### 用户流程

1. **做一扇门**：创建 terrain，在种类库选 entrance 预设，用选区工具画出门的格子；在 Collision 组的 PassEvent 里选择一个 passEvent。
2. **串起事件链**：在 event 下创建 passEvent「开门」；在 eventTrigger「警报」的事件列表里添加「开门」；把 camera 的「检测到敌人」绑定到「警报」。
3. **调整事件列表**：添加时菜单只列出尚未加入的 passEvent / signalEvent；可以移除、上移、下移；每次操作一个撤销步骤。
4. **信号**：创建 signalEvent，选择输出到哪个 noticeCli，填写文字。
5. **删除事件**：仍被门或 eventTrigger 引用时拒绝，状态栏、画布提示与 Output 显示是谁在引用它。
6. **打开旧项目**：本机旧项目已按 P10 删除；其他位置如果还有旧项目，项目管理页提示「仅支持 sim-project 格式版本 3」，不打开，需要重建。F5 首次运行在新目录创建示例项目。

## 实现与阶段

单阶段完成，完成后一次验收。

### 数据格式

新增 kind：

| kind | JSON | 规则 |
| --- | --- | --- |
| node_refs | `["passEvent", "signalEvent_2"]` | 有序数组，0–100 项，不重复；每项为稳定节点 id，目标必须存在且类型属于 targets；诊断定位到 `properties.<name>[i]` |

属性变化：

| 类型 | 属性 | kind / 范围 | 默认值 | sim | 分组 / 标签 |
| --- | --- | --- | --- | --- | --- |
| terrain | pass_event（新，位于 independent_occupy 之后） | node_ref → passEvent | 空 | true | Collision / PassEvent；requires=kind，切换种类时重置为空 |
| eventTrigger | events（新） | node_refs → passEvent、signalEvent | [] | true | 事件列表 |
| passEvent（新，parent=event） | name | string | passEvent | true | 名称 |
| signalEvent（新，parent=event） | name | string | signalEvent | true | 名称 |
| signalEvent | signal | node_ref → noticeCli | 空 | true | 输出到 |
| signalEvent | message | string | 测试信号 | true | 文字 |
| detection | parent 改为 semantic | — | — | — | 属性不变 |

固定节点新增 `{"id": "event", "type": "LogicLayer", "parent": "map"}`，位于 trigger 与 signal 之间；`event` 成为保留 id。entrance 类型删除；terrain 的 kind 选项增加 entrance_preset。

导出：terrain 在 kind 非空时多导出 pass_event；eventTrigger 导出 name、events；passEvent 导出 name；signalEvent 导出 name、signal、message；detection 的 parent 为 semantic。schema 的 node_version=3、export_version=2，含 node_refs kind 与新类型，无 entrance。

### 语义约定（写入 scene_format.md，编辑器不执行）

- 对象通过 destroy_event_trigger、detect_event_trigger 触发 eventTrigger；eventTrigger 按 events 顺序调用其中的事件。
- passEvent 执行时，所有 pass_event 指向它的 terrain 的 independent_occupy 变为 false，同层占位者可以通过。
- signalEvent 执行时把 message 发送到 signal 指向的节点；noticeCli 把文字输出到终端。signal 为空时不输出。

### 模块要点

- NodeTypes：新固定节点、新类型、terrain 与 eventTrigger 新属性、detection parent、删除 entrance、kind 选项。TerrainPresets 增加 entrance_preset，kind_attributes 默认值加入 pass_event。
- PropertySpec：node_refs 的解码、编码与检查；SceneTransaction / NodeCodec 对该 kind 的复制与默认值处理与 cells 一致。
- SceneRules：引用检查覆盖 node_refs 的每一项。SceneTransaction 中阶段 2 R2 的删除提示改写，目前按 `properties.<name>` 直接取单个引用，要支持 `properties.events[i]` 这类列表字段。
- 版本：NodeCodec、ProjectStorage、SceneExport 的版本常量与拒绝消息。
- UI：Inspector 为 node_refs 增加列表控件（添加菜单、移除、上移、下移），只发意图、不持有数据副本；TerrainPanel 的 .tscn 增加 entrance 卡片。树菜单、通用 Inspector、编解码、存储、导出、schema 按登记自动接入。
- WorkspacePreview 的默认项目目录改为 `user://workspace_preview_v3`。

## 验收标准

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1 | AGENTS.md 与 scene_format.md「格式演进」改为开发阶段规则：不兼容变更（改名、删除、改含义、收紧范围、改 parent、新增固定节点）只升版本号、旧版本文件明确拒绝、不写迁移或兼容代码、旧项目重建；新增属性补默认值的规则保留；laser 修复与旧 camera 冲突说明已删除 | 文档审查 |
| AC2 | sim-node 3、sim-project 3、sim-scene 2，schema 中 node_version=3、export_version=2；打开 v2 项目时项目管理页给出一条版本不受支持的消息且不打开；v2 节点文本报 VERSION；代码中没有迁移分支 | project_storage、node_codec、project_manager 用例；代码审查 |
| AC3 | event 分类节点位于 trigger 与 signal 之间，树中显示、无显隐按钮，右键只能创建 passEvent、signalEvent；对象 id 不能为 event（不区分大小写） | scene_model、scene_context |
| AC4 | detection 只能在 semantic 下创建，trigger 下只有 timer、eventTrigger；detection 随 semantic 一起隐藏；导出的 parent 为 semantic | scene_model、scene_context、scene_export、object_placement |
| AC5 | entrance 不再出现在登记、菜单、schema 和文档中；terrain 的 Collision 组显示 PassEvent（未加载种类时禁用），只能选 passEvent，切换种类时重置为空；种类库有 entrance 卡片，加载后数值与 wall 相同、颜色为棕色 | scene_model、node_codec、terrain_panel、terrain_inspector |
| AC6 | passEvent、signalEvent 的属性、默认值与 sim 符合本计划；signalEvent 的 signal 只能选 noticeCli，message 拒绝空白、换行和超长文字 | scene_model、node_codec、scene_export |
| AC7 | eventTrigger 的事件列表有序、不重复、最多 100 项、只接受 passEvent / signalEvent；越界、重复、类型错误或目标不存在时拒绝并定位到 `properties.events[i]` 及行号 | scene_model、node_codec |
| AC8 | Inspector 中事件列表可添加（菜单只列出可选且未加入的事件）、移除、上移、下移，每次一个撤销步骤；失败不改模型和历史 | editor_state；native UI 真实操作 |
| AC9 | 删除仍被门（pass_event）或事件列表引用的事件被拒绝，状态栏、画布提示和 Output 显示同一条指出引用者的消息 | object_placement 或新 UI 套件；editor_state |
| AC10 | 导出包含 terrain 的 pass_event（kind 非空时）、eventTrigger 的 events、passEvent 与 signalEvent 的全部模拟属性；scene_format.md 写明语义约定 | scene_export；文档审查 |
| AC11 | F5 开发预览使用 `user://workspace_preview_v3`；README、architecture、development、roadmap 与 fixture README 与实现一致 | workspace_preview 套件；文档审查与链接检查 |
| AC12 | 过时的 laser 兼容测试已删除，新增套件同步 verify.sh；含新类型的项目第二次保存字节稳定；`./tools/verify.sh --native` 全部通过 | 汇报附检查数和日志位置 |
| AC13 | 在 AC12 通过之后执行 P10 清理：列出的目录已删除，引擎数据未动；执行汇报列出删除前的目录清单与删除结果；随后运行一次 F5 开发预览，确认在 `user://workspace_preview_v3` 创建了 v3 项目 | 汇报中的目录清单；Claude Code 验收时复查用户数据目录 |

## 交接

- 交接前如需调整，PM 直接修改本文件；用户向 Codex 下达执行指令即为交接，交接后本文件冻结。
- 执行者：Codex；验收者：Claude Code；单阶段完成后一次验收。范围、格式契约或用户可见行为需要变化时，写明问题交回 PM。
- 验证要求：`./tools/verify.sh --native`，新增或删除测试同步 verify.sh，`git diff --check`。执行汇报逐项对应 AC 编号。
- 风险：
  - 版本升级后旧项目无法打开，本机的旧项目按 D8 / P10 删除。删除不可恢复，必须在全部验证通过后进行，且只删 P10 列出的目录。README 写明旧项目需要重建。
  - node_refs 是第一个多值引用，引用检查、删除提示改写、Inspector 引用控件都只处理过单值，需要逐处覆盖。
  - detection 改挂 semantic 后，隐藏 semantic 会一并隐藏 detection，属于预期的行为变化。
