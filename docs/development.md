# 开发与验证

[返回 README](../README.md) · [架构](architecture.md) · [场景格式](scene_format.md) · [后续规划](roadmap.md)

遵循 [AGENTS.md](../AGENTS.md)。先读静态场景，再从 EditorContext / controller 找公开操作入口；数据、UI 和文件边界见[架构](architecture.md)。正式使用与扩展说明见[文档导航](README.md)，任务计划、汇报与历史验收记录见[代理交接索引](agent/README.md)。

需求与任务交接遵循 [sim-front-workflow](../.agents/skills/sim-front-workflow/SKILL.md)：Claude PM 讨论并交付计划，用户授权后 Codex 执行，Claude Code 验收或给出返工计划。新交接记录统一放 docs/agent/用户时区当日目录，按作者和动作提交 Git。Claude 入口见 [CLAUDE.md](../CLAUDE.md)。

## 启动与修改入口

Godot 4.7 打开 project.godot 后按 F5，或运行 `godot --path .`，都从正式入口 `editor/application.tscn` 进入项目管理页。开发预览需打开 `tests/scenes/workspace_preview.tscn` 按 F6（运行当前场景），或运行 `godot --path . res://tests/scenes/workspace_preview.tscn`；它通过公开接口创建开发地图，项目在 user://workspace_preview_v10，已有清单时读取已有项目。仓库 fixture 只提供图片，自动测试使用临时目录。[开发底图](../tests/fixtures/workspace/README.md)。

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

新增对象类型在 NodeTypes.ITEM_TYPES 中增加一条登记，写明唯一 parent 和完整属性列表；在同一文件内可以使用名称 / 显隐辅助函数。例如增加静态可视对象：

```gdscript
&"door": {"parent": "staticEntity", "properties": _named(&"door")}
```

这是登记示例，当前没有 door 类型；门由 terrain 的 entrance_preset 与规则 open / close 动作表达。树创建菜单、通用 Inspector、文本、保存、导出与 schema 会自动接入，不在多个面板复制类型分支。对象自身需要的跨节点规则加到 SceneRules，专用绘图 / 操作需要时才添加 MapScene 或 CanvasTool。

给类型加属性，在其列表加入 PropertySpec，并设置运行时默认值、kind、范围、sim 和必要的 targets / requires。模拟属性设 sim=true；编辑器显示属性设 false。requires 指向另一个字符串属性，该值为空时 Inspector 禁用、导出省略，节点文本仍完整保留。label、group、suffix、option_labels 与 editor 控制通用 Inspector；readonly 仅在创建 / 读取 / 修复时确定，正常文本编辑不能改。

现有 kind 直接使用 PropertySpec 编解码；新增 kind 时才扩展 property_spec.gd 与 inspector_property_row.gd/.tscn。cell 使用两个整数文本框，在表单边界严格解析，不截断小数或夹取越界值，另一分量取当前模型。cell_frames 严格校验帧对象字段、帧数、整数 tick 与 cells，冻结数组及各层字典。地形加载时需要预设的属性同时加入 TerrainPresets.kind_attributes。logic_rows 从登记表校验类别、字段与参数，SceneRules 检查具体引用和通道 payload，诊断保留 [i].参数 路径。嵌套数组 / 字典深度冻结；候选和默认值复制隔离。范围规则放 PropertySpec，节点 / 跨节点规则放 SceneRules，工具增量查询复用核心规则，不在 UI 重写同一校验。

格子选区通过 context.cell_target() 派生 CellTarget（节点 id + 属性名 + 可选帧索引），用 SceneOps.edit_cell_target 提交。CanvasTools 以目标 kind 登记可用工具，不复制节点类型名单；新增 cells / cell / cell_frames 属性自动接入目标派生与范围检查；缩小网格裁剪 cells 及各帧，越界 cell 拒绝整次事务。可占位节点由 collision_layer / independent_occupy 登记及其 requires 条件识别，工具与 SceneRules 使用 CellOccupancy 的同一位交集查询，诊断 code 为 OCCUPANCY_OVERLAP。需要显示格子集合的类型在 CellRenderers 登记属性和提示，复用 MapScene 的填充 / 高亮 / 轮廓；CellShapes 与 CellGeometry 无地形依赖。几何按节点 id + 属性名 + 帧索引缓存，只在格子变化时重建。terrain / detection 使用 cells 目标，工具 id 保持 terrain_*；jump 用 cell 目标提供移动工具，按 CellMarkers 登记 S / E。含 cell 属性的类型由树发起 context.begin_placement，PlacementTool 接管画布，context.place_cell 在所有点确定后通过 SceneOps.place_node 一次提交。待创建状态只在 context，预览只在工具，禁止提前创建节点。camera 未选帧时提供选择和移动，单点移动接受任意目标格；选中帧后 context.cell_target 指向 detection_action 的该帧，六种选区工具继续复用。帧目标不参与占位，SceneOps.set_target_cells 以完整属性候选提交。帧选择仅保存在 session.selected_frame，不进入模型、草稿或导出。Inspector 使用静态 CellFramesEditor / cell_frame_row，tick 严格解析，按住加减连续更新并在松开时封口；删除选中帧清除选择，排序跟随，节点 / 地图切换清除。

Rule 固定分类位于 Semantic 与 Signal 之间，不绘制、不提供眼睛。规则的三个列表可在 Inspector 的登记行编辑器或 Script 编辑；运行中执行时机、条件和动作。旧格式在解析边界明确拒绝，项目管理页显示 PROJECT_VERSION 并留在管理页；不自动清理旧项目。

更新 scene_format.md 及相关用户说明；新增 / 删除测试同步 verify.sh。格式演进遵循[节点与导出版本规则](scene_format.md#格式演进)：新增属性磁盘补默认值并报 warning，草稿缺失仍拒绝；未知字段拒绝；开发阶段不兼容变更（含 parent 和固定结构变化）增加对应版本，旧版本拒绝、旧项目重建，不写迁移或兼容分支；新增属性的默认值规则保留。

## 事务、连续输入与动作

面板读 context.selected_node()，通过 context.edit 或 edit_in 提交意图；SceneOps 组合通用操作。只有事务候选可写，不直接修改 SceneNode.props，不从控件维护模型副本。失败绑定回有效模型，无变化不产生历史。种类切换与网格缩小都可撤销。

连续数值 / 滑条操作传 merge_key，操作结束封口 session.history。提交正在输入的字段时，只处理正在编辑的输入；不因隐藏、重绑定、同帧保存而把未编辑字段的显示值写回模型。vec2 的另一分量取模型原值，数值展示精度不降低未编辑数据精度。

新操作在 Workspace 注册 EditorActions，应用导航动作由 Application 注册；选择 global / canvas / script 作用域、enabled、checked、text_safe 和 Shortcut。菜单 / 工具栏 / Script 按钮触发同一个 id，菜单 metadata/actions 存映射，只显示快捷键，不参与分派。表单文本保留本地撤销，模态窗口阻断动作；画布手势由 MapView 托管工具。

跨模块只调用公共接口。面板 bind(context)，监听 document_edited 等信号，根据 changed_ids / structural 刷新；不得用集中刷新补状态副本。日志 / 短提示 / 诊断定位通过 context 信号与 reveal。

对外通道 signalFormatOut 在节点的 fields 声明有序字段，signal_payload 登记 fields:key_values 并指定 keys_from=fields；signal 动作的 target 从通道登记自动获取。数量限制登记 max_count，SceneRules 验证并同步创建菜单禁用原因，schema 输出格式元数据。logic_rows、payload 与字段列表均深度冻结，复制隔离，并保留完整嵌套诊断路径。

列表中的文本在 Enter、失焦、节点 / 地图切换、应用 / 保存前提交；拒绝后重新绑定模型恢复输入。行移除前断开提交回调。信号展开状态仅属于 Inspector，排序跟随该行，不写文件。CellMarkers 的 shape 登记同时服务绘制和放置预览，避免按标签文字分支。

action_list 限定在 PropertySpec.ACTION_NAMES，编码与解码均规范为固定顺序；事务 set_value 也规范化并复制行，冻结 / 默认值按复合 kind 处理。新增整数参数使用 editor=integer 与明确范围，表单经 StrictJson / PropertySpec，拒绝提示包含 spec.label；整数与枚举不做夹取或静默替换。

同类型属性唯一值设 PropertySpec.unique=true，SceneRules 对所有冲突节点报 UNIQUE_VALUE；当前仅 character.action_priority，范围 1–10。新建由事务按范围取最小空闲值，交互交换用 SceneOps.set_unique_value 一次事务修改两个节点。Inspector 的选项根据文档刷新使用者，文本应用不交换。新增有向标记在 CellMarkers 声明 shape，并提供默认 / 节点 facing；人形图标与待创建预览使用同一登记。

## 角色视野

[CharacterVision](../editor/core/cells/character_vision.gd) 的 compute 使用纯数值；编辑器包装接口只读有效模型：cells(document, id) 组合遮挡格与 compute(size, origin, facing, distance, angle, awareness, blocked)，line_visible 使用整数穿格与旁格检查；不要用填充、显隐、相机或 UI 路径判断遮挡。规则见[视野计算](scene_format.md#视野计算)。修改算法时覆盖距离 / 角度边界、全向、贴身感知、墙后、关门、对角闭缝 / 单角擦过、端点对称与边缘。

MapScene.vision_cells 是派生缓存的公共只读入口；比较网格、角色相关字段与实际遮挡集合，仅在输入变化时重算格集合及轮廓。测试用返回字典身份检查复用，用真实画布输入 / 像素检查重绘；不用生产计数器或访问私有缓存。颜色 / 不透明度 / 阵营 / 控制参数、平移缩放不触发视野重算。视野不登记为 CellTarget，不允许笔划修改，也不保存到 session.view。

## 行为树寻路缓存

BehaviorRuntime 持有每角色的 BehaviorNavigation。已知阻挡格集合按原地差量更新，只有实际内容变化才增加版本号；global 用每个地形的移除差量与逐格覆盖计数处理重叠，local / map 只更新可见格。每次决策调用 update(position, version, occupants)，占位按格集合比较，集合顺序与身份变化不使路线失效。不要重新构造 Navigation、复制整张地图或用临时清空再填充制造版本变化。

导航从目标反向续算 BFS，最多缓存 16 个目标，每目标分含占位 / 仅地形两张表。沿剩余步数递减的邻格按 up / down / left / right 选首步；只允许角色列出的移动方向。已知地图版本或占位格变化时清空缓存，目标被占仍允许抵达，起点在障碍格上走原正向搜索。flee 算法不变。运行视野的整图障碍集合另按碰撞层缓存，地形格实际破坏、打开、成功关闭时统一失效；普通角色移动只刷新该角色视野。

默认 headless `navigation` 套件与 pysim `test_navigation.py` 各用固定 seed 对比冻结的旧实现，包含 10 万次寻路、1 万次逃跑以及缓存续算、目标上限、障碍与占位变化。端到端 `behavior_navigation` 场景覆盖散布全图的巡逻点、守卫互挡、定时开关门、追击和逃跑。性能测量须在空闲机器上顺序运行，不能与 verify.sh 并行：

```sh
# 可选保存完整分析结果；路径必须为绝对路径，计时不含快照写盘。
godot --headless --path . -s res://tools/measure_analysis_dynamic.gd -- benchmark large low --snapshot=/absolute/path/result.json
# 使用同一份冻结导出测内核，先预热 10 tick，再测 300 tick。
godot --headless --path . -s res://tools/measure_navigation_kernel.gd -- /absolute/path/result.json.simscene.json 300 /absolute/path/godot-events.json
uv run --project pysim --locked python tools/measure_navigation_kernel.py --root /absolute/path/sim-front --scene /absolute/path/result.json.simscene.json --output /absolute/path/python-events.json
```

`tools/capture_navigation_reference.py` 使用现有真实对拍驱动，复用 `--fixtures` 中已生成的项目（避免 UUID 重建），在 `--root` 指定的 checkout 保存两种运行器的完整流到 `--output`；新实现加 `--reference` 指定基线输出目录进行逐字节比较。测量工具记录 revision；分析工具还记录相关源码哈希，未提交状态必须与交付代码核对。

## 文件、恢复与布局

ProjectController 在保存前提交输入、应用各场景草稿，失败显示 Output；ProjectStorage 复用未变文件并原子提交清单。每图分析输入由 AnalysisSettings 结构校验 / 规范化并随 v10 清单保存（v9 按版本拒绝，不迁移），risk_cost 取代原路径参考和权重字段，默认 10、范围 (0, 100000]，允许小数；ProjectController 装载到独立 AnalysisState、记录 saved_analysis；DocumentSession 将输入差异纳入 dirty，设置不进撤销历史。缺失 analysis 默认且干净，结构非法仅回退该图并经 analysis:<uid> 通道报告 Validation 警告，几何和引用留到分析时检查。重新读取不复用内存状态，干净外部重载从磁盘恢复；有未保存设置时只报告冲突。分析设置修改不写节点，无变化保存保留清单字节与 revision。资产在创建地图时导入，源文件只读；外部指纹变化不能被覆盖。导出应用当前文档草稿，不更新 disk_texts / 保存点。旧文件和未使用资产没有自动清理策略。

正常草稿与模型并发变化保留冲突，关联草稿一次应用；带草稿节点不能被移除。损坏文档只保留整场景原文，联合解码修复，失败不建立替代模型。关闭 / 退出按保存 / 放弃 / 取消，保存失败不继续关闭。DiagnosticStore 与活动日志分离，warning 可显示但不标红、不阻止保存。

CanvasWorkspace 与 NodeScriptPanel 静态常驻。顶部三种模式通过 EditorActions 的 `mode.canvas`、`mode.script`、`mode.analyse` 切换，按钮的高亮与可用性跟随 ViewportWorkspace。2D 与 Analyse 共用 canvas 视图作用域；Analyse 只读，EditorActions 按 edits_scene 标记统一禁用编辑动作，context.can_edit 阻止模型写入，只有分析工具能处理画布点选。进入 Analyse 切到常驻时间链 / 分析页，退出恢复两侧页签。进入 Script 取消画布手势并隔离画布输入，离开时释放文本焦点。后台画布继续 process / resize，BottomDock 保留高度、折叠和页签。切地图恢复 session.view。Analyse 需要有效地图和编辑状态，失去有效地图或开始运行时回到 2D。删除最后地图和关闭项目也回到 2D 并清理 Script。

维护 `.tscn` 时，自动换行 Label 设正的最小宽度，带 tooltip 控件可接收鼠标，ScrollContainer 只保留一个直接 Control 子节点，ButtonGroup 使用 resource_local_to_scene。资源移动保留 uid，删除脚本一起删除 uid，更新 res:// 引用。

## 验证

```sh
./tools/verify.sh
./tools/verify.sh scene_model editor_state
./tools/verify.sh --native scene_export_ui
./tools/verify.sh --native
./tools/verify.sh --native --display
```

完整验证需要 Godot、uv 和 Node.js；缺少任一项直接失败。Node.js 用于网页 JSON 格式化与搜索测试，可用 `SIM_FRONT_NODE=/absolute/path/to/node` 覆盖 PATH 查找；单独 pytest 缺少 Node.js 时仍可跳过并显示原因。

先导入资源，再并行运行 headless 套件。局部开发指定套件；阶段或任务结束运行全套。UI / 输入修改加 --native，窗口控制 / 显示设置修改再加 --display，需要桌面环境。原生测试会激活 Godot 窗口并移动鼠标，macOS 用系统 AppKit 激活当前测试进程。

VerifySuite 的断言失败或脚本 / 运行错误立即结束该套件；无进展与 runner 超时是额外的停止保险。runner 完成其他独立套件后返回非零，导入失败立即停止。即使 Godot 退出码为零，日志出现 SCRIPT ERROR / ERROR 也失败。

SIM_FRONT_GODOT 指定可执行路径，默认查 PATH 的 godot 和 macOS 安装位置；SIM_FRONT_JOBS 控制 headless 并行数，SIM_FRONT_TIMEOUT 控制 Godot 单套件最后的超时保险（默认 120 秒），SIM_FRONT_PYSIM_TIMEOUT 单独控制 Python 测试与对拍（默认 600 秒）。

```sh
SIM_FRONT_GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./tools/verify.sh
```

日志在 `.godot/verification/`，同名日志覆盖。VerifySuite 创建 / 清理临时项目，UIFixture 用真实输入和公开 API；不访问跨模块私有成员，不向 fixture 保存，不自动输出截图。循环汇总失败项后断言，保留能发现问题的代表 / 边界值。

| 套件 | 主要性质 |
| --- | --- |
| strict_json / scene_model / node_codec | 严格解析、登记与规则、冻结、事务、节点文本往返 / 拒绝 |
| project_storage | IO、路径、资产、复用、指纹、失败保留、损坏原文 |
| editor_state | 会话、保存点、undo / redo、合并、草稿 / 冲突、引用与选择回退 |
| scene_export / scene_export_ui | sim / requires、浮点往返、schema、CLI 与原生导出流程 |
| project / project_manager / workspace_preview | 资源加载 / 编译、打包、目录、项目导航与开发入口 |
| grid_calibration / grid_window_layout / display / map_tabs | 校准、窗口布局 / 模式、地图与视图保持 |
| scene_layers / scene_context / terrain_panel | 真实树操作、显隐、右键、种类与条件页签 |
| character_vision / character_vision_ui | 核心视野规则、独立几何对照 / 射线对称、100×100 全向性能、缓存复用、地形 / 移动真实输入、原生填充 / 轮廓 / 显隐 / Script 与地图生命周期 |
| character | 角色放置 / 占位 / 取消、人形与朝向像素、严格整数、Action 菜单 / 编辑 / 撤销、唯一 Priority 交换与上限、大小窗口 |
| object_signals | object 放置 / 重叠 / 移动 / 像素、area 六种工具、键值真实列表输入 / 撤销 / 展开、切换与保存提交、数量上限与删除提示 |
| camera_placement / logic_rules / logic_rules_ui | camera 检测帧 / 像素、规则行 / Script 同步、开关门、具名删除拒绝 |
| logic_editor_ui / logic_templates_ui | 登记参数、连续输入与拒绝恢复、排序 / 折叠、通道字段、模板 / 反向引用 / 转到、快速新建原子撤销、运行锁和大小窗口 |
| object_placement | detection 真实选区 / 显隐、jump 菜单放置 / 移动 / 点选 / 取消、cell 表单拒绝、共享对象删除动作 |
| terrain_editing / terrain_shapes / terrain_inspector / terrain_occupancy | 笔划、取消、占位、属性、数值精度与边界 |
| node_document_ui / scene_documents / document_edgecases / editor_actions_ui / workspace_slice | 中心模式、文本 / Inspector 同步、诊断、保存关闭、损坏修复与动作计数 |
| analysis_thread / analysis_thread_ui | 线程 / 按步完整字节相同、启动失败与界面解锁、快照隔离、请求取消 / 重启、关闭与实际退出进程 |
| analysis_ui | 风险代价真实输入与拒绝恢复、即时换算、结果合并说明、分析页静态 / 动态表单、线程进度与全部取消时机、预演缓存、N9 路线隔离、原生路径 / 动态 PD / CDP / 等待像素、草稿拒绝、每图状态、保存 / 重载后的动态取消、大小窗口 |
| analyse_mode_ui | 三模式真实点击、常驻画布与 BottomDock、动作作用域、焦点释放、生命周期回退、模型与导出快照 |
| analysis_timeline_ui | D15 只读动作 / 真实手势、两侧页签与常驻状态、关键时刻 / 合并等待 / 逐步显示、结果行同步、滑块与前后导航、独立内核轨迹对照、门 / 守卫 / 破坏与原生路线像素、大小窗口 |
| analysis_settings | 清单默认兼容、固定字段 / 类型 / 范围与逐图诊断、语义延后、全部输入往返、节点 / 导出隔离、二次保存字节稳定、失败与指纹冲突 |
| analysis_settings_ui | 全部输入的修改标记与无历史、真实保存 / 关闭重开 / 重新读取、关闭与退出提示、外部分析设置重载 / 冲突、写盘失败保留、Validation 与失效规则 |
| analysis_dynamic | 动态登记、事务副本 / 预演缓存、真实内核事件 / 偏差与修正、破墙回访、规模降级、100 张随机图独立回放及 100 张准确预演小图穷举 |
| analysis | 静态规则登记与扩展、参数诊断、通行 / 破坏 / 跳跃、事件与 PD / PI / CDP、自定义路线、无 jump / 有 jump 各 100 张小图独立动作穷举与 120 张随机图真实内核回放 |
| headless / basemap_loader | 比例计算、图标、图片内容识别与解码 |
| settings_ui / gateway_launcher_ui | 设置窗口三个入口、登记生成分类、即时保存与拒绝原因、运行锁定、本机存储；监控面板按钮 / 菜单、「运行」自动启动面板与接入、各类失败与拒绝、停止 / 关闭项目 / 退出、真实 uv 面板与示例客户端 |

新数据变更验证完整属性往返、第二次保存字节稳定、失败不改节点身份 / 历史、范围 / 引用、补默认值与未知 / 缺失拒绝；UI 修改覆盖真实输入与需要的布局。已有检查通过后，仅因新增变化或未解决问题补跑。

静态分析局部验证用 `./tools/verify.sh analysis`。夹具仅创建内存场景；测试专用 AnalysisOracle 不调用生产动作图、搜索或路径执行代码，独立建立格子、朝向与已破坏对象集合的全部可达动作状态：无 jump 时枚举全部真实动作，有 jump 时强制完成破坏后立即进入被破开格。它对照四种目标最优值及同风险时的最早到达时间，另在各 100 张可达地图上用多种风险代价验证折中最优值，并核对其余三类动作不受风险代价影响。真实内核回放独立读取实际位置、剩余地形格与破坏事件，核对动作完成时间和每次 PD 来源 / 时刻；定点覆盖破开后跳入、转向、多破坏目标和相反事件顺序的同风险路线。固定随机种子保证用例可复现；测试另覆盖 0 / 1 的 PD、Quota 1–5、初始朝向和跳跃。分析规则扩展只添加可信模块并在 AnalysisRules.MODULES 登记，新增测试与核心保持分离，不向场景格式或 Python 仿真写入分析属性。

## 命令行与开发工具

[导出 / schema 工具](scene_format.md#schema-与工具)用于读取已保存项目和获取登记结构，项目与输出使用绝对路径，加 --no-header 后可机器读取输出。

[dump_tree.gd](../tools/dump_tree.gd) 默认只读开发预览的静态场景树，可用 `--scene` 指定其他场景：

```sh
godot --headless --path . -s res://tools/dump_tree.gd -- --scene=res://editor/workspace.tscn
```

需要人工截图时使用 [shot_scene.gd](../tools/shot_scene.gd)，要求桌面渲染；生成文件放 `.godot/`，不要当作自动测试输出：

```sh
mkdir -p .godot/previews
godot --path . -s res://tools/shot_scene.gd -- --startup --output=res://.godot/previews/workspace.png
```

`--startup` 明确加载开发预览，不跟随项目主场景；`--app` 加载正式项目管理页。可选 --app、--project=绝对路径、--new-map-dialog、--create-dialog、--image=绝对路径、--measure=x1,y1,x2,y2、--real-length=米、--cell-length=米、--image-offset=x,y、--commit-grid、--size=宽x高、--focus。这些是人工工具参数，图像路径和测量坐标属于调用者输入；不要对仓库示例项目保存测试数据。

## 仿真开发与验证

行为树数据、观测等级与确定性执行规则见[行为树格式](behavior_tree.md)。behavior_tree / route 在 PropertySpec 边界校验、规范编码与复制，SceneNode 递归冻结容器；SceneRules 负责网格与 REQUIRED_REFERENCE。root / route 分别由 BehaviorTreeEditor / RouteEditor 编辑，控件只绑定冻结模型与选择路径，提交时构造候选交给 InspectorPanel 的 EditorContext.edit_in；Script 编辑继续可用。BehaviorRuntime / BehaviorNavigation 属于 core，只接收角色观测、自身静态输入和获准使用的初始地形；内核在请求阶段先评估同刻全部行为树，再统一提交意图。每角色状态与事件游标独立，reset 重建；不在宿主重复实现行为树。SimulationPanel 经 Simulation.behavior_state 读取复制的类型路径与记忆，再使用 BehaviorTreePresentation 呈现中文，不读取其他模块的私有成员。

节点 / 项目 / 导出 / 协议当前为 9 / 10 / 8 / 5；单独运行开发预览使用 user://workspace_preview_v10。版本拒绝测试分别覆盖节点 8、10、9.0、字符串 9、null，以及项目 9、11、10.0、字符串 10、null；通用未知字段覆盖保留，不保留旧字段或类型移除的证明用例。behavior_format、behavior_format_ui 覆盖嵌套结构 / 行号、限制、冻结、默认值、必选引用、网格拒绝与 Script / 下拉控件。sim_observation 覆盖三档等级、当前地形格顺序、blocked、全局携带 / 移除与 world.state 不变。behavior_runtime 验证节点语义、复位、地图知识与寻路；behavior_simulation 验证内核时序、权限、重置与两种协议宿主的确定性；behavior_ui 使用真实 TCP / 控件与 native 像素验证自动移动、暂停、重置及数据隔离。behavior_tree_ui 用真实分组菜单、树选择、参数与模板验证结构编辑、单步撤销、拒绝恢复、大小窗口与运行只读；route_ui 覆盖真实添加 / 拖动 / Esc、Script 隐藏输入、列表修改 / 排序 / 清空、网格 / 数量拒绝、保存重开、显隐、运行查看及原生编号 / 连线 / 循环闭合像素。behavior_runtime 的 AC3.6 两项检查分别锁定往返巡逻有限扫描和根再评估不重复记录敌人（R4、R5）。

运行与导出只应用当前地图的草稿；其他地图即使有非法文本或 SOURCE_CONFLICT 也不得被应用、清除或阻止当前地图运行。保存项目仍应用各场景草稿。simulation_ui 覆盖当前草稿合法 / 非法、其他地图混合合法 / 非法 / 冲突草稿，以及运行前后其模型、历史、诊断、修改标记与磁盘不变。

内核入口为 [Simulation](../editor/core/sim/simulation.gd)，只接收 SceneExport.encode 的结果，不把 SceneDocument 传入运行内核。Quota 固定为 1–5，不再放宽；每 tick 60 单位精确覆盖最多 10 个间隔不均匀的行动时刻，调度直接跳转。提交动作只记录意图、目标与耗时，完成后再请求，同一批决策不能因提交先后而看到不同世界。事件按角色保存，last_action 保留最后动作结果；carried 保留稳定物品 id。共享几何与占位规则见 CharacterVision.compute、CellOccupancy.occupancy_bits / shared_bits。

SimulationPanel 的动作请求信号由 Workspace 连到 SimulationController；GatewayController 的启动 / 拒绝通过 setup 注入的 Callable 调用，面板不引用控制器。EditorContext 的 project_changing / active_document_changing 在状态切换前通知 Workspace，由其调用控制器先停止运行。运行生命周期与每帧驱动在 SimulationController，编辑锁定仍由 EditorContext.can_edit 判断；节奏与暂停在 SimulationSession；界面使用静态 SimulationPanel / InspectorDock，不保存运行副本到文档或历史。新增编辑入口必须检查 can_edit，动作 enabled 和实际控件都禁用；保存 / 导出仍可使用，不能把运行位置当作编辑初始值写出。内核按整数 camera 切帧与检测 → every 规则 → Priority 动作逐个完成并检测 → 全部请求的顺序推进；分数时刻动作完成同样检测。检测源按文档顺序，角色按 Priority，规则动作立即执行。日志经 drain_logs → EditorContext.log_message → OutputPanel，初始化也要排出日志，不能丢失 tick 0 的进入事件。

局部执行 `./tools/verify.sh --native simulation simulation_ui simulation_phase_2 simulation_phase_2_ui`。simulation 覆盖精确时间线、同时结算、延迟生效、占位、转向、事件隔离、确定性与视野；simulation_ui 用真实按钮 / 菜单、页签和表单覆盖等待、暂停恢复、编辑锁、保存导出、地图切换、关闭、大小窗口、原生像素与实时节奏。simulation_phase_2 覆盖多帧循环、初始与分数时刻的进入 / 离开、同阵营与被移除检测源、规则与定时顺序、目标争抢、单格摧毁、跳跃与视野失效；simulation_phase_2_ui 用真实按钮和 Output 验证物品名称 / 最后动作、分数 tick 日志、保存导出与结束恢复，并在 native 检查未选 camera 的帧、单格移除和开门像素。交付运行全套 `./tools/verify.sh --native`。

外部接口见 [sim_protocol.md](sim_protocol.md)。SimulationObservation 只投影，不持有游标；SimulationProtocol 持有每个角色 / 世界的请求游标，批量动作先完整校验再提交。事件的 kind、reason、actor / source / target 都使用稳定代码和 id；signal 的通道名称和字段值仅进入世界事件。输入 JSON 在 StrictJson 边界校验，不能从中文日志反解析程序字段。SimulationLink 主动连接面板的仿真端口并非阻塞地轮询、缓存分片 / 部分写入；先发 hello，第一行只当作 link 接入结果解析，接受之后才处理 v5 消息。编辑器与命令行都不监听任何端口。

CLI 每轮 poll 返回是否收到数据，协议推进后 send 立即尝试非阻塞发送，剩余部分写入仍排队由后续轮询重试；收到 actions 的同轮就发出下一个 request。没有收到数据时，等待 20 µs 加连续空闲时长的 1/14，最长 2 ms；收到输入或成功写出数据（包括部分写入）后重新计时。输出未排空时始终只等 20 µs，等待接入 / 动作时逐渐退避。命令行每个引擎帧最多执行 128 轮空闲轮询，读到输入就返回；等待动作时不重复调用无事可做的 advance / send。此改动不改变消息、协议状态机或编辑器的每秒 4 tick 节奏。自动测试验证同轮送达与空闲状态，不用吞吐耗时断言；吞吐和空闲 CPU 采样在交接汇报记录。

局部执行 `./tools/verify.sh sim_observation sim_protocol sim_runner`。测试夹具 SimulationPanelFixture 扮演面板：监听空闲端口，接受仿真进程接入、读取 hello、回 link 行，再以客户端身份收发。观测套件覆盖可见对象、初始 / 变化地形、事件过滤与失败原因；协议套件经内部链路验证完整回合、所有错误、原子批次、独立 elapsed / 游标、消息逐字节确定性，以及无人监听、busy、接受前收到 v5 行和接受后断开四种链路结果；运行器套件启动真实子进程，覆盖参数 / 项目错误、无法连接与 busy 时 stdout 为空的非零退出、接受后才打印就绪行、只连出不监听（lsof）、非外部角色等待、close 与链路关闭后以 0 退出和项目不变。临时项目由 VerifySuite 夹具清理，新增套件登记 verify.sh；Python 示例不进入 verify，改动示例时手工运行并在汇报记录。

编辑器的 SimulationSession 同时等待 directInput 与 formatInput，外部请求只含 formatInput；不要在编辑器调用协议的不限速 advance。每帧轮询链路、处理 reset，再按墙钟推进内核并调用 request_due；每个决策时刻只发一次 request。面板「开始」之前不推进；链路在接受前失败时拒绝运行，接受后断开时结束运行并说明原因，不续跑、不重发。暂停时拒绝外部 actions 并保留请求，reset 开始新回合并解除暂停。结束须先排空 ended，再断开，SimulationController 在清除运行会话后继续轮询待关闭的链路。仿真端口来自本机设置的 run.sim_port，EditorContext.simulation_port 是下一次运行要连接的端口；UIFixture 默认把 settings 换成临时文件、把监控面板的启动与浏览器换成替身，测试直接把 simulation_port 设为 SimulationPanelFixture 的端口，不能改用户配置或项目。

图标的中心、尺寸、命中区域与选择高亮来自 CellMarkerLayout，MapScene.marker_entries 在同一入口合并预览并保留原文档顺序。选择与 jump 端点拖动应点击布局后的图标区域；测试用 UIFixture.marker_point 获取真实输入坐标，不能依赖格中心或旧绘制覆盖次序。布局不写入模型、导出或视图快照。

角色朝向三角在选中圆环之后绘制，沿 facing 带深色描边；人形轮廓、颜色与透明度不变。尺寸随图标半径缩放，并受格宽限制。`./tools/verify.sh --native character_indicator character marker_layout` 检查默认 17 像素格宽的四向尺寸、选中高亮、格内 / 同格角落边界、放置预览和运行朝向；自动测试只读像素，人工截图放 .godot/。

局部执行 `./tools/verify.sh --native sim_interface_ui marker_layout`。sim_interface_ui 用真实 Run 菜单 / 设置窗口 / 动作按钮与扮演面板的夹具验证仿真端口保存与运行锁定、接入前后的状态文字、面板开始前不推进、混合提交的两种顺序、暂停、重置、end / close / 编辑器结束、面板 busy 拒绝运行、链路中途断开结束运行、地图切换 / 项目关闭与项目不变；额外验证纯外部角色仍按每秒 4 tick 推进。marker_layout 覆盖一至六图标、类型 / 文档顺序、各角真实点选与自身高亮、native 像素、同格 S / E 精确拖动、放置 / 移动预览与运行拾取后重排。交付运行全套 `./tools/verify.sh --native`。

行为树编辑局部验证：`./tools/verify.sh --native behavior_tree_ui route_ui behavior_format_ui behavior_runtime`。新增菜单与表单布局放相邻 .tscn，菜单类型分组与中文名称在 UI 的 BehaviorTreePresentation；核心 PARAMETERS 仍是格式的唯一节点字段登记。路线工具在 CanvasTools 注册，复用共享动作分派，拖动只在 release 提交一次；MapScene.route_entries 同时服务绘制与命中，不向模型写入预览。每次交付运行全套 native 验证。

## 交互规则开发与验证

规则登记在 core/sim/rules/InteractionRules；新增一个 InteractionRule 子模块并登记，提供 id / 名称 / map_settings / ACTIONS，以及需要的固定钩子。地图设置的 PropertySpec.rule 标明归属，公共选择器与 schema 自动接入，隐藏设置继续保存；导出只取当前规则。规则只接收可信 Simulation 公共接口，禁止读取其他模块私有成员，不从用户路径加载脚本。钩子参数不直接依赖 Simulation 类，避免 NodeTypes 构造登记时形成类初始化环。

内核在动作后与时刻末各提供一个钩子，规则通过 available_actions 统一提供动作，行为树与协议不复制规则动作名单。使用 eliminate 执行共同出局流程，capture 立即检测，fps 批量完成后统一检测；record_rule_event 复制有序字段供 world.events 与日志使用，角色事件仍只含 action / enter / exit。停止和 reset 不把规则状态写回文档。编辑器自动结束前先 flush 日志并发送终局事件，服务端排空后断开。

局部运行 `./tools/verify.sh --native interaction_rules interaction_protocol interaction_rules_ui interaction_rules_phase_2_ui sim_protocol sim_runner`。interaction_rules 覆盖两方发起 / 阻挡 / jump 抓捕、同刻攻击 / 时刻末出局、最近与锁定目标、掉落 / 重拾 / 摧毁和检测退出；interaction_protocol 覆盖 health 字段顺序、终局游标 / 可选 state、observe 错误、reset、TCP 与逐字节确定性；interaction_rules_ui 用真实地图表单、严格拒绝与隐藏分组、attack 按钮、原生消失像素、Output 与自动结束验证编辑态隔离。interaction_rules_phase_2_ui 覆盖共享只读 attack、Map 修改 / 切规则 / 撤销实时同步、标准动作保存隔离、所选 / 待输入角色的 health、击倒 / 抓捕原因、重开 / 外部 reset、大小窗口与原生 health 文本像素。scene_model / node_codec / project_storage / scene_export 的夹具含所选与未选规则非默认值，覆盖缺省 warning、往返、第二次保存稳定与仅选中规则导出。sim_runner 启动真实 CLI 并运行 Python v5 示例的自然出局 / reset / close 回合。交付运行全套 `--native`。

## Python 仿真开发与验证

新功能若影响导出 / schema、调度、动作、占位、视野、检测、事件、定时规则、行为树、规则、观测或协议，同一任务必须修改 pysim 与测试并扩展对拍；纯编辑器改动在计划中注明不涉及。当前已支持行为树、全部 17 种节点和 none / capture / fps 规则；可选 rl 模块提供权限内张量与批量环境；影响策略输入时同时更新通道 / 特征 / 掩码与 torch_tests。

使用 `uv sync --project pysim --locked`；`uv run --project pysim --locked pytest` 运行 Python 测试，`./tools/verify.sh pysim` 要求真实 Godot 对拍，默认全量也包含它。缺少 uv 或 Node.js 明确失败；单独 pytest 无 Godot 时才允许跳过对拍，无 Node.js 时才允许跳过网页格式化 / 搜索测试。PYSIM_PARITY_CASES 默认 120 且不能更小，另有 35 份规则 / 调度定点场景、独立钥匙开门场景与 115 条行为树轨迹；SIM_FRONT_PYSIM_TIMEOUT 默认 600 秒，可适应扩大后的耗时。随机场景改变实体数量、位置、地形与帧，三种规则轮换，保证每份都有行为树角色；完整测试检查覆盖统计，防止场景退化为只换参数。生成器通过事务校验并写真实项目，差异与复现项目留在 .godot/pysim-parity/failures/。

可选测试用 `uv run --project pysim --extra torch --locked pytest pysim/torch_tests`，本机覆盖 CPU / MPS；训练与基准命令、完整张量布局见 [Python 仿真](python_sim.md#pytorch-适配与批量环境)。根 pytest.ini 与 pysim 的配置让默认 pytest 只收集核心 tests，verify.sh 也显式选择核心目录，未安装 torch 的日常验证不受影响。

协议客户端类型、错误码与 ended 原因由 pysim.protocol 登记，fps 自动动作用 FpsRule.ACTION；Godot 的 SimulationProtocol 登记错误码与 ended 原因，构造器在调试构建中断言登记值。对拍生成器导出 protocol-registry.json，测试直接比较 Schema 与两端登记；文档 JSON 示例提取由测试辅助模块 protocol_contract 共用，不扫描协议源码。

StrictJson.stringify 保留 Godot 的字典 / 浮点格式，并修复非标准控制字符写出；NodeCodec、SceneExport、ProjectStorage 清单和 SimulationProtocol 共用它。Python 编码走标准库 json 快速路径，非整数浮点仍用 Grisu2 匹配 Godot 拼写；更改编码必须扩展两侧对照。公开接口、NUL 既有解码行为、模块与版本对应见 [Python 仿真](python_sim.md)。

## 面板中间件开发与验证

`pysim.gateway` 分三层：[hub.py](../pysim/src/pysim/gateway/hub.py) 是不依赖网络的会话状态机，记录接入、开始、回合、待回复 request 与模式，决定每行转发、未转发或吸收，计算控制按钮可用性、人工表单与状态；[server.py](../pysim/src/pysim/gateway/server.py) 用 asyncio 监听仿真端口与外部程序端口，执行 hub 的决定，管理面板启动的 pysim 子进程与临时副本，HTTP 在独立线程只把请求提交到事件循环；[recording.py](../pysim/src/pysim/gateway/recording.py) 是记录 v2 的 Journal 与 Projection。hub 使用共享的 v5 客户端行解码与字段检查。预检结合有序发送与接收推断回合和待回复请求，只有能证明内核会拒绝才随行记录，回复一律由内核给出。手动转发从当前会话记录取原始字节，服务端核对请求标记与确认。外部程序一次读到的多行合并为一次写入转给内核，保持内核「先全部接收再推进一次」的节奏；拒绝多余的仿真进程或外部程序时，先写 busy 行，再读完对方已发的数据后关闭，避免连接被重置。关闭面板时先取消连接任务，再等待监听关闭。

Journal 的独立线程接收非阻塞队列，完成投影与 JSONL 写入。慢浏览器、慢解析或记录写盘不让 TCP 等待。发布游标与记录同一锁内更新，写盘未完成时不发布空游标；时间线裁剪后另保留当前展示所需的真实源记录，下载回放仍还原相同观测、动作与事件。路由所需的 JSON 解析只做一次，同一解析结果交给 Journal 投影；回放仍通过同一投影。当前待回复 request 移出时间线后仍可选中并转发。端口更新先绑定再替换监听，设置文件在独立线程原子写入。格式、内存窗口与 64 MiB 导入限制见 [记录文件](python_sim.md#记录文件)。

`Journal.changes` 按游标只复制触及的会话，按记录窗口保留删除标记。每个 SSE 订阅的 `StreamUpdates` 比较其持有的快照：标量按字段替换，观测按角色更新，动作 / 事件 / 信号行以 drop + append 更新有界尾部，删除已裁剪会话；新订阅和游标缺口重建会话。面板状态有变化时随推送附上；状态变化总伴随新记录，因此不需要额外唤醒。搜索文本由摘要、JSON、来源、转发状态和会话 id 原样拼回。

事件流先以 100 ms 短窗口聚合，再用 Journal.wait 返回的发布游标计算新增条数；不足 16 条立即发送，突发时由 monitor_delay 等待到上次发送后约 1 秒，空闲足够久则立即发送。HTTP 按记录分块编码，按 64 KiB 缓冲输出，在协商 gzip 时逐块压缩、每帧 flush。页面仅渲染当前页签，时间线为最近 2,000 条匹配行；状态区、控制按钮与人工表单只显示 Python 给出的状态，表单在 request 变化时才重建，保留未提交的选择。离线原文件保留为 File，下载不经过服务端回传或重编码。

局部运行 `uv run --project pysim --locked pytest pysim/tests/test_gateway.py pysim/tests/test_gateway_updates.py pysim/tests/test_link.py pysim/tests/test_gateway_parity.py`，内部链路对拍在 test_parity.py。test_gateway 用纯 hub 单测覆盖路由表、重复 start 吸收、控制可用性和人工表单校验 / 内核拒绝后重开；用手动驱动的链路覆盖单仿真 / 单外部程序、hello 来自仿真且外部程序先连时接入后才发、人工模式只记录、外部模式双向转发与批量 / 分片、切换后只转发之后的输出、外部程序断开后仿真继续等待、仿真结束后先转发再关闭外部程序；用真实 `pysim connect` 覆盖面板控制与人工提交、记录 v2 的来源 / 转发状态、导出与回放和 v1 拒绝、网页启动 pysim 的校验 / 拒绝 / 退出与临时副本清理；另有页面、Origin、已删除的 `/api/source`、命令行参数 / 就绪行 / 端口占用说明用途。阶段 2 的用例还覆盖真实内核的人工转外部闭环、原始字节与窗口外请求、过期确认、端口重绑 / 保存 / 重启和设置文件诊断。test_link 覆盖 `pysim connect` 的接入顺序、批量与分片、busy / 无法识别 / 接入前断开、无面板与文件错误。test_gateway_updates 覆盖稀疏推送与突发合批、增量会话、有界尾部、删除与游标重置、快照所有权、压缩 / 普通事件流与重连、离线 API 与关闭时的事件流。test_gateway_parity 在外部程序模式下分别接入两种仿真进程，各 20 个随机 + 35 个定点会话的外部程序字节与 Session 一致，另逐条核对预检标注对应真实内核错误、接受的消息没有标注，并覆盖多余连接被拒和仓库示例客户端；结果在 `.godot/pysim-gateway-parity/summary.json`，不与内核对拍计数混合。

机器相关的打开 / 点击 / 吞吐计时放交接探针，默认测试不设机器时延门槛。包发布可用 `uv build --project pysim`，确认 wheel / sdist 含全部三个页面资源。

## 本机设置与监控面板启动

[LocalSettings](../editor/core/settings/local_settings.gd) 的 CATEGORIES 是本机设置的唯一登记：每个分类有中文标签和有序的 [SettingSpec](../editor/core/settings/setting_spec.gd)，设置项声明 key、kind、默认值、标签、说明和 locked_while_running。新增分类或设置项只改登记；需要新 kind 时扩展 SettingSpec 的 parse / check 与 [settings_row.tscn](../editor/ui/settings/settings_row.tscn) 的控件映射。当前 kind 为 port（1–65535 整数，StrictJson 解析）和 program（绝对路径，`--version` 输出须以登记的程序名开头，5 秒超时）。

文件为 `user://settings.cfg`，分类即 ConfigFile 分节。load_file 在文件边界只查类型与范围，无效或未登记的项逐条报告并保留默认值；write 只改一项，读入原文件后保存，原文件读不出时拒绝写入，不覆盖。EditorContext 持有 settings：set_setting 先查 setting_lock（运行中锁定登记了 locked_while_running 的项），再写文件并发出 settings_changed；load_settings 的报告进入 Output。表单输入边界是 SettingSpec.parse，窗口和行不复制设置值，拒绝后从 settings 恢复显示。

[SettingsWindow](../editor/ui/settings/settings_window.gd) 由 Application 静态持有、绑定 workspace.context，Project 菜单 / Mod+, / 项目管理页按钮触发 app.settings，Run 菜单「运行设置…」和监控面板的 uv 提示经 Workspace.settings_requested 打开指定分类。窗口不是模态，Enter、失焦、关闭窗口或文件选择即保存；运行开始或结束时各行按 simulation_changed 刷新锁定。

[GatewayController](../editor/controllers/gateway_controller.gd) 管理一个 uv 子进程，状态为 IDLE / STARTING / READY / STOPPING，只传 `--sim-port <仿真端口>`（测试另用 listen_port / panel_port 指向空闲端口，config_path 指向临时设置文件）。启动前用 uv 设置项的 check_program 复查路径，失败时报告并请求打开「运行」分类；就绪行在文本边界用 StrictJson 校验 type=ready、与所传一致的整数 sim_port、整数 port 与 `http://127.0.0.1:` 开头的 panel，不符则停止进程。run_simulation 编排「运行」：会话的链路被拒绝时，空闲则启动面板，正在启动则等待，就绪后重试一次接入；面板启动失败、uv 未设置或重试仍被拒时，经 refuse_simulation 拒绝运行。编辑器启动的面板仍在另一个仿真端口时，拒绝原因传给 start_simulation，由注入的 SimulationController 在应用草稿、导出后按 SimulationSession.uses_panel 判断：只拒绝 formatInput 运行，不建会话、不发起连接；没有 formatInput 的地图照常在本地运行。会话已结束（取消、切地图、关闭项目）时不再重试。每帧非阻塞读取 stdout / stderr，stderr 只保留末尾 8 KiB 用于退出原因。停止用 [ChildProcess](../editor/core/process/child_process.gd).terminate 发送 SIGTERM，由 uv 转给 Python；Godot 的 OS.kill 对 uv 发 SIGKILL，会留下仍在监听的 Python 子进程。Workspace 在项目关闭时 stop，控制器在离开场景树（退出编辑器）时发出停止并最多等待 3 秒；节点 process_mode 为 ALWAYS，在项目管理页也能收尾。spawn 与 open_url 是可替换的 Callable，UI 测试用 FakeChildProcess 和记录 URL 的替身，不弹出浏览器。

局部运行 `./tools/verify.sh --native settings_ui gateway_launcher_ui sim_interface_ui`。settings_ui 用真实菜单、快捷键、项目管理页按钮、输入框与文件选择器验证同一窗口、登记新分类即出现、端口与 uv 路径的即时保存 / 各类拒绝原因 / 恢复原值、运行锁定、本机存储与重开、无效文件报告，以及真实 user://settings.cfg 不被测试改动。gateway_launcher_ui 用替身覆盖启动命令、就绪后打开浏览器、只打开不重复启动、各类失败、意外退出、浏览器失败、停止中状态、仿真端口修改提示与关闭项目停止；「运行」被拒时自动启动面板、就绪后接入并只打开一次浏览器，面板已运行时直接接入，端口不一致时没有 formatInput 的地图仍在本地运行、formatInput 地图被拒绝，启动失败、未设置 uv 时拒绝，启动途中等待与取消。再用真实 uv 在空闲端口启动面板：「运行」自动启动并接入，编辑器自身不监听端口，经面板 API 开始、人工回答与结束，切到外部程序模式后仓库示例客户端（`--editor`，只改端口）跑完一回合，停止与释放应用（与退出相同的离开场景树）后核对没有残留进程和端口。

## 规则与信号开发

新增时机 / 条件 / 动作在 editor/core/logic/types/ 添加可信 LogicType 子模块，声明 id、category、中文 label、parameters（PropertySpec），实现 matches / accepts / execute 对应钩子，再登记到 LogicTypes.MODULES。需要从实体快速创建时声明 template_label，模板来源从 when / actions 的引用参数 targets 推导；枚举的中文选项写在参数 option_labels。引用参数声明 targets、required，开关门目标再声明 loaded；信号 payload 的字段由目标类型登记。PropertySpec.logic_rows、SceneRules 与 schema.logic 共用参数声明，类型名单不另写在 UI 或序列化分支。

新时机在 Simulation 的相应公共流程分派，明确与动作、出局、掉落、检测及 every 的先后；会引发新时机的动作需另行规定连锁顺序与上限。同步 pysim.logic 的语义与 IMPLEMENTED_TYPES、schema / 校验和真实对拍场景；默认测试核对实现清单与 schema 一致，并从 schema 推导时机原因、实际条件判定和动作执行的覆盖要求。补规则运行、边界、冻结、第二次保存与失败不改历史检查，并更新格式和协议文档。当前版本没有规则连锁。

LogicRowsEditor 绑定上下文和「节点 id + 属性」；LogicRowEditor 按参数声明生成 LogicParameterEditor，发送字段来自 NodeTypes.signal_payload 的 keys_from 所指通道实例声明。控件通过只读 getter 读取当前冻结节点，提交时才复制候选；通道切换时同一事务按键名保留值并按新声明补默认值 / 排序。数字长按加减按节点 / 列表 / 行参数合并，松开、失焦或解绑封口；文本提交严格解码，拒绝由 Inspector 重新绑定恢复。展开状态只保存在控件，不进入模型。NodeReferenceEditor 共用类型 / loaded 筛选与「转到」，信号目标额外按通道登记提供快速新建并检查 creation_error；没有通道时先选 / 建通道再提交整行，不向文档写入无效中间态。NodeRulesGroup 从当前规则遍历反向引用和用途，并从登记生成实体模板，模板创建经 SceneOps.add_rule 的一个事务完成。编辑、撤销 / 重做、文档与选择变更按上下文信号刷新，运行时只保留浏览与跳转。

NodeTypes.signal_declaration 从 signal_payload 的 keys_from 查找字段声明。Inspector 的同步入口、KeyValuesEditor 的字段名 / 默认值占位与「+ 添加字段」均复用它；物品自定义属性保留「+ 添加属性」与普通事务。SceneOps.set_signal_fields 接收声明属性名，并从同一登记取得声明 / payload 字段名；同步只覆盖这一组 payload 键，保留其他组，目标切换与默认 payload 同样使用登记。通道字段编辑同步所有规则动作并保留明确的原行对应关系；不能凭新旧 key 或位置猜测改名。只改默认值不动已有动作。KeyValuesEditor 用固定字段模式编辑发送值，结构按钮隐藏、key 只读。Script 未同步时返回跨节点 SIGNAL_FIELDS，EditorContext 为未编辑的引用规则同样生成精确行号。signal_gateway / signal_gateway_ui 覆盖该格式、事务与真实用户流程。Godot / pysim 当前同步导出 8、协议 5，对拍有多通道 / 空字段 / 多字段 / 中文与控制字符专用定点；torch 示例也按新格式生成。

局部运行 `./tools/verify.sh --native logic_rules signal_gateway signal_gateway_ui logic_rules_ui logic_editor_ui logic_templates_ui simulation_phase_2 simulation_phase_2_ui sim_protocol`；默认 Python 对拍含九个规则定点，守住八类时机、三种条件、去重 / 上限、当前打开与关闭冲突、出局前携带，以及对外信号的多通道、空 / 多字段与字段顺序。可选 torch 用文档命令单独跑，验证关门后的张量。阶段交付运行完整 native。

Analyse 界面局部验证：`./tools/verify.sh --native analysis_ui analyse_mode_ui analysis`。AnalysisState 由 DocumentSession 持有，面板不写模型；输入随清单保存，结果 / 缓存仅在内存，CanvasTool 释放时才提交分析坐标，Esc 取消。当前地图的 Script 草稿必须由用户应用或放弃后才能分析。交付运行完整 `./tools/verify.sh --native`；10 个路线点的 40×30 / 100×100 性能单独测量，不与验证并行。

analysis_ui 的返工回归还覆盖拖动时按右键、未提交 PD / 风险代价跨真实地图页签、草稿下全部路线操作的原子拒绝、空路线与未选终点、过期输入点命中及原生像素、规则类型组合耗尽，以及 1440×900 / 960×600 下含五标签合并行的七列可视范围。耗时 / 步数另用 0–99999 的代表值和边界值核对单元格文本误差、完整 tooltip 与实际字体宽度，防止大数值精度丢失或截断。

动态核心局部验证用 `./tools/verify.sh analysis_dynamic analysis`，原 analysis 断言保持不变。默认验证包含新 headless 套件。动态界面局部验证为 `./tools/verify.sh --native analysis_ui`；交付运行完整 `--native`。运行前确认屏幕未锁定，测试只激活自身窗口，临时项目及设置由 UIFixture 清理，不打开浏览器。

动态分析的规模 / 质量测量必须顺序运行，且不与 verify 并行。使用 `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s res://tools/measure_analysis_dynamic.gd -- benchmark small medium`，将 small / large 与 low / medium / high 组合为六次独立进程；`-- quality` 顺序测量 50 张 30×20 地图的三档质量。测量夹具的地图、RNG 种子和消费顺序与计划探针一致，自动时限应为 136 / 396 tick。产物写入 `.godot/analyse-phase-4a/`，记录 revision、源码哈希、各阶段耗时、修正轮数、内存与最长分步；macOS 可在命令前加 `/usr/bin/time -l` 记录最大 RSS。不要用探针数据代替实现测量，不打开浏览器、不写真实设置、不关闭用户编辑器。

分析设置局部验证：`./tools/verify.sh --native analysis_settings analysis_settings_ui project_storage editor_state analysis_ui`。清单边界只接受 JSON 结构，不提前修复语义；测试使用可写临时项目，写盘失败用临时目录权限模拟后立即恢复，不修改真实用户设置。原 `analysis` / `analysis_dynamic` 的既有断言不因持久化改变。

时间链局部验证：`./tools/verify.sh --native analysis_timeline_ui analyse_mode_ui analysis_ui analysis_settings_ui`。新套件独立驱动真实内核，比较动作完成前后及中间时刻的入侵者、守卫位置 / 视野、摄像头、剩余墙格和门状态，再用真实条目点击、滑块拖动与原生像素核对画布。测试只读截图内存，不输出截图；项目和设置均为临时目录。旧 Analyse 测试中的模型编辑先切回 2D，再回 Analyse 核对失效 / 取消，原核心与设置套件断言保持不变。断点与完整显示轨迹不进设置快照，不能为了回放去修改仿真内核或写入项目。交付运行完整 `./tools/verify.sh --native`，运行前确认屏幕未锁定。


## analyse-polish 分档与验证

低档由 AnalysisCorridor 从预演按 PD 加权累计覆盖次数，提出静态最快路线与覆盖 / 已用格惩罚路线。走廊按半径与路线数逐步收窄；DynamicCosts 的 locations / slots 及 TemporalSearch 的状态索引只为域内数据分配代价表与时间层表。不要用全图数组再把域外值置零代替紧凑存储。全图规模上限内的中档保留原候选顺序和复核流程；只有超限中档使用宽走廊，修正也使用同一搜索域。高档继承中档全图或宽走廊候选，再按真实发现 / 偏差来源覆盖范围和已提案格加罚，每轮最多五次续路搜索，去重后复核；不能靠重复候选满足多样性。

局部验证 `./tools/verify.sh --native analysis_polish analysis_polish_ui analysis_dynamic analysis_ui analysis_timeline_ui`；分析由专用工作线程运行，主线程每帧只读一次锁内状态快照。分析核心只用 overlay 快照、构造后只读的登记表与任务私有数据；禁止场景树、Node / Control、主线程专用调用及可变静态状态。随状态、标签、帧或格子数量增长的循环仍按固定间隔调用 `checkpoint()`（同文件惯例为每 256 项），目的是及时响应取消；工作线程连续用大预算驱动，按步测试仍保留 12 ms 的预算口径和单次内核初始化 / 推进例外。清空标签（R4）与插入等待（N13）的经验仍要求检查循环内部，不能仅在外部检查取消。静态与动态任务共用唯一的 AnalysisCooperativeSearch；SceneAnalysis.analyse / custom_route 的同步入口也驱动同一任务，AnalysisSearch 只保留共用堆与路径重建。静态正确性由 `analysis` 套件的独立动作穷举和真实内核回放验证，不再维护两版实现对拍。分析结果、时间链、断点与轨迹的已有真实性断言保留；新低档不与旧中档共用候选池，跨档复核序号只在旧中档到高档之间比较。界面通过真实控件与 native 像素检查过期灰显和恢复，不在默认测试中输出截图。

测量在空闲机器上顺序执行，不与验证并行。`tools/measure_analysis_dynamic.gd -- quality --levels=low,medium` 使用原 50 图及 seed 20261127，报告成功率、平均 PD、平均用时与每图分项；`--levels=medium` 可采集旧中档基线。可选 `--snapshot-root=/absolute/path` 为每图 / 每档保存完整结果，`--output-dir=/absolute/path` 分离不同 revision 的产物。基准命令仍为 `-- benchmark small low` 等，另支持 `--time-limit=700` 检查 100×100 中档超限宽走廊。基线和新中档的完整快照逐图比较，质量门槛与基准时限见已确认计划。

阶段 2 的 `analysis_polish_high` 覆盖整片来源检测范围惩罚、候选注释去重、真实追击的多续路修正与轮数预算，以及固定会追人地图集。原超限高档的“跳过时间搜索”断言按 N11 改为使用中档宽走廊；上限内中档的完整快照仍必须与 d86aebe 逐字节比较。`tools/measure_analysis_dynamic.gd -- chasing --levels=medium,high` 使用独立固定 seed 20261130 的 30 张 30×20 图，每张含一个定点和两个巡逻守卫，均会追击与记忆。该追击集保留为非门槛报告；阶段 2b 的门槛改为下述独立密守卫抓捕集的逐图目标比较。

阶段 2b 局部验证仍使用 `analysis_polish_high`：最窄高档走廊与中档相同的回退和提示、两次复制前强制让出与取消、密守卫抓捕夹具和按目标比较。高档预算断言引用 HIGH_* 常量，不把未选参数引入设置、界面或导出。选定的 H2 为 8 / 5 / 5 / 5，宽度仍按 8000 万标签规模缩减；N13 的极长插入等待单帧问题未在本阶段修改。

`tools/measure_analysis_dynamic.gd -- dense-tuning --levels=medium,high` 使用 seed 20261201；`-- dense-acceptance --levels=medium,high` 使用 seed 20261202，二者均为 30 张 30×20、房间间隔 6、六名巡逻追击守卫、三摄像头、blue 抓捕，时限自动。H0–H3 仅在临时副本中按计划各运行一次调参和 40×30 基准；按四类改进图数之和、平均耗时和 600 秒过滤选定，选定后不再改。独立验收集只能在选定后运行一次，不能用其结果调参。

比较键直接来自 AnalysisObjective.measured（最脆弱沿用及时事件 / PI 目标），输出更好、相同、更差、高档独有、中档独有和均无路线的逐图清单，以及 tick / PD / PI 变化。验收不允许任何类别任何地图变差，至少一类改进比例达 15%；高档自动时限基准为 40×30 ≤10 分钟、100×100 ≤60 分钟，内存 ≤1.5 GB、普通步骤 ≤12 ms。工具分别记录 max_analysis_step_phase、max_step_phase 与内核初始化 / 推进；测量顺序写入日志，长时间测量检查屏幕未锁定，不与验证并行。未达门槛按 AC-P16 停下，不换集合、调参或修改门槛。


## analyse-thread 验证与测量

`./tools/verify.sh --native analysis_thread analysis_thread_ui analysis_ui` 覆盖完整结果比较、快照隔离、请求式取消、立即重启、各取消入口的一秒回收，以及真实应用退出子进程。UI 测试在需要结果时用 UIFixture.analysis_done 等待异步完成，不把按钮释放后的固定帧数当作完成；原结果与交互断言保留。analysis_ui 记录请求到 join 的保守上界，退出测试检查进程码和全部警告 / 错误输出。

大批逐字节验收单独顺序运行，不放进默认快套件的时限：

```sh
godot --headless --path . -s res://tools/verify_analysis_worker.gd -- quality /absolute/path/quality
godot --headless --path . -s res://tools/verify_analysis_worker.gd -- high /absolute/path/high
godot --headless --path . -s res://tools/verify_analysis_worker.gd -- extras /absolute/path/extras
# 原生命令，使用临时项目 / 设置，不写用户项目或真实设置。
godot --path . -s res://tools/measure_analysis_editor.gd -- small high /absolute/path/editor-small-high.json
godot --path . -s res://tools/measure_analysis_editor.gd -- large medium /absolute/path/editor-large-medium.json
```

完整结果包括事件、轨迹、复核与诊断，使用 AnalysisResultWriter 的固定键序编码对拍；不排除任何结果字段。性能工具记录任务墙钟时间，以及分析期间逐帧处理的最大值、中位数和 P95：从 process_frame 开始，到最高 process_priority 的采样节点排入的 deferred 标记结束，覆盖 Controller、面板、画布与已排队的延后回调，不包含 RenderingServer 同步 / 图形驱动等待或帧限睡眠。Godot 的 Performance.TIME_PROCESS 是按秒发布的含渲染耗时峰值，不能逐帧采样后当成帧分布。命令行基准仍使用 measure_analysis_dynamic.gd；以同一 revision、同一机器顺序运行并记录源码哈希。native 与测量前确认屏幕未锁定，不与 verify 并行。分析计算中保持静态登记表只读；RegEx 编译后仅并发 search，不允许后台重新 compile / clear；新增共享可变数据必须加 Mutex 或改为线程私有。SceneDocument / SceneNode 的冻结与事务约定不因线程改变。
