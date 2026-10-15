# object-signals：物品、区域、定时器与信号列表

- 任务 ID：object-signals
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（用户 2026-10-15 确认全部范围，含 D1–D8 与默认处理 P1–P11）
- 依据：用户 2026-10-15 对话中的需求与四项选择，逐条记录在「需求与决策」；[event-layer 计划](008-event-layer-plan.md)的开发阶段格式规则与旧项目删除要求；[后续规划](../../roadmap.md#对象放置与专用属性)
- Git 基线：537cf1f491909ea023a8e7b742d3dd1e87424a20
- 下一接手者：用户向 Codex 下达执行指令后由 Codex 执行

## 需求与决策

### 用户已确认

| ID | 决策 |
| --- | --- |
| D1 | object 占单格，没有 IndependentOccupy，默认 Layer 2、Mask 为空；画布上显示为物品图标；像 camera 一样放置后才正式建立节点，画布工具只多出移动。属性栏有 destory、pickup、property：pickup 含 canBePicked（默认勾选）和「被捡起 eventTrigger」 |
| D2 | area 先做成和 detection 一样，但没有「检测到敌人 eventTrigger」；其他细节后续再加 |
| D3 | timer 不绘图，和 eventTrigger 一样有事件列表，列表上方多一个 tick 输入框，表示每过多少 tick 执行一次事件列表 |
| D4 | noticeCli 没有内容，场景里有这个节点就表示启用了向终端输出的功能；每个场景最多一个 |
| D5 | signalEvent 的单个输出目标改为信号列表，像 eventTrigger 的事件列表一样。不同种类的信号输出格式不同（noticeCli 是文字），行里按选中的目标种类显示对应的格式输入框；每行可以展开、收起 |
| D6 | property 栏是自定义属性列表：每行一个属性名加一个文本值，可以添加、删除、排序，原样导出给外部读取方 |
| D7 | 添加信号时点「+ 添加信号」从菜单选输出目标，新行默认展开并显示该目标的格式输入框；行里不会出现未选目标的状态 |
| D8 | 同一个 signalEvent 的信号列表可以多次引用同一个目标，每行是一条消息 |

### 默认处理（用户已随计划一并确认）

| ID | 处理 |
| --- | --- |
| P1 | object 的 Visibility 组与 camera 相同（Visible、不透明度、颜色）；Collision 组为 Layer、Mask、Priority。没有 IndependentOccupy 就不参与占位，可以放在墙、camera 或另一个 object 所在的格子 |
| P2 | 默认颜色：object 金色 [0.95, 0.75, 0.25]、不透明度 100%；area 绿色 [0.35, 0.8, 0.45]、不透明度 50%，与 detection 的橙色区分 |
| P3 | 「被捡起 eventTrigger」不随 canBePicked 禁用，与 destory 组中 canBeDestoryed 和「被摧毁 eventTrigger」的关系一致（requires 目前只支持文本属性） |
| P4 | 自定义属性最多 100 行。属性名不能为空，首尾不能有空白，单行，最多 64 个码位，同一列表内不能重名（区分大小写）；值为单行文字，最多 256 个码位，可以为空。值只有文本一种，不区分数字和布尔 |
| P5 | timer 的间隔默认 1 tick，范围 1–2147483647。语义约定为运行后第 interval、2×interval… 个 tick 依次执行事件列表 |
| P6 | 输出格式由信号类型在登记中声明，新增信号类型时只登记它自己的格式字段。noticeCli 的格式只有「文字」一项，沿用现有文字规则（单行、1–256 个码位），默认「测试信号」。信号列表可以为空，表示不输出 |
| P7 | 行的展开状态只属于 Inspector，不写入文件；选中节点时各行收起，新加的行展开；上移、下移时展开状态跟随该行。收起的行在标题后显示格式内容摘要（noticeCli 显示文字），不展开也能看出内容 |
| P8 | signalEvent 删除 signal、message 两个属性，并给 noticeCli 加数量上限，都是不兼容变更。按开发阶段规则升级为 sim-node 4、sim-project 4、sim-scene 3；升项目版本是为了让旧项目在打开时就被一条消息拒绝，而不是以损坏文本打开。object、area、timer 的新属性本身不需要升版本 |
| P9 | 沿用 event-layer 的要求，版本升级完成后删除本机旧项目。这是执行时的一次性清理，不做成编辑器功能，编辑器仍不会自动删除项目。范围限于 Godot 用户数据目录 `~/Library/Application Support/Godot/app_userdata/sim-front/` 下的 `workspace_preview_v3`，以及届时如果存在的测试残留临时目录；不动 `logs`、`shader_cache`、`vulkan`、`objectdb_snapshots` 等引擎数据。其他位置的项目不在范围内 |
| P10 | 画布标记在 CellMarkers 登记中声明形状（camera、物品、默认圆形加文字），绘制和放置预览按形状选择，不再比较标签文字是否等于 "camera"。这同时处理 object-placement 阶段 3 验收单的非阻塞说明 2 |
| P11 | 删除仍被信号列表引用的 noticeCli、仍被 timer 事件列表引用的事件时拒绝，沿用 object-placement 阶段 2 R2 的具名提示 |

## 范围与行为

### 做

- object 的完整属性、单格放置、移动、物品图标和自定义属性列表。
- area 的选区与属性。
- timer 的间隔和事件列表。
- noticeCli 的数量上限。
- signalEvent 改为信号列表，信号类型登记自己的输出格式。
- 两种新 kind 及其 Inspector 列表控件。
- 版本升级、F5 预览目录更换；全部验证通过后按 P9 删除本机旧项目。
- 把新增的语义约定和格式写进 scene_format.md。

### 不做

- 任何执行语义：编辑器不运行定时器、拾取、事件或信号。
- character 的属性和放置；area 除选区外的其他细节。
- noticeCli 以外的信号类型、文字以外的输出格式、文字模板。
- 自定义属性的数值、布尔等类型；物品种类库或按种类区分的图标。
- 迁移或读取旧版本文件。

### 用户流程

1. **放置物品**：右键 staticEntity 创建 object，进入待创建状态，点击一个格子后创建并选中，一个撤销步骤；Esc、切换节点或地图取消。画布工具栏只有选择和移动；画布上显示物品图标，选择工具点击图标可以选中它。
2. **物品属性**：Inspector 依次显示 Visibility、Collision、destory、pickup、property 组。在 property 组点「+ 添加属性」加一行，修改属性名和值，上移、下移、删除，每次操作一个撤销步骤；重名或空属性名被拒绝，输入框恢复原值。
3. **区域**：右键 semantic 创建 area，用六种选区工具绘制格子，和 detection 一样。
4. **定时器**：右键 trigger 创建 timer，在「间隔」里填 tick 数，在下面的事件列表里添加 passEvent / signalEvent。
5. **信号**：右键 signal 创建 noticeCli；已有一个时菜单项置灰并提示原因。在 signalEvent 的信号列表点「+ 添加信号」，从菜单选 noticeCli，新行展开并显示「文字」输入框；行可以收起，收起后标题显示文字摘要。
6. **删除**：noticeCli 仍被信号列表引用、事件仍被 timer 引用时拒绝删除，状态栏、画布提示和 Output 显示是谁在引用它。
7. **打开旧项目**：本机旧项目已按 P9 删除；其他位置如果还有旧项目，项目管理页提示「仅支持 sim-project 格式版本 4。」，不打开，需要重建。F5 首次运行在新目录创建示例项目。

## 实现与阶段

单阶段完成，完成后一次验收。

### 新增 kind

| kind | JSON | 规则 |
| --- | --- | --- |
| key_values | `[{"key": "type", "value": "medkit"}]` | 有序数组，0–100 项；每项恰好包含 key、value；key、value 按 P4 校验；诊断定位到 `properties.<name>[i].key` / `.value` |
| signal_list | `[{"target": "noticeCli", "payload": {"message": "测试信号"}}]` | 有序数组，0–100 项；每项恰好包含 target、payload；target 为非空节点 id，必须指向存在且类型属于 targets 的节点，允许重复；payload 的字段恰好是目标类型登记的输出格式字段，每个字段按其 PropertySpec 校验；诊断定位到 `properties.<name>[i].target`、`.payload`、`.payload.<字段>` |

signal_list 的 payload 校验取决于目标节点的类型，所以分两处做：PropertySpec 只检查结构（数组、每项字段、target 格式、payload 是对象），payload 字段与目标类型的对应关系在 SceneRules 中检查。为了不在解码时查目标类型，输出格式字段只允许 JSON 值与运行时值相同的 kind，目前只有 string。

### 属性变化

object（新属性全部追加，name、visible 保留）：

| 属性 | kind / 范围 | 默认值 | sim | 分组 / 标签 |
| --- | --- | --- | --- | --- |
| name | string | object | true | 名称 |
| position | cell | [0, 0]，放置时写入点击的格子 | true | 位置 |
| visible | bool | true | false | Visibility / Visible |
| opacity | float 0–1 | 1.0 | false | Visibility / 不透明度 |
| color | color | [0.95, 0.75, 0.25] | false | Visibility / 颜色 |
| collision_layer | bitmask32 | 2（Layer 2） | true | Collision / Layer |
| collision_mask | bitmask32 | 0 | true | Collision / Mask |
| priority | float ≥ 0 | 1.0 | true | Collision / Priority |
| can_be_destroyed | bool | false | true | destory / canBeDestoryed |
| destroy_timecost | int 0–2147483647 | 5 | true | destory / Timecost（tick） |
| destroy_event_trigger | node_ref → eventTrigger | 空 | true | destory / 被摧毁 eventTrigger |
| can_be_picked | bool | true | true | pickup / canBePicked |
| pickup_event_trigger | node_ref → eventTrigger | 空 | true | pickup / 被捡起 eventTrigger |
| custom_properties | key_values | [] | true | property / 自定义属性 |

area（与 detection 相同，去掉 detect_event_trigger）：

| 属性 | kind / 范围 | 默认值 | sim | 分组 / 标签 |
| --- | --- | --- | --- | --- |
| name | string | area | true | 名称 |
| visible | bool | true | false | Visibility / Visible |
| cells | cells | [] | true | 选中单元格 |
| opacity | float 0–1 | 0.5 | false | Visibility / 不透明度 |
| color | color | [0.35, 0.8, 0.45] | false | Visibility / 颜色 |
| collision_mask | bitmask32 | 0 | true | Collision / Mask |
| priority | float ≥ 0 | 1.0 | true | Collision / Priority |

timer：

| 属性 | kind / 范围 | 默认值 | sim | 标签 |
| --- | --- | --- | --- | --- |
| name | string | timer | true | 名称 |
| interval | int 1–2147483647 | 1 | true | 间隔（tick） |
| events | node_refs → passEvent、signalEvent | [] | true | 事件列表（规则同 eventTrigger.events） |

signalEvent：删除 signal、message，改为

| 属性 | kind / 范围 | 默认值 | sim | 标签 |
| --- | --- | --- | --- | --- |
| name | string | signalEvent | true | 名称 |
| signals | signal_list → 登记了输出格式的 signal 层类型（当前只有 noticeCli） | [] | true | 信号列表 |

noticeCli：属性仍只有 name。类型登记增加两项：每个场景最多 1 个；输出格式为 `message`（string，默认「测试信号」，标签「文字」）。

### 导出与 schema

- object 导出 name、position、collision_layer、collision_mask、priority、can_be_destroyed、destroy_timecost、destroy_event_trigger、can_be_picked、pickup_event_trigger、custom_properties。
- area 导出 name、cells、collision_mask、priority。
- timer 导出 name、interval、events。
- signalEvent 导出 name、signals。
- 占位检查范围不变，仍只包括有 independent_occupy 的 terrain 与 camera；object 不参与。
- schema：node_version=4、export_version=3，包含 key_values、signal_list 两种 kind。类型条目增加 `max_count`（noticeCli 为 1）和 `signal_payload`（noticeCli 的输出格式字段，写法同 properties）。

### 语义约定（写入 scene_format.md，编辑器不执行）

- object 被捡起时（can_be_picked 为 true）触发 pickup_event_trigger。
- timer 按 P5 每 interval 个 tick 依次执行 events。
- signalEvent 执行时按 signals 顺序把每条 payload 发送到 target；noticeCli 把 message 输出到终端。场景中存在 noticeCli 即表示启用终端输出。
- custom_properties 只携带数据，含义由外部读取方约定。

### 模块要点

- NodeTypes：object、area、timer、signalEvent 的属性；noticeCli 的数量上限与输出格式登记。公共的显示 / 碰撞 / 摧毁定义要能去掉 independent_occupy；timer 与 eventTrigger 共用事件列表定义，area 与 detection 共用选区定义。
- PropertySpec：两种新 kind 的解码、编码、检查；SceneNode.freeze、SceneTransaction 和 NodeCodec 对这两种容器的冻结、深复制和默认值处理与 cell_frames 一致。
- SceneRules：signal_list 的目标引用与 payload 检查；按类型登记检查数量上限。SceneTransaction 的删除提示改写要支持 `properties.signals[i].target` 这种字段。
- 画布：CellMarkers 登记 object 的 position 标记并按 P10 声明形状；MapScene 画物品图标（使用节点颜色和不透明度，选中时高亮）；PlacementTool 预览使用登记的形状。CellRenderers 登记 area。放置、移动、点选和工具栏按 cell / cells 目标自动接入。
- Inspector：为 key_values、signal_list 各加一个列表控件和静态行模板，映射进 InspectorPropertyRow。控件只发出整份候选数组，不持有数据副本；行内文字按回车或失焦提交，切换节点、应用或保存前提交正在编辑的文字，与普通文字属性一致；非法输入经 input_rejected 拒绝并恢复显示。目标对象改名后信号行的标签刷新。
- 树菜单：类型达到数量上限时，创建菜单项置灰并在提示中说明原因。
- 版本：NodeCodec、ProjectStorage、SceneExport 的版本常量与拒绝消息；WorkspacePreview 的默认项目目录改为 `user://workspace_preview_v4`。

## 验收标准

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1 | sim-node 4、sim-project 4、sim-scene 3，schema 中 node_version=4、export_version=3；打开 v3 项目时项目管理页给出一条版本不受支持的消息且不打开；v3 节点文本报 VERSION；没有迁移分支；F5 预览使用 `user://workspace_preview_v4` | project_storage、node_codec、project_manager、workspace_preview；代码审查 |
| AC2 | object 的属性、顺序、默认值、分组、标签和 sim 与本计划一致，没有 independent_occupy；与 wall、camera、其他 object 同格时没有占位冲突 | scene_model、node_codec、scene_export |
| AC3 | object 从树创建后进入待创建状态，点击格子创建并选中，一个撤销步骤，Esc 与切换取消；工具栏只有选择和移动，移动一个撤销步骤；画布画出物品图标（自身颜色与不透明度，选中高亮），隐藏时不画且移动禁用；选择工具点击图标选中 object；放置预览显示物品图标；camera 的绘制不变，代码中不再比较标签文字 | object_placement / camera_placement 或新套件；native 像素与真实输入检查 |
| AC4 | custom_properties 按本计划的 key_values 规则校验，越界、缺字段、多字段、空属性名、首尾空白、换行、超长、重名均被拒绝并定位到 `properties.custom_properties[i].key` / `.value` 及行号 | scene_model、node_codec |
| AC5 | Inspector 中自定义属性可以添加（生成不重名的属性名）、修改属性名、修改值、删除、上移、下移，每次一个撤销步骤；非法输入不改变模型和历史，输入框恢复原值 | editor_state；native UI 真实操作 |
| AC6 | area 的属性与本计划一致，选中后可用六种选区工具，不参与占位；缩小网格时在同一事务内裁剪 area 的格子 | scene_model、scene_export、object_placement |
| AC7 | timer 的 interval 拒绝 0、负数、非整数和超范围值；events 的规则与 eventTrigger 相同；Inspector 中间隔显示在事件列表上方 | scene_model、node_codec；native UI |
| AC8 | 已有 noticeCli 时，signal 的创建菜单项置灰并提示原因；任何途径出现第二个 noticeCli 都被拒绝并给出诊断；schema 中 noticeCli 的 max_count 为 1 | scene_model、scene_context、scene_export |
| AC9 | signalEvent 只有 name、signals；signals 按本计划的 signal_list 规则校验：目标不存在、类型不对、缺字段、多字段、payload 字段不符合目标类型、文字为空白 / 换行 / 超长时拒绝，并定位到 `properties.signals[i].target` / `.payload` / `.payload.message` 及行号；同一目标可以出现多次 | scene_model、node_codec |
| AC10 | Inspector 信号列表：「+ 添加信号」的菜单列出全部 noticeCli（包括已加入的），没有目标或已满 100 行时按钮禁用；新行展开并显示「文字」；行可展开、收起，收起时标题显示文字摘要；修改文字、上移、下移、删除各一个撤销步骤，展开状态随行移动且不写入文件；非法文字被拒绝且不改变模型；noticeCli 改名后行标签刷新 | editor_state；native UI 真实操作 |
| AC11 | 删除仍被信号列表引用的 noticeCli、仍被 timer 事件列表引用的事件时拒绝，状态栏、画布提示和 Output 显示「不能删除「X」：对象「Y」仍引用它。」 | editor_state 与 UI 套件 |
| AC12 | 导出包含本计划列出的新字段；schema 包含新 kind、max_count 和 signal_payload；scene_format.md 写明新格式、语义约定和导出清单；README、architecture、development、roadmap 与 fixture README 与实现一致 | scene_export；文档审查与链接检查 |
| AC13 | 新增套件同步 verify.sh 的 headless 与 native；编解码、存储、导出的回归数据包含非默认的 object（含自定义属性）、area、timer 和信号列表；第二次保存字节稳定；`./tools/verify.sh --native` 全部通过 | 汇报附检查数和日志位置 |
| AC14 | 在 AC13 通过之后执行 P9 清理：列出的目录已删除，引擎数据未动；执行汇报列出删除前的目录清单与删除结果；随后运行一次 F5 开发预览，确认在 `user://workspace_preview_v4` 创建了 v4 项目 | 汇报中的目录清单；Claude Code 验收时复查用户数据目录 |

## 交接

- 用户已确认本计划的全部范围。交接前如需调整，PM 直接修改本文件；用户向 Codex 下达执行指令即为交接，交接后本文件冻结。
- 执行者：Codex；验收者：Claude Code；单阶段完成后一次验收。范围、格式契约或用户可见行为需要变化时，写明问题交回 PM。
- 验证要求：`./tools/verify.sh --native`，新增或删除测试同步 verify.sh，`git diff --check`。执行汇报逐项对应 AC 编号。
- 风险：
  - signal_list 是第一个校验依赖其他节点类型的属性：结构检查和 payload 检查分在 PropertySpec 与 SceneRules 两处，删除提示改写也要识别 `.target` 字段，需要逐处覆盖。
  - 两个新列表控件的行内都有文字输入，提交、失焦、重新绑定和拒绝后恢复显示的时序容易出错，需要用真实输入验证。
  - P10 改动 camera 的绘制路径，camera 的 native 像素检查必须继续通过。
  - 版本升级后旧项目无法打开，本机旧项目按 P9 删除。删除不可恢复，必须在全部验证通过后进行，且只删 P9 范围内的目录。README 写明旧项目需要重建。
