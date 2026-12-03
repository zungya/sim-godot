# 开发与验证

[返回项目首页](../README.md) · [架构](architecture.md) · [场景格式](scene_format.md) · [后续规划](roadmap.md)

这份文档写给修改编辑器、仿真内核或 pysim 的开发者：从哪里改、扩展时要动哪些地方、改完怎样验证。模块划分和状态归属见[架构](architecture.md)；必须遵守的开发约定以 [AGENTS.md](../AGENTS.md) 为准。

建议先读静态场景（`.tscn`），再从 EditorContext 和各 controller 找公开的操作入口。需求讨论、实现和审查的分工与记录方式见 [sim-front-workflow](../.agents/skills/sim-front-workflow/SKILL.md)，各任务的记录在[代理交接索引](agent/README.md)。

Windows / macOS 导出预设、Mac 打包脚本、程序旁的 pysim 和 Windows 待验证清单见[打包与平台说明](packaging.md)。

## 启动与修改入口

- **正式入口：** 用 Godot 4.7 打开 project.godot 按 F5，或运行 `godot --path .`，都从 `editor/application.tscn` 进入项目管理页。
- **开发预览：** 打开 `tests/scenes/workspace_preview.tscn` 按 F6（运行当前场景），或运行 `godot --path . res://tests/scenes/workspace_preview.tscn`。它通过公开接口创建开发地图，项目在 `user://workspace_preview_v10`，已有清单时读取已有项目。仓库里的 fixture 只提供图片，见[开发底图](../tests/fixtures/workspace/README.md)；自动测试使用临时目录。

| 修改内容 | 入口 |
| --- | --- |
| 项目导航与未保存决定 | [application.gd/.tscn](../editor/application.tscn) |
| 静态组装、对话框、动作注册与视图信号 | [workspace.gd/.tscn](../editor/workspace.tscn) |
| 上下文、会话、草稿、历史与诊断 | [state/](../editor/state/editor_context.gd) |
| 节点登记、属性表示与语义约束 | [node_types.gd](../editor/core/scene/node_types.gd)、[property_spec.gd](../editor/core/scene/property_spec.gd)、[scene_rules.gd](../editor/core/scene/scene_rules.gd) |
| 严格文本与导出 | [node_codec.gd](../editor/core/scene/node_codec.gd)、[scene_export.gd](../editor/core/scene/scene_export.gd) |
| 打开、保存、资产与外部修改 | [project_controller.gd](../editor/controllers/project_controller.gd)、[project_storage.gd](../editor/core/project/project_storage.gd)、[project_paths.gd](../editor/core/project/project_paths.gd) |
| Script 绑定与操作 | [script_controller.gd](../editor/controllers/script_controller.gd)、[node_script_panel.tscn](../editor/ui/scene/node_script_panel.tscn) |
| 树、Inspector、日志 / 校验、工具栏 | [panels/](../editor/ui/panels/inspector_panel.gd) 与相邻场景 |
| 中心模式、地图页签与 BottomDock | [viewport_workspace.tscn](../editor/ui/workspace/viewport_workspace.tscn)、[dock_tabs.gd](../editor/ui/components/dock_tabs.gd) |
| 属性控件 | [inspector_property_row.tscn](../editor/ui/components/inspector_property_row.tscn)、属性分组、RGB 与掩码控件 |
| 画布输入 / 渲染 / 工具 | [map_view.gd](../editor/ui/canvas/map_view.gd)、[map_scene.gd](../editor/ui/canvas/map_scene.gd)、[canvas_tools.gd](../editor/ui/canvas/tools/canvas_tools.gd) |
| 格子目标、范围 / 形状、占位与轮廓 | [cell_target.gd](../editor/core/cells/cell_target.gd)、[cell_shapes.gd](../editor/core/cells/cell_shapes.gd)、[cell_occupancy.gd](../editor/core/cells/cell_occupancy.gd)、[cell_geometry.gd](../editor/core/cells/cell_geometry.gd) |
| 地形预设与格子绘制登记 | [terrain_presets.gd](../editor/core/terrain/terrain_presets.gd)、[cell_renderers.gd](../editor/ui/canvas/cell_renderers.gd) |
| 底图 / 校准与窗口控制 | [new_map_dialog.tscn](../editor/ui/workspace/new_map_dialog.tscn)、[grid_init_window.tscn](../editor/ui/workspace/grid_init_window.tscn)、[grid_calibration.gd](../editor/core/map/grid_calibration.gd)、[window_controller.gd](../editor/ui/window_controller.gd) |
| 本机设置分类、设置项与窗口 | [local_settings.gd](../editor/core/settings/local_settings.gd)、[setting_spec.gd](../editor/core/settings/setting_spec.gd)、[settings_window.tscn](../editor/ui/settings/settings_window.tscn) |
| 监控面板的启动 / 停止与「运行」接入面板 | [gateway_controller.gd](../editor/controllers/gateway_controller.gd)、[child_process.gd](../editor/core/process/child_process.gd)、[simulation_link.gd](../editor/core/sim/simulation_link.gd) |
| 面板中间件（会话状态机、转发、记录与网页） | [hub.py](../pysim/src/pysim/gateway/hub.py)、[server.py](../pysim/src/pysim/gateway/server.py)、[recording.py](../pysim/src/pysim/gateway/recording.py)、[static/](../pysim/src/pysim/gateway/static/index.html) |
| 开发预览参数、底图、主题与图标 | [workspace_preview.tscn](../tests/scenes/workspace_preview.tscn)、[editor_theme.tres](../editor/ui/editor_theme.tres)、[editor_style.gd](../editor/ui/editor_style.gd)、ui/icons/ |

## 扩展节点类型与属性

### 新增对象类型

在 NodeTypes.ITEM_TYPES 中加一条登记，写明唯一的 parent 和完整的属性列表；同一文件里有名称、显隐等辅助函数可用。例如增加一种静态可视对象：

```gdscript
&"door": {"parent": "staticEntity", "properties": _named(&"door")}
```

这只是写法示例，目前没有 door 类型：门由 terrain 的 entrance_preset 加上规则的 open / close 动作表达。

登记之后，树的创建菜单、通用 Inspector、文本、保存、导出和 schema 会自动接入，不要在多个面板里复制类型分支。对象需要的跨节点规则加到 SceneRules；只有需要专用的绘制或操作时，才添加 MapScene 绘制或 CanvasTool。

### 新增属性

在类型的属性列表里加入 PropertySpec，设置运行时默认值、kind、范围、sim，以及需要的 targets / requires：

- 模拟用的属性设 sim=true，只影响编辑器显示的设 false。
- requires 指向另一个字符串属性；该值为空时，Inspector 禁用这个属性、导出时省略，节点文本仍完整保留。
- label、group、suffix、option_labels 和 editor 控制通用 Inspector 的显示。
- readonly 只在创建、读取或修复时确定，正常的文本编辑不能修改。

### 属性的 kind

- 已有的 kind 直接用 PropertySpec 编解码；只有新增 kind 时才扩展 property_spec.gd 与 inspector_property_row.gd/.tscn。
- cell 用两个整数文本框，在表单边界严格解析，不截断小数、不夹取越界值，另一个分量取当前模型的值。
- cell_frames 严格校验帧对象的字段、帧数、整数 tick 与 cells，并冻结数组及各层字典。
- 地形加载时需要预设的属性，同时加入 TerrainPresets.kind_attributes。
- logic_rows 按登记表校验类别、字段与参数，SceneRules 检查具体的引用和通道 payload，诊断保留 `[i].参数` 形式的路径。
- 嵌套的数组和字典深度冻结；候选和默认值复制后再用，互不影响。
- 范围规则放 PropertySpec，节点和跨节点规则放 SceneRules；工具的增量查询复用核心规则，不要在 UI 里重写同一个校验。

### 格子目标与画布工具

- 格子选区通过 context.cell_target() 派生 CellTarget（节点 id + 属性名 + 可选帧索引），用 SceneOps.edit_cell_target 提交。
- CanvasTools 按目标 kind 登记可用工具，不复制节点类型名单。新增的 cells / cell / cell_frames 属性自动接入目标派生和范围检查；缩小网格时裁剪 cells 及各帧，越界的 cell 拒绝整个事务。
- 可占位的节点由 collision_layer / independent_occupy 登记及其 requires 条件识别；工具与 SceneRules 使用 CellOccupancy 的同一个位交集查询，诊断代码为 OCCUPANCY_OVERLAP。
- 需要显示格子集合的类型在 CellRenderers 登记属性和提示，复用 MapScene 的填充、高亮和轮廓；CellShapes 与 CellGeometry 不依赖地形。几何按「节点 id + 属性名 + 帧索引」缓存，只在格子变化时重建。
- terrain / detection 使用 cells 目标，工具 id 为 terrain_*；jump 用 cell 目标提供移动工具，并在 CellMarkers 登记 S / E。
- 含 cell 属性的类型由树发起 context.begin_placement，PlacementTool 接管画布，所有点确定后由 context.place_cell 通过 SceneOps.place_node 一次提交。待创建状态只在 context，预览只在工具里，不能提前创建节点。
- camera 未选帧时提供选择和移动，单点移动接受任意目标格；选中帧后 context.cell_target 指向 detection_action 的该帧，六种选区工具照常可用。帧目标不参与占位，SceneOps.set_target_cells 以完整属性候选提交。帧选择只保存在 session.selected_frame，不进入模型、草稿或导出。
- Inspector 用静态的 CellFramesEditor / cell_frame_row 编辑检测帧：tick 严格解析，按住加减连续更新、松开时结束这一步撤销；删除选中帧时清除选择，排序时跟随，切换节点或地图时清除。

### 规则分类与旧格式

- Rule 固定分类位于 Semantic 与 Signal 之间，不绘制，也没有显隐开关。规则的三个列表可以在 Inspector 的登记行编辑器或 Script 里编辑，运行中执行时机、条件和动作。
- 旧格式在解析边界明确拒绝，项目管理页显示 PROJECT_VERSION 并停留在管理页；不会自动清理旧项目。

### 文档与版本

- 同步更新 scene_format.md 及相关的使用说明；新增或删除测试时同步 verify.sh。
- 格式演进遵循[节点与导出的版本规则](scene_format.md#格式演进)：新增属性在读取磁盘时补默认值并报 warning，草稿缺失仍拒绝；未知字段拒绝。开发阶段的不兼容变更（包括 parent 和固定结构的变化）增加对应版本，旧版本拒绝、旧项目重建，不写迁移或兼容分支。

## 事务、连续输入与动作

**提交修改：**

- 面板读 context.selected_node()，通过 context.edit 或 edit_in 提交意图；SceneOps 组合通用操作。
- 只有事务候选可写：不直接修改 SceneNode.props，也不在控件里维护模型副本。失败时重新绑定有效模型；没有变化不产生历史。种类切换与网格缩小都可撤销。

**连续输入：**

- 连续的数值或滑条操作传 merge_key，操作结束时这一步撤销就此完成，之后的修改另起一步。
- 提交正在输入的字段时，只处理正在编辑的那个输入；不要因为隐藏、重新绑定或同帧保存，把未编辑字段的显示值写回模型。
- vec2 的另一分量取模型原值；数值的显示精度不能降低未编辑数据的精度。
- 列表中的文本在回车、失焦、切换节点或地图、应用或保存前提交；被拒绝后重新绑定模型以恢复输入。移除行之前先断开提交回调。信号的展开状态只属于 Inspector，排序时跟随该行，不写入文件。

**动作与快捷键：**

- 新操作在 Workspace 注册为 EditorActions，应用导航动作由 Application 注册；设置作用域（global / canvas / script）、enabled、checked、text_safe 和 Shortcut。
- 菜单、工具栏和 Script 按钮触发同一个 id；菜单的 metadata/actions 存映射，只显示快捷键，不参与分派。
- 表单文本保留本地撤销，模态窗口阻断动作；画布手势由 MapView 交给工具处理。

**模块之间：**

- 跨模块只调用公共接口。面板 bind(context)，监听 document_edited 等信号，按 changed_ids / structural 刷新；不要用集中刷新来弥补状态副本。
- 日志、短提示和诊断定位通过 context 信号与 reveal。

**专用属性的约定：**

- 对外通道 signalFormatOut 在节点的 fields 声明有序字段；signal_payload 登记为 fields:key_values，并指定 keys_from=fields；signal 动作的 target 从通道登记自动获取。
- 数量限制登记在 max_count，SceneRules 验证并同步创建菜单的禁用原因，schema 输出格式元数据。
- logic_rows、payload 与字段列表都深度冻结、复制隔离，并保留完整的嵌套诊断路径。
- CellMarkers 的 shape 登记同时服务绘制和放置预览，不要按标签文字分支。新增有方向的标记时在 CellMarkers 声明 shape，并提供默认的或节点的 facing；人形图标与待创建预览使用同一份登记。
- action_list 限定在 PropertySpec.ACTION_NAMES 之内，编码和解码都规范为固定顺序；事务的 set_value 也会规范化并复制行，冻结和默认值按复合 kind 处理。
- 新增整数参数使用 editor=integer 和明确的范围；表单经 StrictJson / PropertySpec 解析，拒绝提示包含 spec.label。整数与枚举不夹取，也不静默替换。
- 同类型属性的唯一值设 PropertySpec.unique=true，SceneRules 对所有冲突节点报 UNIQUE_VALUE；目前只有 character.action_priority，范围 1–10。新建时由事务按范围取最小的空闲值，界面上的交换用 SceneOps.set_unique_value 在一个事务里修改两个节点。Inspector 的选项根据文档刷新使用者，应用文本时不交换。

## 角色视野

- [CharacterVision](../editor/core/cells/character_vision.gd) 的 compute 是纯数值计算。编辑器的包装接口只读有效模型：cells(document, id) 组合遮挡格与 compute(size, origin, facing, distance, angle, awareness, blocked)；line_visible 使用整数穿格与旁格检查。不要用填充、显隐、相机或 UI 路径判断遮挡。规则见[视野计算](scene_format.md#视野计算)。
- 修改算法时要覆盖：距离和角度的边界、全向、贴身感知、墙后、关门、对角闭缝与单角擦过、端点对称和地图边缘。
- MapScene.vision_cells 是派生缓存的公共只读入口：比较网格、角色相关字段与实际遮挡集合，只在输入变化时重算格集合和轮廓。测试用返回字典的身份检查复用，用真实的画布输入和像素检查重绘；不使用生产计数器，也不访问私有缓存。颜色、不透明度、阵营、控制参数和平移缩放都不触发视野重算。
- 视野不登记为 CellTarget，不允许笔划修改，也不保存到 session.view。

## 行为树寻路缓存

- BehaviorRuntime 为每个角色持有一个 BehaviorNavigation。已知阻挡格集合按原地差量更新，只有内容真正变化才增加版本号：global 用每个地形的移除差量和逐格覆盖计数处理重叠，local / map 只更新可见格。
- 每次决策调用 update(position, version, occupants)；占位按格集合比较，集合的顺序或身份变化不会让路线失效。不要重新构造 Navigation、复制整张地图，或用「先清空再填充」制造版本变化。
- 导航从目标反向续算 BFS，最多缓存 16 个目标，每个目标分「含占位」和「仅地形」两张表。沿剩余步数递减的邻格按 up / down / left / right 选第一步，只允许角色列出的移动方向。已知地图版本或占位格变化时清空缓存；目标格被占时仍允许抵达；起点在障碍格上时走正向搜索。flee 使用独立的反向多源 BFS。
- 运行视野的整图障碍集合另按碰撞层缓存，在地形格实际被破坏、打开或成功关闭时统一失效；普通的角色移动只刷新该角色的视野。

**测试与测量：**

- 默认 headless 的 `navigation` 套件与 pysim 的 `test_navigation.py` 各用固定 seed 对比一份冻结的参考实现，包括 10 万次寻路、1 万次逃跑，以及缓存续算、目标上限、障碍和占位变化。端到端的 `behavior_navigation` 场景覆盖散布全图的巡逻点、守卫互挡、定时开关门、追击和逃跑。
- 性能测量要在空闲的机器上顺序运行，不能与 verify.sh 并行：

```sh
# 可选保存完整分析结果；路径必须为绝对路径，计时不含快照写盘。
godot --headless --path . -s res://tools/measure_analysis_dynamic.gd -- benchmark large low --snapshot=/absolute/path/result.json
# 使用同一份冻结导出测内核，先预热 10 tick，再测 300 tick。
godot --headless --path . -s res://tools/measure_navigation_kernel.gd -- /absolute/path/result.json.simscene.json 300 /absolute/path/godot-events.json
uv run --project pysim --locked python tools/measure_navigation_kernel.py --root /absolute/path/sim-front --scene /absolute/path/result.json.simscene.json --output /absolute/path/python-events.json
```

- `tools/capture_navigation_reference.py` 用真实的对拍驱动（对拍：同一输入分别运行 Godot 与 Python 内核，逐字节比较输出），复用 `--fixtures` 里已生成的项目（避免重建 UUID），在 `--root` 指定的 checkout 中把两种运行器的完整输出流保存到 `--output`。改动后加 `--reference` 指定基线输出目录，逐字节比较。
- 测量工具记录 revision，分析工具还记录相关源码的哈希。在未提交的工作区上测量时，要核对测的就是最终提交的代码。

## 文件、恢复与布局

**保存：**

- ProjectController 在保存前提交输入、应用各场景的草稿，失败时显示 Output；ProjectStorage 复用未变的文件，并原子提交清单。
- 资产在创建地图时导入，源文件只读；外部指纹变化时不能覆盖。导出应用当前文档的草稿，不更新 disk_texts 或保存点。旧文件和未使用的资产没有自动清理策略。

**分析设置：** 每张地图的分析输入由 AnalysisSettings 做结构校验和规范化，随 v10 清单保存；旧版本按版本拒绝，不迁移。

- risk_cost 默认 10，范围 (0, 100000]，允许小数。
- ProjectController 把它装进独立的 AnalysisState，并记录 saved_analysis；DocumentSession 把输入的差异计入 dirty，设置不进撤销历史。
- 缺少 analysis 时用默认值且不标记修改；结构非法时只回退该图，经 analysis:<uid> 通道在 Validation 报告警告；几何和引用留到分析时检查。
- 重新读取不复用内存状态，干净的外部重载从磁盘恢复；有未保存的设置时只报告冲突。分析设置的修改不写节点文件；没有变化的保存保留清单的字节与 revision。

**草稿与恢复：**

- 正常草稿与模型同时变化时保留冲突，关联的草稿一次应用；带草稿的节点不能被移除。
- 损坏的文档只保留整场景原文，联合解码修复，失败时不建立替代模型。
- 关闭和退出按保存 / 放弃 / 取消处理，保存失败不继续关闭。
- DiagnosticStore 与活动日志分离；warning 显示但不标红、不阻止保存。

### 三种中心模式

编辑器顶部有 2D、Script、Analyse 三种模式，由 EditorActions 的 `mode.canvas`、`mode.script`、`mode.analyse` 三个动作切换，按钮的高亮和可用性跟随 ViewportWorkspace。画布（CanvasWorkspace）和节点文本面板（NodeScriptPanel）始终存在，切换只改变显示，不会重建。

- **2D 与 Analyse 共用一个画布和 canvas 视图作用域。** Analyse 是只读的：编辑动作一律禁用（按 `edits_scene` 标记），写模型的操作也会被 `context.can_edit` 拦下，画布上只有分析工具能点选。
- **切换时的界面状态：**
  - 进入 Analyse，左侧切到时间链、右侧切到分析页，退出后恢复原来的页签；
  - 进入 Script，取消正在进行的画布手势并屏蔽画布输入，离开时释放文本框焦点。
- **不受模式影响的部分：**
  - 隐藏的画布照常 process、跟随窗口大小变化；
  - 底部面板（BottomDock）保留高度、折叠状态和当前页签；
  - 切换地图时恢复该地图上次的视图（session.view）。
- **自动回到 2D 的情况：**
  - Analyse 需要一张有效、可编辑的地图，地图失效或开始运行时回到 2D；
  - 删除最后一张地图或关闭项目时，也回到 2D 并清空 Script。

### 维护 .tscn

- 自动换行的 Label 要设一个正的最小宽度；带 tooltip 的控件要能接收鼠标；ScrollContainer 只保留一个直接的 Control 子节点；ButtonGroup 使用 resource_local_to_scene。
- 移动资源时保留 uid 并更新 res:// 引用；删除脚本时一起删除 uid 文件。

## 验证

```sh
./tools/verify.sh
./tools/verify.sh scene_model editor_state
./tools/verify.sh --native scene_export_ui
./tools/verify.sh --native
./tools/verify.sh --native --display
```

**环境：** 完整验证需要 Godot、uv 和 Node.js，缺少任一项直接失败。Node.js 用于网页 JSON 格式化与搜索的测试；单独运行 pytest 时缺少 Node.js 可以跳过这部分，并显示原因。

| 环境变量 | 作用 |
| --- | --- |
| SIM_FRONT_GODOT | Godot 可执行文件的路径；默认查 PATH 中的 godot 和 macOS 的安装位置 |
| SIM_FRONT_NODE | Node.js 的绝对路径，设置后不再查 PATH |
| SIM_FRONT_JOBS | headless 套件的并行数 |
| SIM_FRONT_TIMEOUT | 单个 Godot 套件最后的超时保险，默认 120 秒 |
| SIM_FRONT_PYSIM_TIMEOUT | Python 测试与对拍的超时，默认 600 秒 |

```sh
SIM_FRONT_GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./tools/verify.sh
```

**运行方式：**

- 先导入资源，再并行运行 headless 套件。局部开发时指定套件，一项工作完成时运行全套。
- 改界面或输入时加 `--native`；改窗口控制或显示设置时再加 `--display`，需要桌面环境。原生测试会激活 Godot 窗口并移动鼠标，macOS 上用系统 AppKit 激活当前测试进程；运行前确认屏幕没有锁定。
- VerifySuite 的断言失败或脚本 / 运行错误会立即结束该套件；「无进展」和 runner 超时是额外的保险。runner 跑完其他独立套件后返回非零；导入失败立即停止。即使 Godot 的退出码为零，日志里出现 SCRIPT ERROR / ERROR 也算失败。
- 日志在 `.godot/verification/`，同名日志会被覆盖。

**写测试：**

- VerifySuite 创建并清理临时项目，UIFixture 使用真实输入和公开 API；不访问跨模块的私有成员，不向 fixture 保存数据，不自动输出截图。
- 循环中先汇总失败项再断言，保留能发现问题的代表值和边界值。
- 数据变更要验证：完整的属性往返、第二次保存字节不变、失败后节点身份和历史不变、范围与引用、补默认值，以及未知 / 缺失字段的拒绝。UI 改动覆盖真实输入和需要的布局。已有检查通过后，只为新增的变化或未解决的问题补跑。

| 套件 | 主要内容 |
| --- | --- |
| strict_json / scene_model / node_codec | 严格解析、登记与规则、冻结、事务、节点文本往返 / 拒绝 |
| project_storage | IO、路径、资产、复用、指纹、失败保留、损坏原文 |
| editor_state | 会话、保存点、undo / redo、合并、草稿 / 冲突、引用与选择回退 |
| scene_export / scene_export_ui | sim / requires、浮点往返、schema、CLI 与原生导出流程 |
| project / project_manager / workspace_preview | 资源加载 / 编译、打包、目录、项目导航与开发入口 |
| portability | 源码与导出版本定位 pysim（Windows 为 exe 旁，macOS 为 .app 旁，含带空格的路径）、各平台停止面板的命令、默认目录的回退顺序、各平台的 uv 提示及中文条目；只在本机核对选择逻辑，不执行 Windows 命令 |
| grid_calibration / grid_window_layout / display / map_tabs | 校准、窗口布局 / 模式、地图与视图保持 |
| scene_layers / scene_context / terrain_panel | 真实树操作、显隐、右键、种类与条件页签 |
| character_vision / character_vision_ui | 核心视野规则、独立几何对照 / 射线对称、100×100 全向性能、缓存复用、地形 / 移动的真实输入、原生填充 / 轮廓 / 显隐 / Script 与地图生命周期 |
| character | 角色放置 / 占位 / 取消、人形与朝向像素、严格整数、Action 菜单 / 编辑 / 撤销、唯一 Priority 交换与上限、大小窗口 |
| object_signals | object 放置 / 重叠 / 移动 / 像素、area 六种工具、键值的真实列表输入 / 撤销 / 展开、切换与保存提交、数量上限与删除提示 |
| camera_placement / logic_rules / logic_rules_ui | camera 检测帧 / 像素、规则行 / Script 同步、开关门、具名删除拒绝 |
| logic_editor_ui / logic_templates_ui | 登记参数、连续输入与拒绝恢复、排序 / 折叠、通道字段、模板 / 反向引用 / 转到、快速新建的原子撤销、运行锁和大小窗口 |
| object_placement | detection 真实选区 / 显隐、jump 菜单放置 / 移动 / 点选 / 取消、cell 表单拒绝、共享的对象删除动作 |
| terrain_editing / terrain_shapes / terrain_inspector / terrain_occupancy | 笔划、取消、占位、属性、数值精度与边界 |
| node_document_ui / scene_documents / document_edgecases / editor_actions_ui / workspace_slice | 中心模式、文本 / Inspector 同步、诊断、保存关闭、损坏修复与动作计数 |
| analysis_thread / analysis_thread_ui | 线程与按步的完整字节相同、启动失败与界面解锁、快照隔离、请求取消 / 重启、关闭与实际退出进程 |
| analysis_ui | 风险代价的真实输入与拒绝恢复、即时换算、结果合并说明、分析页的静态 / 动态表单、线程进度与全部取消时机、预演缓存、主分析与自定义路线的隔离、原生路径 / 动态 PD / CDP / 等待像素、草稿拒绝、每图状态、保存 / 重载后的动态取消、大小窗口 |
| analyse_mode_ui | 三种模式的真实点击、常驻画布与 BottomDock、动作作用域、焦点释放、生命周期回退、模型与导出快照 |
| analysis_timeline_ui | 只读动作与真实手势、两侧页签与常驻状态、关键时刻 / 合并等待 / 逐步显示、结果行同步、滑块与前后导航、独立内核轨迹对照、门 / 守卫 / 破坏与原生路线像素、大小窗口 |
| analysis_settings | 清单缺少设置时的默认值、固定字段 / 类型 / 范围与逐图诊断、语义延后、全部输入往返、节点 / 导出隔离、二次保存字节稳定、失败与指纹冲突 |
| analysis_settings_ui | 全部输入的修改标记且不进历史、真实保存 / 关闭重开 / 重新读取、关闭与退出提示、外部分析设置的重载 / 冲突、写盘失败保留、Validation 与失效规则 |
| analysis_dynamic | 动态登记、事务副本 / 预演缓存、真实内核事件 / 偏差与修正、破墙回访、规模降级、100 张随机图的独立回放及 100 张准确预演小图的穷举 |
| analysis | 静态规则登记与扩展、参数诊断、通行 / 破坏 / 跳跃、事件与 PD / PI / CDP、自定义路线、无 jump / 有 jump 各 100 张小图的独立动作穷举与 120 张随机图的真实内核回放 |
| headless / basemap_loader | 比例计算、图标、图片内容识别与解码 |
| settings_ui / gateway_launcher_ui | 设置窗口三个入口、登记生成分类、即时保存与拒绝原因、运行锁定、本机存储；监控面板按钮 / 菜单、「运行」自动启动面板与接入、各类失败与拒绝、停止 / 关闭项目 / 退出、真实 uv 面板与示例客户端 |

**静态分析的正确性测试：** 局部验证用 `./tools/verify.sh analysis`。

- 夹具只创建内存中的场景。测试专用的 AnalysisOracle 不调用生产代码的动作图、搜索或路径执行，独立建立「格子、朝向、已破坏对象集合」的全部可达动作状态：没有 jump 时枚举全部真实动作；有 jump 时，破坏完成后强制立即进入被破开的格。
- 它对照四种目标的最优值，以及同风险时的最早到达时间；另在各 100 张可达地图上用多种风险代价验证折中的最优值，并核对其余三类不受风险代价影响。
- 真实内核回放独立读取实际位置、剩余地形格与破坏事件，核对动作完成时间和每次 PD 的来源与时刻；定点用例覆盖破开后跳入、转向、多个破坏目标，以及事件顺序相反的同风险路线。
- 固定的随机种子保证用例可复现；还覆盖 PD 为 0 / 1、Quota 1–5、初始朝向和跳跃。
- 扩展分析规则只需添加可信模块并在 AnalysisRules.MODULES 登记；测试与核心保持分离，不向场景格式或 Python 仿真写入分析属性。

## 命令行与开发工具

- [导出 / schema 工具](scene_format.md#schema-与工具)读取已保存的项目、获取登记结构；项目与输出使用绝对路径，加 --no-header 后输出可供机器读取。
- [dump_tree.gd](../tools/dump_tree.gd) 默认只读开发预览的静态场景树，可用 `--scene` 指定其他场景：

  ```sh
  godot --headless --path . -s res://tools/dump_tree.gd -- --scene=res://editor/workspace.tscn
  ```

- 需要人工截图时用 [shot_scene.gd](../tools/shot_scene.gd)，要求桌面渲染；生成的文件放在 `.godot/`，不要当作自动测试的输出：

  ```sh
  mkdir -p .godot/previews
  godot --path . -s res://tools/shot_scene.gd -- --startup --output=res://.godot/previews/workspace.png
  ```

  `--startup` 明确加载开发预览，不跟随项目的主场景；`--app` 加载正式的项目管理页。其他可选参数：`--project=绝对路径`、`--new-map-dialog`、`--create-dialog`、`--image=绝对路径`、`--measure=x1,y1,x2,y2`、`--real-length=米`、`--cell-length=米`、`--image-offset=x,y`、`--commit-grid`、`--size=宽x高`、`--focus`。这些是人工工具的参数，图像路径和测量坐标由调用者提供；不要往仓库的示例项目里保存测试数据。

## 仿真开发与验证

### 行为树

- 行为树数据、观测等级与确定性执行规则见[行为树](behavior_tree.md)。
- behavior_tree / route 在 PropertySpec 边界校验、规范编码与复制，SceneNode 递归冻结容器；SceneRules 负责网格检查和 REQUIRED_REFERENCE。
- root / route 分别由 BehaviorTreeEditor / RouteEditor 编辑：控件只绑定冻结的模型和选择路径，提交时构造候选，交给 InspectorPanel 的 EditorContext.edit_in；Script 编辑照常可用。
- BehaviorRuntime / BehaviorNavigation 属于 core，只接收角色观测、自身的静态输入和获准使用的初始地形。内核在请求阶段先评估同一时刻的全部行为树，再统一提交意图。每个角色的状态和事件游标独立，reset 时重建；不要在宿主里重复实现行为树。
- SimulationPanel 经 Simulation.behavior_state 读取复制出的类型路径与记忆，再用 BehaviorTreePresentation 呈现中文，不读取其他模块的私有成员。
- 新增菜单和表单的布局放在相邻的 .tscn；菜单的类型分组与英文名称在 UI 层的 BehaviorTreePresentation，核心的 PARAMETERS 仍是节点字段的唯一登记。
- 路线工具在 CanvasTools 注册，复用共享的动作分派，拖动只在 release 时提交一次；MapScene.route_entries 同时服务绘制与命中，不向模型写入预览。

局部验证 `./tools/verify.sh --native behavior_tree_ui route_ui behavior_format_ui behavior_runtime`，完成后运行全套 native 验证。

| 套件 | 覆盖 |
| --- | --- |
| behavior_format、behavior_format_ui | 嵌套结构与行号、限制、冻结、默认值、必选引用、网格拒绝，以及 Script 与下拉控件 |
| sim_observation | 三档观测等级、当前地形格的顺序、blocked、全局等级下的携带与移除，以及 world.state 不变 |
| behavior_runtime | 节点语义、复位、地图知识与寻路；另有两项检查锁定往返巡逻的有限扫描，以及根节点再评估时不重复记录敌人 |
| behavior_simulation | 内核时序、权限、重置，以及两种协议宿主下的确定性 |
| behavior_ui | 真实 TCP 与控件、native 像素：自动移动、暂停、重置及数据隔离 |
| behavior_tree_ui | 真实的分组菜单、树选择、参数与模板：结构编辑、单步撤销、拒绝恢复、大小窗口与运行只读 |
| route_ui | 真实的添加 / 拖动 / Esc、Script 下隐藏输入、列表修改 / 排序 / 清空、网格与数量拒绝、保存重开、显隐、运行查看，以及原生的编号 / 连线 / 循环闭合像素 |

### 版本测试

当前版本：节点 9、项目 10、导出 8、协议 5；单独运行的开发预览使用 `user://workspace_preview_v10`。版本拒绝测试覆盖节点 8、10、9.0、字符串 9 和 null，以及项目 9、11、10.0、字符串 10 和 null；通用的未知字段测试保留，不为已删除的旧字段或类型保留证明用例。

### 运行内核与控制器

- **只应用当前地图的草稿：** 运行和导出只应用当前地图的草稿；其他地图即使有非法文本或 SOURCE_CONFLICT，也不得被应用、清除，或阻止当前地图运行。保存项目时仍应用所有场景的草稿。simulation_ui 覆盖当前草稿合法 / 非法、其他地图混有合法 / 非法 / 冲突的草稿，并核对运行前后它们的模型、历史、诊断、修改标记与磁盘都不变。
- **内核入口：** [Simulation](../editor/core/sim/simulation.gd) 只接收 SceneExport.encode 的结果，不把 SceneDocument 传进运行内核。
- **时间：** Quota 固定为 1–5；每 tick 60 单位，能精确表示一个 tick 内最多 10 个间隔不均匀的行动时刻，调度直接跳到下一个时刻。
- **提交与事件：** 提交动作只记录意图、目标与耗时，完成后再请求；同一批决策不会因为提交的先后而看到不同的世界。事件按角色保存，last_action 保留最后一个动作的结果，carried 保留稳定的物品 id。共享的几何与占位规则见 CharacterVision.compute、CellOccupancy.occupancy_bits / shared_bits。
- **推进顺序：** 整数时刻的 camera 切帧与检测 → every 规则 → 按 Priority 逐个完成动作并检测 → 发出全部请求。分数时刻完成的动作同样检测。检测源按文档顺序、角色按 Priority，规则动作立即执行。
- **日志：** drain_logs → EditorContext.log_message → OutputPanel；初始化时也要排出日志，不能丢掉 tick 0 的进入事件。
- **控制器：** SimulationPanel 的动作请求信号由 Workspace 连到 SimulationController；GatewayController 的启动 / 拒绝通过 setup 注入的 Callable 调用，面板不引用控制器。EditorContext 的 project_changing / active_document_changing 在状态切换前通知 Workspace，由它先调用控制器停止运行。
- **职责划分：** 运行的生命周期和每帧驱动在 SimulationController，编辑锁仍由 EditorContext.can_edit 判断；节奏与暂停在 SimulationSession；界面使用静态的 SimulationPanel / InspectorDock，不把运行副本存进文档或历史。
- **新增编辑入口必须检查 can_edit：** 动作的 enabled 和实际控件都要禁用。保存和导出在运行中仍可用，不能把运行中的位置当作编辑初始值写出。

局部验证 `./tools/verify.sh --native simulation simulation_ui simulation_phase_2 simulation_phase_2_ui`，完成后运行全套 `./tools/verify.sh --native`。

| 套件 | 覆盖 |
| --- | --- |
| simulation | 精确时间线、同时结算、延迟生效、占位、转向、事件隔离、确定性与视野 |
| simulation_ui | 真实按钮 / 菜单、页签和表单：等待、暂停恢复、编辑锁、保存导出、地图切换、关闭、大小窗口、原生像素与实时节奏 |
| simulation_phase_2 | 多帧循环、初始与分数时刻的进入 / 离开、同阵营与被移除的检测源、规则与定时的顺序、目标争抢、单格摧毁、跳跃与视野失效 |
| simulation_phase_2_ui | 真实按钮和 Output：物品名称与最后动作、分数 tick 的日志、保存导出与结束恢复；native 下检查未选 camera 的帧、单格移除和开门的像素 |

### 协议、链路与命令行运行器

- 外部接口见 [sim_protocol.md](sim_protocol.md)。SimulationObservation 只做投影，不持有游标；SimulationProtocol 持有每个角色和世界的请求游标，批量动作先完整校验再提交。
- 事件的 kind、reason、actor / source / target 都使用稳定的代码和 id；signal 的通道名称和字段值只进入世界事件。输入 JSON 在 StrictJson 边界校验，不能从中文日志反向解析程序字段。
- SimulationLink 主动连接面板的仿真端口，非阻塞地轮询，缓存分片和部分写入；先发 hello，第一行只当作 link 接入结果解析，被接受之后才处理 v5 消息。编辑器与命令行都不监听任何端口。

**命令行的等待策略：**

- 每轮 poll 返回是否收到数据；协议推进后 send 立即尝试非阻塞发送，没写完的部分留在队列里，由后续轮询重试。收到 actions 的同一轮就发出下一个 request。
- 没收到数据时，等待 20 µs 加上连续空闲时长的 1/14，最长 2 ms；收到输入或成功写出数据（包括部分写入）后重新计时。输出没排空时始终只等 20 µs；等待接入或动作时逐渐退避。
- 每个引擎帧最多执行 128 轮空闲轮询，读到输入就返回；等待动作时不重复调用无事可做的 advance / send。
- 这些等待策略不影响消息、协议状态机和编辑器每秒 4 tick 的节奏。自动测试只验证同轮送达和空闲状态，不用吞吐或耗时做断言；吞吐和空闲 CPU 需要单独测量。

**编辑器宿主：**

- 编辑器的 SimulationSession 同时等待 directInput 与 formatInput，外部请求只含 formatInput；不要在编辑器里调用协议的不限速 advance。
- 每帧先轮询链路、处理 reset，再按墙钟推进内核并调用 request_due；每个决策时刻只发一次 request。
- 面板「开始」之前不推进。链路在被接受前失败时拒绝运行，被接受后断开时结束运行并说明原因，不续跑、不重发。
- 暂停时拒绝外部的 actions 并保留请求；reset 开始新回合并解除暂停。
- 结束时先发完 ended 再断开；SimulationController 在清除运行会话后继续轮询待关闭的链路。
- 仿真端口来自本机设置的 run.sim_port；EditorContext.simulation_port 是下一次运行要连接的端口。

**测试夹具：**

- SimulationPanelFixture 扮演面板：监听空闲端口，接受仿真进程接入、读取 hello、回复 link 行，再以客户端身份收发。
- UIFixture 默认把 settings 换成临时文件，把监控面板的启动和浏览器换成替身；测试直接把 simulation_port 设为 SimulationPanelFixture 的端口，不能改用户配置或项目。
- 临时项目由 VerifySuite 夹具清理；新增套件要登记到 verify.sh。Python 示例客户端不在 verify 里运行，改动它时需手工运行。

局部验证 `./tools/verify.sh sim_observation sim_protocol sim_runner` 和 `./tools/verify.sh --native sim_interface_ui marker_layout`，完成后运行全套 `./tools/verify.sh --native`。

| 套件 | 覆盖 |
| --- | --- |
| sim_observation | 可见对象、初始与变化的地形、事件过滤与失败原因 |
| sim_protocol | 经内部链路的完整回合、所有错误、原子批次、独立的 elapsed 与游标、消息逐字节确定；以及无人监听、busy、接受前收到 v5 行、接受后断开四种链路结果 |
| sim_runner | 启动真实子进程：参数与项目错误、无法连接和 busy 时 stdout 为空的非零退出、被接受后才打印就绪行、只连出不监听（用 lsof 检查）、非外部角色等待、close 与链路关闭后以 0 退出且项目不变 |
| sim_interface_ui | 真实的 Run 菜单、设置窗口、动作按钮和扮演面板的夹具：仿真端口的保存与运行锁定、接入前后的状态文字、面板开始前不推进、混合提交的两种顺序、暂停、重置、end / close / 编辑器结束、面板 busy 时拒绝运行、链路中途断开时结束运行、地图切换与项目关闭后项目不变；另验证纯外部角色仍按每秒 4 tick 推进 |
| marker_layout | 一至六个图标、类型与文档顺序、各角的真实点选与自身高亮、native 像素、同格 S / E 的精确拖动、放置 / 移动预览，以及运行中拾取后的重排 |

### 图标布局与朝向

- 图标的中心、尺寸、命中区域和选择高亮来自 CellMarkerLayout，MapScene.marker_entries 在同一入口合并预览并保留原文档顺序。
- 选择和拖动 jump 端点时要点击布局后的图标区域；测试用 UIFixture.marker_point 取得真实输入坐标，不能依赖格中心或绘制的覆盖次序。布局不写入模型、导出或视图快照。
- 角色朝向三角在选中圆环之后绘制，沿 facing 方向带深色描边；人形的轮廓、颜色与透明度不变。尺寸随图标半径缩放，并受格宽限制。
- `./tools/verify.sh --native character_indicator character marker_layout` 检查默认 17 像素格宽时四个方向的尺寸、选中高亮、格内和同格角落的边界、放置预览和运行中的朝向。自动测试只读像素；人工截图放在 .godot/。

## 交互规则开发与验证

- 规则登记在 core/sim/rules/InteractionRules。新增一种规则：添加一个 InteractionRule 子模块并登记，提供 id、名称、map_settings、ACTIONS 和需要的固定钩子。
- 地图设置用 PropertySpec.rule 标明归属，公共选择器与 schema 自动接入；未选中规则的设置照常保存，导出只取当前规则。
- 规则只调用可信的 Simulation 公共接口，不读取其他模块的私有成员，不从用户路径加载脚本。钩子参数不直接依赖 Simulation 类，以免 NodeTypes 构造登记时形成类初始化的循环。
- 内核在动作后与时刻末各提供一个钩子；规则通过 available_actions 统一提供动作，行为树与协议不复制规则的动作名单。
- 用 eliminate 执行共同的出局流程：capture 立即检测，fps 在批量完成后统一检测。record_rule_event 复制有序字段供 world.events 和日志使用，角色事件仍只含 action / enter / exit。
- 停止和 reset 不把规则状态写回文档。编辑器自动结束前先 flush 日志并发送终局事件，服务端发完后再断开。

局部验证 `./tools/verify.sh --native interaction_rules interaction_protocol interaction_rules_ui interaction_rules_phase_2_ui sim_protocol sim_runner`，完成后运行全套 `--native`。

| 套件 | 覆盖 |
| --- | --- |
| interaction_rules | 双方发起、阻挡和 jump 时的抓捕；同刻攻击与时刻末出局；最近与锁定的目标；掉落、重拾、摧毁与检测退出 |
| interaction_protocol | health 字段顺序、终局游标与可选 state、observe 错误、reset、TCP 与逐字节确定 |
| interaction_rules_ui | 真实地图表单、严格拒绝与隐藏分组、attack 按钮、原生消失像素、Output 与自动结束，核对编辑状态不受影响 |
| interaction_rules_phase_2_ui | 共享只读 attack；修改 Map、切换规则和撤销时实时同步；标准动作保存隔离；所选与待输入角色的 health；击倒 / 抓捕原因；重开与外部 reset；大小窗口与原生 health 文本像素 |
| scene_model / node_codec / project_storage / scene_export | 夹具含所选与未选规则的非默认值：缺省 warning、往返、第二次保存稳定，以及只导出选中的规则 |
| sim_runner | 启动真实 CLI，运行 Python v5 示例的自然出局、reset 与 close 回合 |

## Python 仿真开发与验证

**何时必须同步 pysim：** 新功能如果影响导出 / schema、调度、动作、占位、视野、检测、事件、定时规则、行为树、规则、观测或协议，必须在同一任务里修改 pysim 与测试，并扩展对拍；纯编辑器改动在计划中注明不涉及。pysim 已支持行为树的全部 17 种节点和 none / capture / fps 规则；可选的 rl 模块提供权限内的张量与批量环境，影响策略输入时同时更新通道、特征、掩码与 torch_tests。

**运行测试：**

- 先 `uv sync --project pysim --locked`；`uv run --project pysim --locked pytest` 运行 Python 测试；`./tools/verify.sh pysim` 要求真实的 Godot 对拍，默认全量验证也包含它。
- 缺少 uv 或 Node.js 时明确失败。单独运行 pytest 时，没有 Godot 才允许跳过对拍，没有 Node.js 才允许跳过网页格式化 / 搜索测试。
- 可选测试：`uv run --project pysim --extra torch --locked pytest pysim/torch_tests`，本机覆盖 CPU / MPS；训练和基准命令、完整的张量布局见 [Python 仿真](python_sim.md#pytorch-适配与批量环境)。根目录的 pytest.ini 和 pysim 的配置让默认 pytest 只收集核心 tests，verify.sh 也显式选择核心目录，没装 torch 不影响日常验证。

**对拍的规模：**

- PYSIM_PARITY_CASES 默认 120，不能更小；另有 35 份规则 / 调度的定点场景、独立的钥匙开门场景和 115 条行为树轨迹。SIM_FRONT_PYSIM_TIMEOUT 默认 600 秒，适应扩大后的耗时。
- 随机场景改变实体数量、位置、地形与帧，三种规则轮换，保证每份都有行为树角色；完整测试检查覆盖统计，防止场景退化为只换参数。
- 生成器通过事务校验并写入真实项目；差异和复现用的项目留在 .godot/pysim-parity/failures/。

**协议登记与编码：**

- 协议客户端类型、错误码与 ended 原因由 pysim.protocol 登记，fps 的自动动作用 FpsRule.ACTION；Godot 的 SimulationProtocol 登记错误码与 ended 原因，构造器在调试构建中断言登记值。对拍生成器导出 protocol-registry.json，测试直接比较 Schema 与两端的登记。文档里 JSON 示例的提取由测试辅助模块 protocol_contract 共用，不扫描协议源码。
- StrictJson.stringify 保留 Godot 的字典和浮点格式，并修复非标准控制字符的写出；NodeCodec、SceneExport、ProjectStorage 清单和 SimulationProtocol 共用它。Python 编码走标准库 json 的快速路径，非整数浮点仍用 Grisu2 匹配 Godot 的写法；修改编码必须扩展两侧的对照。公开接口、NUL 的解码行为、模块与版本对应见 [Python 仿真](python_sim.md)。

## 面板中间件开发与验证

`pysim.gateway` 分三层：

- **[hub.py](../pysim/src/pysim/gateway/hub.py)：** 不依赖网络的会话状态机。记录接入、开始、回合、待回复的 request 与模式，决定每行是转发、未转发还是吸收，计算控制按钮的可用性、人工表单和状态。hub 使用共享的 v5 客户端行解码与字段检查。
- **[server.py](../pysim/src/pysim/gateway/server.py)：** 用 asyncio 监听仿真端口与外部程序端口，执行 hub 的决定，管理面板启动的 pysim 子进程和临时副本；HTTP 在独立线程中，只把请求提交给事件循环。
- **[recording.py](../pysim/src/pysim/gateway/recording.py)：** 记录 v2 的 Journal 与 Projection。

**转发规则：**

- 预检结合有序的发送与接收推断回合和待回复的请求，只有能证明内核会拒绝时才在该行记录；回复一律由内核给出。
- 手动转发从当前会话的记录中取原始字节，服务端核对请求标记与确认。
- 外部程序一次读到的多行合并为一次写入转给内核，保持内核「先全部接收、再推进一次」的节奏。
- 拒绝多余的仿真进程或外部程序时，先写 busy 行，再读完对方已发的数据后关闭，避免连接被重置。
- 关闭面板时先取消连接任务，再等待监听关闭。

**记录与推送：**

- Journal 的独立线程从非阻塞队列接收数据，完成投影和 JSONL 写入；慢浏览器、慢解析或写盘都不会让 TCP 等待。
- 发布游标与记录在同一把锁内更新，写盘未完成时不发布空游标。时间线裁剪后另外保留当前展示所需的真实源记录，下载回放仍能还原相同的观测、动作与事件。
- 路由所需的 JSON 只解析一次，同一个解析结果交给 Journal 投影；回放也走同一个投影。当前待回复的 request 移出时间线后仍可选中并转发。
- 端口更新时先绑定新端口再替换监听；设置文件在独立线程中原子写入。格式、内存窗口与 64 MiB 的导入限制见[记录文件](python_sim.md#记录文件)。
- `Journal.changes` 按游标只复制涉及的会话，按记录窗口保留删除标记。每个 SSE 订阅的 `StreamUpdates` 与它持有的快照比较：标量按字段替换，观测按角色更新，动作 / 事件 / 信号行以 drop + append 更新有界的尾部，并删除已裁剪的会话；新订阅和游标缺口时重建会话。面板状态有变化时随推送附上；状态变化总伴随新记录，所以不需要额外唤醒。搜索文本由摘要、JSON、来源、转发状态和会话 id 原样拼成。
- 事件流先以 100 ms 的短窗口聚合，再用 Journal.wait 返回的发布游标计算新增条数：不足 16 条立即发送；突发时由 monitor_delay 等到距上次发送约 1 秒；空闲足够久则立即发送。HTTP 按记录分块编码，按 64 KiB 缓冲输出，协商了 gzip 时逐块压缩、每帧 flush。
- 页面只渲染当前页签，时间线显示最近 2,000 条匹配行；状态区、控制按钮和人工表单只显示 Python 给出的状态，表单在 request 变化时才重建，保留未提交的选择。离线打开的原文件保留为 File，下载时不经服务端回传或重新编码。

**测试：** 局部运行 `uv run --project pysim --locked pytest pysim/tests/test_gateway.py pysim/tests/test_gateway_updates.py pysim/tests/test_gateway_signals.py pysim/tests/test_link.py pysim/tests/test_gateway_parity.py`；内部链路的对拍在 test_parity.py。

| 测试 | 覆盖 |
| --- | --- |
| test_gateway | **纯 hub 单测：** 路由表、重复 start 的吸收、控制可用性、人工表单的校验与内核拒绝后重开。**手动驱动的链路：** 单仿真 / 单外部程序；hello 来自仿真，外部程序先连时等仿真接入后才发；人工模式只记录；外部模式双向转发与批量 / 分片；切换模式后只转发之后的输出；外部程序断开后仿真继续等待；仿真结束后先转发再关闭外部程序。**真实 `pysim connect`：** 面板控制与人工提交、记录 v2 的来源与转发状态、导出与回放、v1 记录被拒绝、网页启动 pysim 的校验 / 拒绝 / 退出与临时副本清理；真实内核下人工转外部程序的闭环、原始字节与窗口外的请求、过期确认、端口重绑 / 保存 / 重启和设置文件的诊断。**其他：** 页面、Origin 检查、已移除的 `/api/source` 不可访问，以及命令行参数、就绪行和端口占用时的用途说明 |
| test_link | `pysim connect` 的接入顺序、批量与分片、busy / 无法识别 / 接入前断开、没有面板和文件错误 |
| test_gateway_updates | 稀疏推送与突发合批、增量会话、有界尾部、删除与游标重置、快照所有权、压缩 / 普通事件流与重连、离线 API 以及关闭时的事件流 |
| test_gateway_signals | 事件循环不支持 add_signal_handler 时（模拟 Windows），面板改用 signal.signal 响应 SIGINT / SIGTERM：输出就绪行、正常停止、释放端口并恢复原来的处理器；启动失败时移除已注册的处理器 |
| test_gateway_parity | 外部程序模式下分别接入两种仿真进程，各 20 个随机和 35 个定点会话中外部程序收到的字节与 Session 一致；逐条核对预检标注对应真实的内核错误、被接受的消息没有标注；并覆盖多余连接被拒和仓库示例客户端。结果在 `.godot/pysim-gateway-parity/summary.json`，不与内核对拍的计数混在一起 |

- 机器相关的打开、点击和吞吐计时放在单独的测量脚本里，默认测试不设机器时延门槛。
- 发布包可用 `uv build --project pysim`，确认 wheel / sdist 包含全部三个页面资源。

## 本机设置与监控面板启动

**设置登记：** [LocalSettings](../editor/core/settings/local_settings.gd) 的 CATEGORIES 是本机设置的唯一登记：每个分类有固定英文标签和有序的 [SettingSpec](../editor/core/settings/setting_spec.gd)，设置项声明 key、kind、默认值、标签、说明和 locked_while_running。

- 新增分类或设置项只改登记；需要新 kind 时扩展 SettingSpec 的 parse / check 与 [settings_row.tscn](../editor/ui/settings/settings_row.tscn) 的控件映射。
- 现有 kind：port（1–65535 的整数，StrictJson 解析）和 program（绝对路径，`--version` 的输出须以登记的程序名开头，超时 5 秒）。

**设置文件** `user://settings.cfg`：分类即 ConfigFile 的分节。

- load_file 在文件边界只查类型与范围，无效或未登记的项逐条报告并保留默认值。
- write 只改一项：读入原文件后保存；原文件读不出时拒绝写入，不覆盖。
- EditorContext 持有 settings：set_setting 先查 setting_lock（运行中锁定登记了 locked_while_running 的项），再写文件并发出 settings_changed；load_settings 的报告进入 Output。
- 表单输入的边界是 SettingSpec.parse；窗口和行不复制设置值，被拒绝后从 settings 恢复显示。

**设置窗口：** [SettingsWindow](../editor/ui/settings/settings_window.gd) 由 Application 静态持有，绑定 workspace.context。Project 菜单、Mod+, 和项目管理页的按钮触发 app.settings；Run 菜单「运行设置…」和监控面板的 uv 提示经 Workspace.settings_requested 打开指定分类。窗口不是模态的，回车、失焦、关闭窗口或选定文件即保存；运行开始或结束时，各行按 simulation_changed 刷新锁定状态。

**监控面板进程：** [GatewayController](../editor/controllers/gateway_controller.gd) 管理一个 uv 子进程，状态为 IDLE / STARTING / READY / STOPPING。

- 传 `--sim-port <仿真端口> --language <当前编辑器语言>`；测试另用 listen_port / panel_port 指向空闲端口，config_path 指向临时设置文件。
- uv 使用 `--no-dev --locked`；RuntimePaths 定位源码的 `res://pysim` 或导出程序旁的 pysim（macOS 在 .app 旁）。包结构见[打包与平台说明](packaging.md)。
- 启动前用 uv 设置项的 check_program 复查路径，失败时报告并请求打开「运行」分类。
- 就绪行在文本边界用 StrictJson 校验：type=ready、与所传一致的整数 sim_port、整数 port，以及以 `http://127.0.0.1:` 开头的 panel；不符则停止进程。
- run_simulation 编排「运行」：会话的链路被拒绝时，面板空闲就启动，正在启动就等待，就绪后重试一次接入；面板启动失败、uv 未设置或重试仍被拒绝时，经 refuse_simulation 拒绝运行。会话已经结束（取消、切换地图、关闭项目）时不再重试。
- 编辑器启动的面板仍在另一个仿真端口上时，拒绝原因传给 start_simulation，由注入的 SimulationController 在应用草稿、导出之后按 SimulationSession.uses_panel 判断：只拒绝 formatInput 运行，不建会话、不发起连接；没有 formatInput 的地图照常在本地运行。
- 每帧非阻塞读取 stdout / stderr，stderr 只保留末尾 8 KiB，用来说明退出原因。
- 停止用 [ChildProcess](../editor/core/process/child_process.gd).terminate：macOS / Linux 发送 SIGTERM，由 uv 转给 Python；Windows 用 `taskkill /PID … /T /F` 结束整个进程树，强制 kill 也走这条分支。Windows asyncio 不支持 add_signal_handler 时，pysim.gateway 用 signal.signal 注册中断，再交回事件循环；退出时移除 / 恢复处理器。Windows 实际运行留待迁移验证。
- Workspace 在关闭项目时 stop；控制器离开场景树（退出编辑器）时发出停止并最多等待 3 秒。节点的 process_mode 为 ALWAYS，在项目管理页也能收尾。
- spawn 和 open_url 是可替换的 Callable；UI 测试用 FakeChildProcess 和记录 URL 的替身，不弹出浏览器。

局部验证 `./tools/verify.sh --native settings_ui gateway_launcher_ui sim_interface_ui`：

| 套件 | 覆盖 |
| --- | --- |
| settings_ui | 用真实的菜单、快捷键、项目管理页按钮、输入框和文件选择器验证：同一个窗口；登记新分类即出现；端口与 uv 路径的即时保存、各类拒绝原因与恢复原值；运行锁定；本机存储与重开；无效文件的报告；真实的 user://settings.cfg 不被测试改动 |
| gateway_launcher_ui | **用替身：** 启动命令、就绪后打开浏览器、只打开不重复启动、各类失败、意外退出、浏览器失败、停止中状态、仿真端口修改提示与关闭项目时停止；「运行」被拒时自动启动面板、就绪后接入并只打开一次浏览器，面板已运行时直接接入；端口不一致时没有 formatInput 的地图仍在本地运行、formatInput 地图被拒绝；启动失败和未设置 uv 时拒绝；启动途中的等待与取消。**用真实 uv** 在空闲端口启动面板：「运行」自动启动并接入，编辑器自身不监听端口；经面板 API 开始、人工回答与结束；切到外部程序模式后，仓库示例客户端（`--editor`，只改端口）跑完一回合；停止并释放应用（与退出相同的离开场景树）后，核对没有残留的进程和端口 |

## 规则与信号开发

**新增时机 / 条件 / 动作：**

- 在 editor/core/logic/types/ 添加可信的 LogicType 子模块，声明 id、category、固定英文 label、parameters（PropertySpec），实现 matches / accepts / execute 中对应的钩子，再登记到 LogicTypes.MODULES。
- 需要从实体快速创建时声明 template_label，模板来源从 when / actions 引用参数的 targets 推导；枚举的固定英文选项写在参数的 option_labels。
- 引用参数声明 targets、required，开关门的目标再声明 loaded；信号 payload 的字段由目标类型登记。
- PropertySpec.logic_rows、SceneRules 与 schema.logic 共用参数声明，类型名单不另写在 UI 或序列化分支里。
- 新时机在 Simulation 对应的公共流程里分派，明确它与动作、出局、掉落、检测和 every 的先后。会引发新时机的动作，需另外规定连锁顺序与上限；当前版本没有规则连锁。
- 同步 pysim.logic 的语义与 IMPLEMENTED_TYPES、schema 与校验，以及真实的对拍场景。默认测试核对实现清单与 schema 一致，并从 schema 推导时机原因、条件判定和动作执行的覆盖要求。
- 补充规则运行、边界、冻结、第二次保存和失败后历史不变的检查，并更新格式和协议文档。

**编辑器控件：**

- LogicRowsEditor 绑定上下文和「节点 id + 属性」；LogicRowEditor 按参数声明生成 LogicParameterEditor，发送字段来自 NodeTypes.signal_payload 的 keys_from 所指通道实例的声明。
- 控件通过只读 getter 读取当前的冻结节点，提交时才复制候选；切换通道时，同一事务按键名保留值，并按新声明补默认值、排序。
- 数字长按加减按「节点 / 列表 / 行参数」合并，松开、失焦或解绑时这一步撤销结束；文本提交严格解码，被拒绝时由 Inspector 重新绑定以恢复。展开状态只保存在控件里，不进入模型。
- NodeReferenceEditor 共用类型 / loaded 筛选与「转到」；信号目标另按通道登记提供快速新建，并检查 creation_error。没有通道时先选或建通道再提交整行，不向文档写入无效的中间状态。
- NodeRulesGroup 从当前规则遍历反向引用和用途，并从登记生成实体模板；模板经 SceneOps.add_rule 在一个事务中创建。
- 编辑、撤销 / 重做、文档与选择的变化按上下文信号刷新；运行中只保留浏览与跳转。

**信号字段的同步：**

- NodeTypes.signal_declaration 从 signal_payload 的 keys_from 找到字段声明。Inspector 的同步入口、KeyValuesEditor 的字段名 / 默认值占位与「+ 添加字段」都复用它；物品自定义属性保留「+ 添加属性」和普通事务。
- SceneOps.set_signal_fields 接收声明属性名，从同一登记取得声明与 payload 的字段名；同步只覆盖这一组 payload 键，保留其他组；切换目标和默认 payload 也使用这份登记。
- 编辑通道字段时同步所有规则动作，并保留明确的原行对应关系；不能凭新旧 key 或位置猜测改名。只改默认值不动已有动作。
- KeyValuesEditor 用固定字段模式编辑发送值：结构按钮隐藏，key 只读。
- Script 里没同步时返回跨节点的 SIGNAL_FIELDS，EditorContext 为没编辑的引用规则同样生成精确的行号。
- signal_gateway / signal_gateway_ui 覆盖格式、事务与真实的用户流程。Godot 与 pysim 都对应导出 8、协议 5；对拍有多通道、空字段、多字段、中文与控制字符的专用定点；torch 示例也按这一格式生成。

局部验证 `./tools/verify.sh --native logic_rules signal_gateway signal_gateway_ui logic_rules_ui logic_editor_ui logic_templates_ui simulation_phase_2 simulation_phase_2_ui sim_protocol`。默认的 Python 对拍含九个规则定点，守住八类时机、三种条件、去重与上限、当前打开与关闭冲突、出局前的携带，以及对外信号的多通道、空 / 多字段与字段顺序。可选的 torch 测试用文档里的命令单独运行，验证关门后的张量。完成后运行完整的 native 验证。

## 路径分析开发与验证

### 界面与设置

- AnalysisState 由 DocumentSession 持有，面板不写模型；输入随清单保存，结果和缓存只在内存。CanvasTool 释放时才提交分析坐标，Esc 取消。当前地图的 Script 草稿必须由用户应用或放弃后才能分析。
- 局部验证 `./tools/verify.sh --native analysis_ui analyse_mode_ui analysis`，完成后运行完整的 `./tools/verify.sh --native`。10 个路线点的 40×30 / 100×100 性能单独测量，不与验证并行。
- analysis_ui 还覆盖：拖动时按右键；未提交的 PD / 风险代价跨真实地图页签；草稿下全部路线操作的原子拒绝；空路线与未选终点；过期输入点的命中及原生像素；规则类型组合用尽；1440×900 / 960×600 下含五个标签的合并行的七列可视范围。耗时和步数另用 0–99999 的代表值与边界值核对单元格文本误差、完整 tooltip 与实际字体宽度，防止大数值丢失精度或被截断。
- **分析设置**局部验证 `./tools/verify.sh --native analysis_settings analysis_settings_ui project_storage editor_state analysis_ui`。清单边界只接受 JSON 结构，不提前修复语义；测试使用可写的临时项目，写盘失败用临时目录的权限模拟并立即恢复，不修改真实的用户设置。
- **时间链**局部验证 `./tools/verify.sh --native analysis_timeline_ui analyse_mode_ui analysis_ui analysis_settings_ui`。analysis_timeline_ui 独立驱动真实内核，比较动作完成前后及中间时刻的入侵者、守卫位置与视野、摄像头、剩余墙格和门状态，再用真实的条目点击、滑块拖动和原生像素核对画布。测试只读截图内存，不输出截图；项目和设置都是临时目录。Analyse 下不能编辑，所以测试中的模型编辑先切回 2D，再回 Analyse 核对过期和取消。断点与完整显示轨迹不进入设置快照，不能为了回放去修改仿真内核或写入项目。

### 动态核心与搜索档

- 动态核心局部验证 `./tools/verify.sh analysis_dynamic analysis`；动态界面局部验证 `./tools/verify.sh --native analysis_ui`；完成后运行完整的 `--native`。运行前确认屏幕未锁定；测试只激活自己的窗口，临时项目和设置由 UIFixture 清理，不打开浏览器。
- **低档**由 AnalysisCorridor 从预演按 PD 加权累计覆盖次数，提出静态最快路线与覆盖 / 已用格惩罚路线；走廊按半径与路线数逐步收窄。DynamicCosts 的 locations / slots 和 TemporalSearch 的状态索引只为域内的数据分配代价表与时间层表；不要用全图数组再把域外值置零来代替紧凑存储。
- **中档**在全图规模上限内保持全图的候选顺序和复核流程；只有超限时才使用宽走廊，修正也用同一搜索域。
- **高档**继承中档的全图或宽走廊候选，再按真实的发现 / 偏差来源的覆盖范围和已提案的格子加罚，每轮最多五次续路搜索，去重后复核；不能靠重复的候选凑多样性。超出规模上限时，高档使用中档的宽走廊。
- 低档有自己的候选池；复核序号只在中档与高档之间相互比较（高档继承中档的候选）。
- 测试里的高档预算断言引用 HIGH_* 常量；这些参数不进入设置、界面或导出。

局部验证 `./tools/verify.sh --native analysis_polish analysis_polish_ui analysis_dynamic analysis_ui analysis_timeline_ui`。analysis_polish_high 覆盖整片来源检测范围的惩罚、候选注释去重、真实追击下的多续路修正与轮数预算、一组固定的会追人的地图、最窄高档走廊与中档相同的回退和提示、两次复制前的强制让出与取消、密守卫抓捕夹具和按目标的比较。

### 线程

- 分析在专用工作线程中运行，主线程每帧只读一次锁内的状态快照。分析核心只用 overlay 快照、构造后只读的登记表和任务私有的数据；不得访问场景树、Node / Control、主线程专用的调用和可变的静态状态。
- 随状态、标签、帧或格子数量增长的循环要按固定间隔调用 `checkpoint()`（同文件的惯例是每 256 项），以便及时响应取消。清空标签、插入等待这类循环也必须在循环内部检查，不能只在外面检查。
- 工作线程用大预算连续驱动；按步测试仍保留每步 12 ms 的预算，单次内核初始化和推进例外。
- 静态与动态任务共用唯一的 AnalysisCooperativeSearch；SceneAnalysis.analyse / custom_route 的同步入口也驱动同一个任务，AnalysisSearch 只保留共用的堆与路径重建。静态的正确性由 `analysis` 套件的独立动作穷举和真实内核回放保证。
- 分析计算期间静态登记表保持只读；RegEx 编译后只能并发 search，不允许在后台重新 compile / clear；新增的共享可变数据必须加 Mutex 或改为线程私有。SceneDocument / SceneNode 的冻结与事务约定不因线程而改变。
- 已有关于分析结果、时间链、断点与轨迹真实性的断言都要保留。界面通过真实控件和 native 像素检查过期灰显与恢复，默认测试不输出截图。

`./tools/verify.sh --native analysis_thread analysis_thread_ui analysis_ui` 覆盖完整结果的比较、快照隔离、请求式取消、立即重启、各取消入口在一秒内回收，以及真实应用退出时的子进程。UI 测试需要结果时用 UIFixture.analysis_done 等待异步完成，不要把按钮释放后的固定帧数当作完成。analysis_ui 记录从请求到 join 的保守上界；退出测试检查进程退出码和全部警告 / 错误输出。

大批量的逐字节比较单独顺序运行，不放进默认快速套件的时限：

```sh
godot --headless --path . -s res://tools/verify_analysis_worker.gd -- quality /absolute/path/quality
godot --headless --path . -s res://tools/verify_analysis_worker.gd -- high /absolute/path/high
godot --headless --path . -s res://tools/verify_analysis_worker.gd -- extras /absolute/path/extras
# 原生命令，使用临时项目 / 设置，不写用户项目或真实设置。
godot --path . -s res://tools/measure_analysis_editor.gd -- small high /absolute/path/editor-small-high.json
godot --path . -s res://tools/measure_analysis_editor.gd -- large medium /absolute/path/editor-large-medium.json
```

完整结果包括事件、轨迹、复核与诊断，用 AnalysisResultWriter 的固定键序编码后比较，不排除任何字段。

### 测量

测量必须在空闲的机器上顺序运行，不与 verify 并行；native 测量和长时间测量前确认屏幕未锁定。测量时不打开浏览器、不写真实设置、不关闭用户的编辑器。用同一 revision、同一台机器顺序运行，并记录源码哈希。

**基准：** `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s res://tools/measure_analysis_dynamic.gd -- benchmark small medium`，把 small / large 与 low / medium / high 组合成六次独立进程。small / large 基准图的自动时限分别为 136 / 396 tick；`--time-limit=700` 可检查 100×100 中档超限时的宽走廊。macOS 上可在命令前加 `/usr/bin/time -l` 记录最大 RSS。

**数据集：**

| 命令 | 地图 | 用途 |
| --- | --- | --- |
| `-- quality --levels=low,medium` | 50 张 30×20，seed 20261127 | 成功率、平均 PD、平均用时与每图分项；只给 `--levels=medium` 可采集中档基线 |
| `-- chasing --levels=medium,high` | 30 张 30×20，seed 20261130；每张一个定点守卫和两个巡逻守卫，都会追击和记忆 | 比较中档与高档在追人场景下的表现 |
| `-- dense-tuning --levels=medium,high` | seed 20261201 | 调参 |
| `-- dense-acceptance --levels=medium,high` | seed 20261202 | 独立验证 |

不加 `--levels` 时三档都测，例如 `-- quality` 顺序测量 50 张图的低、中、高三档。两个 dense 集都是 30 张 30×20、房间间隔 6、六名巡逻追击守卫、三个摄像头、蓝方抓捕、自动时限的地图。调参只用 dense-tuning；dense-acceptance 在参数选定后才运行，不能用它的结果调参。

**选项与输出：**

- `--snapshot=/absolute/path/result.json`（benchmark）或 `--snapshot-root=/absolute/path`（每图每档）保存完整的分析结果；路径必须为绝对路径，计时不含快照写盘。`--output-dir=/absolute/path` 把不同 revision 的产物分开。比较两个版本时，逐图比较完整快照。
- 默认产物写入 `.godot/analyse-phase-4a/`，记录 revision、源码哈希、各阶段耗时、修正轮数、内存与最长分步。工具分别记录 max_analysis_step_phase、max_step_phase 和内核的初始化 / 推进。
- dense 集的比较键直接来自 AnalysisObjective.measured（最脆弱沿用及时事件 / PI 目标），输出逐图的更好、相同、更差、仅高档有、仅中档有和均无路线的清单，以及 tick / PD / PI 的变化。
- 高档的参考预算：自动时限下 40×30 不超过 10 分钟、100×100 不超过 60 分钟，内存不超过 1.5 GB，普通步骤不超过 12 ms。

**编辑器内的帧耗时：** `tools/measure_analysis_editor.gd` 记录任务的墙钟时间，以及分析期间逐帧处理时间的最大值、中位数和 P95。一帧从 process_frame 开始，到最高 process_priority 的采样节点排入的 deferred 标记结束，覆盖控制器、面板、画布和已排队的延后回调，不包含 RenderingServer 同步、图形驱动等待或帧率限制的睡眠。Godot 的 Performance.TIME_PROCESS 是每秒发布一次、含渲染耗时的峰值，不能逐帧采样后当作帧分布。命令行基准仍用 measure_analysis_dynamic.gd。

## 界面文字

文字分类和完整术语见 [i18n](i18n.md)。界面默认 en；Settings → Interface → Language 选择 English / 简体中文，保存后重启生效。Application._enter_tree 先读隔离可注入的 settings_path，再初始化 EditorLocale；子控件创建后不再切换语言。restart_application 是正常未保存决定之后的可替换重启入口，测试不真正重启进程。

静态说明使用 `.tscn` 自动翻译，代码说明使用主线程 UiText.t 模板；中文只写 zh_CN.po。自动翻译只对静态说明开启，用户数据、稳定 id 和登记表不翻译。AnalysisTask / KernelReview / Playback 只传 TextMessage 的 id 与参数，主线程格式化；Diagnostic.message 仍是英文，text 是本地化展示数据。`i18n_ui` 以真实输入验证保存语言和 Save / Discard / Cancel，双语检查 1440×900 / 960×600 的设置、新地图、校准、Inspector、分析、运行和项目管理界面；重启使用替身。校准窗口的最小尺寸为 960×600，保留原内容缩放与默认大小策略。

验证：`./tools/verify.sh --native i18n_contract i18n i18n_ui`；完整交付仍运行 `./tools/verify.sh --native`。不要让测试写入真实 settings.cfg 或面板设置。

### 界面细节验证

字号只在 editor_theme.tres 的类型变体中定义（11 / 12 / 13 / 15 / 18，展示标题 32），不在 .tscn 或动态控件里另写字号。`i18n` 扫描场景字号覆盖并校验含 msgctxt 的翻译占位符；新增同词不同义的界面文字用 `UiText.t(id, context)`，不要修改登记标签。

`map_tabs` 用真实输入覆盖十张长短名字地图、大小窗口、等宽与滚动、固定状态位、保留实例和独立 +。`new_map` 覆盖纯黑表单拒绝、像素上限、校准、内容哈希、临时源清理、保存重开、网格变更和保存字节稳定；表单输入先走登记的数值校验，不增加格式兼容分支。`i18n_ui` 双语检查大小布局、强度 ? 弹出及 Esc / 框外关闭、路线短标签和合并句。所有项目和设置使用隔离临时目录。

### 监控网页语言验证

网页中文位于 gateway/static/zh_CN.json；Python 用 gateway.i18n.text / joined 保存英文模板与参数，JS 用 I18n.render 显示，禁止翻译用户名、协议 JSON 或原始记录。面板设置新增字段在 settings.DEFAULTS / LANGUAGES 登记；保存与 external_port 共用锁和原子替换。CLI 保持英文。

`test_gateway_i18n.py` 覆盖默认 / 保存 / 参数优先级、字段拒绝、保存失败、端口保留、CLI、用户数据、原始字节、Python / Node 渲染一致及页面目录；gateway 与真实对拍继续运行。编辑器 i18n_ui / gateway_launcher_ui 核对有效语言启动参数，未重启的语言偏好不提前传出。测试使用临时设置和空闲端口，不启动真实浏览器；人工页面自查可用无头浏览器，截图留在 .godot/。
