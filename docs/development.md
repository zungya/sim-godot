# 开发与验证

[返回 README](../README.md) · [架构与目录](architecture.md) · [后续规划](roadmap.md)

后续实现遵循项目根目录的 [AGENTS.md 开发约定](../AGENTS.md)，新增节点和属性必须完整接入文本、Inspector、校验与持久化。

## 重构阶段 8

当前应用全面使用 `SceneDocument`、[EditorContext](../editor/state/editor_context.gd)、[ProjectController](../editor/controllers/project_controller.gd) 和 `ProjectStorage`。Workspace 只负责组装；各面板自行绑定 context。Inspector 按注册表生成属性行，画布笔划与文本应用经过事务并可撤销。旧核心模块及 v1 工作区 fixture 已删除。下面仍有旧实现的扩展说明，最终文档整理属于阶段 9；重构期间以 [design.md](refactor/design.md) 与 [phases.md](refactor/phases.md) 为准。

运行 `./tools/verify.sh --native` 验证本阶段全部套件。UI / 集成检查使用公共 API 与真实输入，保留竖切 `workspace_slice`；不输出截图。迁移覆盖见 [阶段 4 报告](refactor/reports/phase-4.md)，损坏恢复与诊断验证见 [阶段 5 报告](refactor/reports/phase-5.md)，工具拆分与 Y1–Y6 回归见 [阶段 6 报告](refactor/reports/phase-6.md)，动作、快捷键及 Z1–Z4 回归见 [阶段 7 报告](refactor/reports/phase-7.md)，导出与 schema 见 [阶段 8 报告](refactor/reports/phase-8.md)。

F5 预览通过 controller 创建 v2 文档，默认项目根目录是 `user://workspace_preview_v2`；自动测试覆盖为临时目录，不向仓库 fixture 保存。正常与损坏文档均可编辑 Script 草稿；损坏文档使用整场景磁盘原文叠加草稿修复，放弃恢复原文。Validation 显示项目及当前场景诊断，按节点分组并定位；底图加载失败保留有效文档与网格。

画布工具集中在 [CanvasTools](../editor/ui/canvas/tools/canvas_tools.gd) 注册，新增工具只需子类与登记项；按钮、名称、可用范围和默认规则由注册表提供。MapView 负责相机、输入路由和提示，工具负责手势；校准工具把结果回调给窗口，由窗口事务修改私有草稿。

菜单、工具栏、Script 操作按钮与快捷键共享 [EditorActions](../editor/state/editor_actions.gd)。Workspace 注册项目 / 文档 / 视图 / 工具动作，Application 注册关闭与退出；仅 EditorActions 分派快捷键。文本框保留自己的撤销，模态窗口阻断全局动作，窗口显示动作在项目管理页也可用。

Scene → Export Scene 或 Mod+E 导出当前有效场景为 `.simscene.json`。导出前应用当前场景的草稿，失败则中止；导出不保存项目。文件仅包含模拟数据，格式见 [design.md 第 15 节](refactor/design.md#15-场景导出对外契约)。命令行读取磁盘项目，可列出场景或按 uid / 唯一名称导出；schema 工具加 `--no-header` 后标准输出是可直接解析的 JSON。

```sh
godot --headless --path . -s res://tools/export_scene.gd -- /absolute/project
godot --headless --path . -s res://tools/export_scene.gd -- /absolute/project scene-uid /absolute/output.simscene.json
godot --headless --no-header --path . -s res://tools/dump_schema.gd > schema.json
```

## 修改入口

| 修改内容 | 入口 |
| --- | --- |
| F5 的快速工作区、测试底图与默认网格 | [workspace_preview.gd/.tscn](../tests/scenes/workspace_preview.tscn)、[底图说明](../tests/fixtures/workspace/README.md) |
| 项目管理与工作区导航 | [application.gd/.tscn](../editor/application.tscn)、[ui/project](../editor/ui/project/project_manager.tscn) |
| 项目内文档状态、事务、选择与撤销历史 | [editor_context.gd](../editor/state/editor_context.gd)、[workspace.gd](../editor/workspace.gd) |
| 节点文本模式、严格 JSON、属性范围与跨节点验证 | [node_types.gd](../editor/core/scene/node_types.gd)、[node_codec.gd](../editor/core/scene/node_codec.gd)、[scene_rules.gd](../editor/core/scene/scene_rules.gd) |
| 文本草稿、保存基线、修改标记与来源冲突 | [document_session.gd](../editor/state/document_session.gd)、[source_drafts.gd](../editor/state/source_drafts.gd) |
| Script 绑定、防抖、应用与放弃 | [script_controller.gd](../editor/controllers/script_controller.gd) |
| 项目清单、逐节点文件、底图复制与外部修改检测 | [project_storage.gd](../editor/core/project/project_storage.gd)、[project_controller.gd](../editor/controllers/project_controller.gd) |
| 节点 CodeEdit、行号与操作按钮 | [node_script_panel.gd/.tscn](../editor/ui/scene/node_script_panel.tscn) |
| Output 日志、实时诊断、筛选与点击定位 | [output_panel.gd/.tscn](../editor/ui/panels/output_panel.tscn) |
| 地图页签、创建入口 | [viewport_workspace.gd/.tscn](../editor/ui/workspace/viewport_workspace.tscn) |
| 顶部 2D / Script 模式、中心常驻实例与底部分栏 | [viewport_workspace.gd/.tscn](../editor/ui/workspace/viewport_workspace.tscn)、[menubar_panel.gd/.tscn](../editor/ui/panels/menubar_panel.tscn)、[bottom_dock.tscn](../editor/ui/docks/bottom_dock.tscn) |
| 场景分类、眼睛按钮与父子显隐 | [scene_tree_panel.gd](../editor/ui/panels/scene_tree_panel.gd)、[scene_document.gd](../editor/core/scene/scene_document.gd) |
| 树节点右键、类型子节点、删除地图、修改网格行列 | 同上及 [workspace.gd](../editor/workspace.gd)、[grid_size_dialog](../editor/ui/workspace/grid_size_dialog.tscn) |
| Terrain 编辑操作 | [scene_ops.gd](../editor/core/scene/scene_ops.gd)、[editor_context.gd](../editor/state/editor_context.gd) |
| Terrain 条件页签与预设种类选择 | [terrain_panel](../editor/ui/terrain/terrain_panel.tscn)、[terrain_preset_card](../editor/ui/terrain/terrain_preset_card.tscn)、[dock_tabs.gd](../editor/ui/components/dock_tabs.gd) |
| Terrain 坐标集合、工具输入与选区多边形 | [terrain_rules.gd](../editor/core/terrain/terrain_rules.gd)、[terrain_geometry.gd](../editor/core/terrain/terrain_geometry.gd)、[terrain_paint_tool.gd](../editor/ui/canvas/tools/terrain_paint_tool.gd)、[map_view.gd](../editor/ui/canvas/map_view.gd)、[map_scene.gd](../editor/ui/canvas/map_scene.gd)、[toolbar_panel](../editor/ui/panels/toolbar_panel.tscn) |
| 通用 Inspector、RGB 选色与碰撞位 UI | [inspector_property_row](../editor/ui/components/inspector_property_row.tscn)、[inspector_property_group](../editor/ui/components/inspector_property_group.tscn)、[rgb_color_editor](../editor/ui/components/rgb_color_editor.tscn)、[collision_mask_editor](../editor/ui/components/collision_mask_editor.tscn)、[inspector_panel.gd](../editor/ui/panels/inspector_panel.gd) |
| Terrain 同层占位、操作拒绝与提示 | [terrain_rules.gd](../editor/core/terrain/terrain_rules.gd)、[scene_rules.gd](../editor/core/scene/scene_rules.gd)、[terrain_paint_tool.gd](../editor/ui/canvas/tools/terrain_paint_tool.gd) |
| 地形默认属性与各种类预设 | [terrain_presets.gd](../editor/core/terrain/terrain_presets.gd) |
| 地图概览 | [map_overview_panel.gd/.tscn](../editor/ui/panels/map_overview_panel.tscn) |
| 底图选项、校准表单和按钮状态 | [new_map_dialog](../editor/ui/workspace/new_map_dialog.tscn)、[grid_init_window](../editor/ui/workspace/grid_init_window.tscn) |
| 共用画布、相机与坐标尺 | [ui/canvas](../editor/ui/canvas/map_view.tscn) 及对应脚本 |
| 图片格式兼容、网格计算、数据校验 | [core](../editor/core/map/grid_calibration.gd) |
| 颜色、字体、控件样式 | [editor_theme.tres](../editor/ui/editor_theme.tres)、[editor_style.gd](../editor/ui/editor_style.gd) |
| 停靠区与内容面板 | `editor/ui/docks/`、`editor/ui/panels/`、`editor/ui/components/` |

静态布局优先修改 `.tscn`，使控件在 Godot 场景树中可编辑。共用画布由工作区和校准窗口直接实例化，长度计算集中在 `GridCalibration`，避免两套窗口实现不同的输入、渲染或比例计算。

中心布局保持 `ViewportSplit/MainWorkspace` 下的两个常驻实例：`CanvasWorkspace(Toolbar + MapView)` 与 `NodeScriptPanel`，通过顶部 2D / Script 模式互斥显示。切换仅更新可见性与焦点；不使用 `queue_free`、重复实例化、`set_process(false)` 或 `PROCESS_MODE_DISABLED` 切换中心工作区。隐藏画布保留地图、纹理和相机，并继续 process 与 resize 处理；进入 Script 时先取消未完成手势，再通过隐藏控件和输入可见性检查阻断画布输入。Script 中的 G / C / Home 由动作作用域阻断；菜单只显示动作快捷键，不参与分派。

底部 Dock 独立于中心模式，保留 Output、Validation、Map overview 三个常驻页以及条件 Terrain 页。Script 与 Output 可同时显示；切模式不得自动改变底部高度、页签或折叠状态。修改布局时检查中心编辑区覆盖范围、画布实例 / 纹理 / 相机保留、隐藏画布输入、Script 中 resize、切地图后的文档绑定，以及删除最后地图和关闭项目后的 2D 状态。项目管理页与整个项目区域的导航仍可按应用生命周期停止隐藏页面处理。

资源移动时保留 `.gd.uid`，更新场景、测试与文档引用，重新导入后检查全部资源。外部修改用户项目后返回应用窗口会触发内容指纹检查：干净项目重新载入，存在未保存内容时只报告冲突并保留当前修改。项目格式与编辑规范由 `.editorconfig` 管理；生成缓存和检查日志放在被忽略的 `.godot/` 内。

## 新增 terrain 属性的修改顺序

1. 在 `core/terrain/terrain_presets.gd` 中补充共同默认值或特定种类的覆盖值。
2. 在 `TerrainRegion.set_attribute` 中定义取值范围、类型与需要的数据校验；调用必须携带当前地图。同时更新 SceneCodec 的属性字段集合、编码 / 解码和验证，使 Inspector 与文本接受同一组数据。
3. 在 `ui/terrain/terrain_inspector.tscn` 中编排控件，并在相邻脚本中绑定值、控件禁用状态和属性信号。
4. 需要影响其他面板或处理拒绝结果时，在 `TerrainController` 中协调；需要改变画面时，在 `MapScene` 中读取模型。坐标编辑过程由 `TerrainCanvasTool` 管理。
5. 用 inspector / occupancy / editing 验证脚本覆盖不同节点与种类的属性隔离、拒绝后的状态恢复；补齐 scene_codec / project_store / scene_documents 的往返保存、文本应用及非法字段测试。静态布局修改以资源检查和原生截图确认。

代码中的公共方法是跨模块入口，回调和内部状态以 `_` 开头。添加纯计算规则放在 `core`；窗口流程放在对应场景脚本；只有操作确实需要跨面板协调时才增加 controller。

## 节点模式与持久化扩展约定

今后新增每一种节点、属性或引用，都必须提供对应文本定义，并保持有效模型、Inspector 和保存文件一致。场景树负责创建和身份结构；节点文本只能修改当前 schema 接受的属性。用户项目的 `.simnode.json` 与编辑器自身的 `.gd` / `.tscn` 分属不同层次，避免把代码资源路径作为场景数据的节点身份。

1. 在 MapLayers 中登记新增类型 / 分类；确需新身份或父子规则时，同时更新 SceneCodec 的节点枚举、类型与关系约束。稳定 ID 独立于显示名称，地图继续使用稳定 UUID。
2. 在 SceneCodec 补齐 `encode_node`、文档必需 / 可选字段、类型 / 范围 / 引用校验和模型转换。字段不得只在运行时字典出现；未知字段保持拒绝，新增格式不兼容时明确增加版本并设计迁移。
3. 增加 Inspector 控件或节点专用面板，使读值、提交、拒绝恢复、显隐等操作通过模型入口同步；Model / Inspector 改动调用 `mark_map_changed`，由 SceneDocumentController / Session 更新文本与诊断。UI 面板不直接写文件或拥有文本草稿。
4. 编辑文本走 session 草稿 → codec 候选副本 → 完整关系验证 → controller 提交。多节点关联修改在 `compile_scene` 统一校验，失败保持原模型。已有草稿与随后 Inspector 更改不一致时必须保留 `SOURCE_CONFLICT` 提示，不能静默合并覆盖。
5. 新资源引用由 ProjectStore 定义复制、相对路径、内容验证和指纹跟踪；清单提交前不得覆盖当前清单引用的节点版本。写入或外部修改失败保留有效模型、草稿和磁盘基线。
6. 每项新增能力提供往返测试：模型 → 节点文本 → 模型、项目保存 → 重新打开、Inspector → Script 与 Script → Inspector。补齐非法类型 / 范围 / 引用、失败不修改、草稿冲突、跨地图隔离等实际边界，按需要验证原生输入与布局。

SceneCodec 在 Godot JSON 解析前做严格词法检查；Godot 自身的 JSON 解析与规范存在宽松差异，参见 [JSON 官方文档](https://docs.godotengine.org/en/stable/classes/class_json.html)。不要绕过 codec 直接用 `JSON.parse_string` 的结果替换有效场景。

正常编辑时，**放弃文本修改** 的基线是当前有效 Inspector 数据；损坏场景恢复模式的基线是该节点最初磁盘原文，可能仍有错误。恢复模式须保留整张场景原文并联合校验，不可将恢复用模型序列化后代替有效依赖节点的原始数据。全项目 **Revert / 重新读取文件** 的基线是磁盘清单。关闭项目或退出需先完成应用的保存 / 放弃 / 取消决定，保存失败不得继续关闭。诊断作为当前状态保存，不能随清空 Output 活动日志一起删除。

ProjectStore 保留旧 revision 与未使用资产，当前不进行垃圾回收。项目清单只引用当前版本；新增清理流程前必须明确保留策略和在失败 / 外部修改情况下的行为，不能直接删除未被当前清单引用的文件。当前文本是场景描述数据，不能将“属性验证已通过”当作模拟运行已经实现。

## 统一检查

项目根目录运行：

```sh
./tools/verify.sh                            # 全部 headless 检查，并行运行
./tools/verify.sh scene_model editor_state   # 只运行指定的检查
./tools/verify.sh --native                   # 另外运行所选检查的桌面窗口版本
./tools/verify.sh --native --display         # 再加上窗口模式切换检查
```

[verify.sh](../tools/verify.sh) 先导入资源，再并行运行 headless 检查（并行数可用 `SIM_FRONT_JOBS` 设置）；给出检查名时只运行这些检查。单个检查超过 `SIM_FRONT_TIMEOUT` 秒（默认 120）没有结果会被终止并记为失败，断言失败或运行 / 脚本报错时，该检查立即结束并打印失败项或出错位置；20 秒内没有任何进展的检查也会自行结束，时间上限只是最后的保险。`--display` 运行窗口模式切换检查，窗口会反复进入全屏，只在修改窗口控制或显示设置时需要。`--native` 额外运行所选检查的桌面窗口版本，会创建临时窗口，并移动鼠标验证原生树按钮、右键菜单、地形预设、单元格选区、检查器、同层占位、节点文本 UI 和文档保存流程，需要桌面环境。脚本可以从其他工作目录调用，自动定位项目根目录。

可执行程序优先使用 `SIM_FRONT_GODOT`，其次使用 PATH 中的 `godot`；macOS 还会查找默认安装位置：

```sh
SIM_FRONT_GODOT="/Applications/Godot.app/Contents/MacOS/Godot" ./tools/verify.sh
```

逐组日志写入 `.godot/verification/`，同名检查覆盖上次日志。导入失败时停止；测试失败时继续完成其他检查，最后返回非零。即使 Godot 退出码为 0，日志出现 `SCRIPT ERROR:` 或 `ERROR:` 也视为失败。当前验证环境为 Godot 4.7.2 / macOS / Forward+。

## 检查范围与单项运行

以下命令中的 `godot` 代表 Godot 可执行程序。针对局部修改可以单独运行：

```sh
godot --headless --editor --path . --import --quit
godot --headless --path . -s res://tests/verify_project.gd
godot --headless --path . -s res://tests/verify_map_tabs.gd
godot --path . -s res://tests/verify_grid_calibration.gd -- --native
godot --headless --path . -s res://tests/verify_scene_documents.gd
godot --path . -s res://tests/verify_node_document_ui.gd -- --native
```

| 检查 | 覆盖 |
| --- | --- |
| [verify_headless.gd](../tests/verify_headless.gd) | 图标、像素 / 米比例、向上取整、10,000 边界、无效数值 |
| [verify_project.gd](../tests/verify_project.gd) | 全部资源与脚本、场景配置、节点路径和打包、文件筛选、停靠页签 |
| [verify_display.gd](../tests/verify_display.gd) | 十种屏幕比例、缩放后的格子坐标、窗口预设、分栏保持 |
| [verify_project_manager.gd](../tests/verify_project_manager.gd) | 项目目录操作、导航、创建入口、实际空项目保存和布局 |
| [verify_basemap_loader.gd](../tests/verify_basemap_loader.gd) | 文件签名、错误后缀、PNG 透明调色板 / 16 位灰度、macOS AVIF 解码、源文件不变、临时文件清理 |
| [verify_grid_calibration.gd](../tests/verify_grid_calibration.gd) | 底图导入、共享画布、平台修饰键、滚轮与手势、画布外释放、测量、长度与数量限制、预览、重画、图片偏移、确认与取消 |
| [verify_grid_window_layout.gd](../tests/verify_grid_window_layout.gd) | 固定表单、图片与窗口尺寸解耦、小图放大、原图比例、桌面默认尺寸与高分屏缩放 |
| [verify_map_tabs.gd](../tests/verify_map_tabs.gd) | 连续添加、取消保留旧图、同名编号、页签与信息入口、各地图视图和修改标记、画布外提示栏、项目关闭与重开 |
| [verify_workspace_preview.gd](../tests/verify_workspace_preview.gd) | 默认启动路径、example 底图与预设网格、面板联动、继续添加地图、返回与重开、错误配置回退、文件不变 |
| [verify_scene_layers.gd](../tests/verify_scene_layers.gd) | 分类顺序、眼睛按钮、网格联动、父子显隐、未来对象行、筛选与选择保留、地图间独立状态；原生鼠标输入及底图 / 测量线渲染像素 |
| [verify_scene_context.gd](../tests/verify_scene_context.gd) | 限定节点与菜单内容、类型子节点、显隐继承、重复编号与筛选、行列输入及上限、取消与面板同步、跨地图回调防护、删除后的页签 / 视角 / 空工作区、原图不变 |
| [verify_terrain_panel.gd](../tests/verify_terrain_panel.gd) | Terrain 条件页签、自动展开与返回、三种色块、鼠标单选 / 切换 / 取消、＋预留、各节点和地图的选择隔离、种类绑定、大小窗口布局；原生颜色与截图 |
| [verify_terrain_editing.gd](../tests/verify_terrain_editing.gd) | 512 种格子拓扑、10,000 格边界、加载前及卸载后的涂选 / 框选 / 擦除、选区计数与预览 / 取消同步、相机优先、群与地图隔离、可见性、三种地形的加载 / 切换 / 卸载、原生颜色与提示栏布局 |
| [verify_terrain_shapes.gd](../tests/verify_terrain_shapes.gd) | 直线各方向与端点、空心矩形 / 退化形状 / 网格边界、固定起点预览替换、Esc / 相机取消、同层整次拒绝与内部占位、Inspector / 文本同步、本地保存往返和原生工具栏布局 |
| [verify_terrain_inspector.gd](../tests/verify_terrain_inspector.gd) | 各种类的 Layer / Mask / 单元格地形摧毁默认值、组合属性隔离、种类切换与卸载恢复、名称、坐标折叠与更新、显隐双向同步、RGB 与透明度、Layer / Mask 32 位、Priority、摧毁参数和事件引用空菜单 / 选取 / 清除 / 类型与地图限制、筛选、跨地图状态及原生颜色和布局 |
| [verify_terrain_occupancy.gd](../tests/verify_terrain_occupancy.gd) | Layer 位交集、第 32 位、种类与节点身份、隐藏 / 透明 / Mask / Priority、未加载选区、整笔划与矩形拒绝、加载 / 切换 / 改 Layer 的状态回滚、释放占位、缓存种类属性、网格外保留坐标、地图隔离及提示栏 |
| [verify_node_document_ui.gd](../tests/verify_node_document_ui.gd) | CodeEdit 行号 / 光标保持、程序绑定不产生编辑信号、错误行、日志清空保留诊断、筛选、点击定位信号、节点错误颜色不受显隐影响；中心 Script / 2D 模式、画布常驻与输入隔离、独立 Output、原生大小窗口布局 |
| [verify_scene_documents.gd](../tests/verify_scene_documents.gd) | 真实应用中的 Inspector / 文本双向同步、草稿验证 / 应用 / 放弃、保存及重新打开、所有地图修改标记、Output 定位、未保存关闭决定、全项目 Revert、外部修改冲突与损坏源文本恢复 |
| [verify_document_edgecases.gd](../tests/verify_document_edgecases.gd) | 图片尺寸 Apply 拒绝、非当前地图的显隐与保存状态、损坏节点不被漏存、恢复模式全原文保留 / 放弃 / 修复、外部变化时干净项目自动重读和脏项目保留、删除损坏场景后的诊断退出 |

原生模式运行校准、窗口布局、地图页签、场景显隐、右键菜单和显示检查；校准、场景显隐、右键菜单与显示脚本需附加 `-- --native`。校准检查通过 Window 输入路由发送鼠标事件，验证相机变换与坐标；原生模式还检查独立操作系统窗口 ID，并读取渲染像素验证网格内黑底、外侧灰蓝底和图片裁切。场景显隐在 headless 下验证按钮动作信号，在原生模式下移动鼠标并发送按下 / 松开输入，再检查底图和测量线的显示结果。右键菜单在 headless 下补充树的选中位置信号，原生模式验证真实鼠标位置与右键输入；动作与表单通过信号检查路由及数据结果。页签的信息入口通过按钮信号验证路由，真实鼠标悬停与点击可结合人工检查。

地形预设检查通过 Window 鼠标输入验证卡片选择。原生模式同样附加 `-- --native`，将不同尺寸的布局截图写入 `.godot/previews/terrain-panel-1440.png` 和 `terrain-panel-960.png`，并校验实际色块像素。

地形编辑检查同样使用 Window 输入路由，原生截图位于 `.godot/previews/terrain-selection-1440.png` 和 `terrain-selection-960.png`，包含地形颜色、分离选区和内部空洞。检查读取三种颜色、取消后的纯选区、取消后离开节点的空画布、已加载但未选中群的原色、空洞和边缘像素。

直线与矩形边缘的单项检查为 `verify_terrain_shapes.gd`，原生模式附加 `-- --native`。截图位于 `.godot/previews/terrain-shapes-1440.png` 和 `terrain-shapes-960.png`；验证两个工具的真实输入、预览替换、取消、占位拒绝与保存往返。

地形检查器的原生模式附加 `-- --native`。截图为 `.godot/previews/terrain-inspector-1440.png`、`terrain-inspector-960.png` 和 `terrain-inspector-rgb.png`；验证修改后的颜色与透明度实际绘制到画布，同时确认库卡片及新节点保持默认模板。

摧毁分组的原生截图为 `.godot/previews/terrain-destory-empty.png`、`terrain-destory-1440.png` 和 `terrain-destory-960.png`，覆盖空引用菜单、完整展开及窄窗口布局。

同层占位检查在模型层和真实 Window 输入层分别验证，原生模式附加 `-- --native`。失败操作检查数据、版本、修改标记、库单选和检查器位按钮保持原值，成功操作检查释放与跨层 / 跨地图重叠。原生提示栏截图为 `.godot/previews/terrain-conflict-1440.png` 和 `terrain-conflict-960.png`。

统一原生检查包含节点文本 UI 与文档集成。节点文本 UI 的单项原生模式附加 `-- --native`，生成 `.godot/previews/node-script-1440.png`、`node-script-960.png` 和 `node-output-1440.png`，验证中心 Script 操作按钮、编辑高度与错误颜色，确认底部 Output 可同时显示；切回 2D 时检查画布实例、纹理、相机与尺寸处理保留，底部布局独立。此单项原生检查可用上面的命令运行。

格式检查可只读验证具体图片：

```sh
godot --headless --path . -s res://tests/verify_basemap_loader.gd -- --image=/absolute/image.png
```

持久化与文档集成检查在临时用户目录创建项目并在结束时清理；格式、校准等检查的图片同样使用临时目录。快速开发入口使用 `tests/fixtures/workspace/example.png`。正常应用入口仍从项目管理页开始，不注入测试地图。macOS 的兼容解码依赖系统自带 `/usr/bin/sips`，不修改源文件。

## 开发工具

### 场景树与图标

[dump_tree.gd](../tools/dump_tree.gd) 默认输出应用入口的静态场景树，不运行应用；可指定其他 PackedScene。它适合核对场景拆分和节点路径：

```sh
godot --headless --path . -s res://tools/dump_tree.gd
godot --headless --path . -s res://tools/dump_tree.gd -- --scene=res://editor/application.tscn
godot --headless --path . -s res://tools/dump_tree.gd -- --scene=res://editor/workspace.tscn
```

[icon_sheet.gd](../tools/icon_sheet.gd) 输出图标总览到 `user://previews/icons.png`：

```sh
godot --headless --path . -s res://tools/icon_sheet.gd
```

### 渲染截图

[shot_scene.gd](../tools/shot_scene.gd) 需要桌面渲染环境。它读取调用者指定的图片，不写入项目内容。默认输出到 `user://previews/workspace.png`；`user://` 是 Godot 应用数据目录，可在编辑器中通过 Open User Data Folder 查看。

```sh
godot --path . -s res://tools/shot_scene.gd -- --startup --size=1440x900 --output=/tmp/workspace-preview.png
godot --path . -s res://tools/shot_scene.gd -- --app --size=1440x900 --output=/tmp/project-manager.png
godot --path . -s res://tools/shot_scene.gd -- --app --project=/absolute/project/folder --new-map-dialog --output=/tmp/map-options.png
godot --path . -s res://tools/shot_scene.gd -- --image=/absolute/floor-plan.png --output=/tmp/calibration-initial.png
godot --path . -s res://tools/shot_scene.gd -- --image=/absolute/floor-plan.png --measure=100,100,500,100 --real-length=20 --cell-length=1 --output=/tmp/calibration-grid.png
```

| 参数 | 含义 |
| --- | --- |
| `--startup` | 按当前默认启动场景截取开发工作区与 example 网格 |
| `--app` / `--project=路径` | 完整应用 / 打开已有项目目录 |
| `--create-dialog` / `--new-map-dialog` | 项目创建表单 / 底图选项 |
| `--image=路径` | 截取原生初始化窗口；没有项目时用图片所在目录作只读预览项目 |
| `--measure=x1,y1,x2,y2` | 原图像素端点，仅用于开发截图 |
| `--real-length=米` / `--cell-length=米` | 实际长度与格长，格长默认 1 |
| `--image-offset=x,y` | 图片偏移，单位为图片像素 |
| `--commit-grid` | 截取确认后的主画布 |
| `--size=宽x高` / `--focus` | 主窗口尺寸 / 专注模式 |
| `--output=路径` | PNG 输出路径，父目录需已存在 |

## 场景维护约定

- 自动换行 Label 设置正的最小宽度，避免容器宽度计算异常。
- 有 Tooltip 的控件允许接收鼠标输入。
- ScrollContainer 只保留一个直接 Control 子节点。
- ButtonGroup 使用 `resource_local_to_scene`，避免不同实例共用选中状态。
- 静态面板在场景中编辑；运行时只更新数据、动态页签和文件目录项。

外部修改后可重新加载已保存场景。先处理 Godot 编辑器中需要保留的未保存修改，避免缓存覆盖磁盘内容。
