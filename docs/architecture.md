# 架构

[返回项目首页](../README.md) · [开发与验证](development.md) · [场景格式](scene_format.md) · [后续规划](roadmap.md)

这份文档写给要读或要改编辑器代码的人。它说明模块怎么划分、每份状态归谁、一次编辑怎样流过系统，以及路径分析、仿真和 Python 端各自怎样运行。具体的修改步骤和验证方法见[开发与验证](development.md)，数据格式见[场景格式](scene_format.md)。

## 目录与依赖

```text
editor/
├── application.gd/.tscn           项目导航、关闭 / 退出 / 重新读取确认
├── workspace.gd/.tscn             组装根、对话框、动作注册、视图信号转接
├── core/
│   ├── scene/                    类型、不可变节点、文档、事务、规则、文本、导出
│   ├── project/                  清单、节点文件、资产导入、安全路径与指纹
│   ├── cells/                    格子目标、范围 / 形状、占位、角色视野与几何
│   ├── sim/                      独立运行世界、观测投影、协议状态机与 TCP 收发
│   ├── analysis/                 分析输入编解码、PD 规则、静态 / 动态搜索、内核复核与指标
│   ├── terrain/                  地形预设
│   ├── map/                      底图解码与校准计算
│   ├── settings/                 本机设置登记、表单校验与 user://settings.cfg
│   └── process/                  非阻塞管道的子进程与 SIGTERM 停止
├── state/                        编辑器上下文、会话、历史、草稿、诊断、纹理、动作
├── controllers/                  ProjectController、ScriptController、SimulationController、GatewayController、AnalysisController
└── ui/
    ├── canvas/                   MapView、MapScene、MapRuler
    │   └── tools/                CanvasTool、登记表及格子选区 / 测量 / 偏移工具
    ├── components/               属性行、属性分组、页签、颜色与掩码控件
    ├── panels/                   Inspector、树、文件、日志、校验、工具栏等面板
    ├── workspace/                常驻中心、地图页签、新建与校准窗口
    ├── terrain/                  种类库与预设卡片
    ├── scene/                    NodeScriptPanel
    ├── project/                  项目管理页
    ├── settings/                 设置窗口与按登记生成的设置行
    └── docks/                    左侧、Inspector 与 BottomDock
```

依赖方向：

- **core**：数据规则与文件服务，只依赖 core 和 Godot 的非 UI API。
- **state**：编辑器状态，依赖 core，不引用 Control。唯一的例外是 EditorActions 判断文本框焦点。
- **controllers**：协调公共流程，依赖 state 和 core，只使用 setup 时显式传入的面板公共接口。
- **ui**：绑定状态、显示数据并发出意图，面板之间不互相查找。
- Workspace 把各模块连起来，Application 管理导航。静态布局写在脚本旁边的 `.tscn` 里；跨模块不访问以 `_` 开头的私有成员。

**阅读顺序：** 先看 [application.tscn](../editor/application.tscn)、[workspace.tscn](../editor/workspace.tscn) 和 [viewport_workspace.tscn](../editor/ui/workspace/viewport_workspace.tscn) 了解界面组成；再看 [EditorContext](../editor/state/editor_context.gd)（编辑器状态的中心）、[SceneTransaction](../editor/core/scene/scene_transaction.gd)（所有模型修改的入口）和 `controllers/` 下的各个 controller；最后按功能看面板与工具。

## 场景模型

**SceneDocument 与 SceneNode：** [SceneDocument](../editor/core/scene/scene_document.gd) 是一张地图的场景，按稳定 id 保存 SceneNode（场景中的一个节点），场景 uid 为 UUID v4。固定节点按登记顺序排列，对象按插入顺序。节点持有 id、type、parent、props 和运行时的 revision；props 的键与类型登记完全一致。已提交的节点及其容器被冻结，不能原地修改：修改会生成新对象，撤销时换回原对象。

**类型登记：** [NodeTypes](../editor/core/scene/node_types.gd) 定义固定结构、对象类型、每种类型唯一允许的 parent，以及有序的 PropertySpec 列表。树的创建菜单、Inspector、NodeCodec（节点文本的编解码）、SceneExport（导出）和 schema 都读取这份登记。PropertySpec 描述一个属性：kind、默认值、范围、引用 targets、requires、sim 和界面提示。

- sim 决定属性是否导出；
- requires 决定条件属性是否启用和导出；
- 节点文本始终保留全部登记属性。

**在哪里校验：** 只在文本、文件 IO、事务和表单输入四个边界校验，边界以内信任模型。

- SceneRules 检查跨节点的约束：节点关系，单值、有序列表和信号 payload 的引用，同类型属性唯一值，数量上限，名称，校准，格子范围和占位。
- PropertySpec 检查属性自身的类型与范围。
- 未知字段一律拒绝。读取磁盘文件时，缺少的登记属性补默认值并报 warning；正常的文本草稿不补默认值。
- 开发阶段的不兼容变更升版本并明确拒绝旧版本，旧项目重建，没有迁移分支；同一版本内新增的属性仍允许在读取磁盘时补默认值。完整格式见[场景格式](scene_format.md)。

**一次编辑的流程：**

```mermaid
flowchart TD
    UI[Inspector / 画布工具 / Script 意图] --> Context[EditorContext.edit / apply_drafts]
    Context --> Transaction[SceneTransaction 候选副本]
    Transaction --> Rules[PropertySpec / SceneRules 校验]
    Rules -->|失败| Rejected[诊断与提示，模型保持不变]
    Rules -->|通过| Edit[SceneEdit / CommandHistory]
    Edit --> Document[SceneDocument 替换冻结节点]
    Document --> Signals[document_edited / documents_changed]
    Signals --> Panels[各面板按 changed_ids 自行更新]
```

SceneOps 把常用操作组合在一个事务里：显隐、改名、创建对象、地形种类、格子目标编辑和网格缩放。切换种类写入新预设，卸载只清空 kind；缩小网格时，同一事务删除所有登记 cells 属性中超出范围的格子。没有变化的操作不进历史，失败时不会只提交一部分。

## 状态归属

| 状态 | 唯一持有者 |
| --- | --- |
| 项目路径、文档列表、当前文档、上次保存顺序 | EditorContext |
| 有效模型 | DocumentSession.document |
| 选择 | DocumentSession.selection，经 context.select 修改 |
| 待创建状态（类型、父节点、已点击格子） | EditorContext.placement，经 begin_placement / place_cell / cancel_placement 修改，不进入模型或历史 |
| 当前格子目标 | EditorContext.cell_target() 从选择与登记属性派生，不持有数据副本 |
| 当前工具 | EditorContext.tool |
| 运行会话 / 暂停 / 节奏 | EditorContext.simulation（SimulationSession） |
| 运行节点 / 意图 / 完成事件 | SimulationSession.kernel（Simulation） |
| 历史与保存点 | DocumentSession.history / saved_state |
| 文本草稿 | DocumentSession.drafts（SourceDrafts） |
| 文件关联与磁盘原文 | DocumentSession.files / disk_texts |
| 诊断与底图纹理 | context.diagnostics / basemaps |
| Grid 显隐、terrain 种类与用户属性 | 对应 SceneNode.props |
| 相机、缩放、坐标显示 | MapView，切地图时快照到 session.view |
| 中心模式 | ViewportWorkspace |
| 底部页签与折叠 | DockTabs |
| 本机设置（仿真端口、uv 路径） | EditorContext.settings（LocalSettings），经 set_setting 保存 |
| 编辑器启动的监控面板进程与状态 | GatewayController |
| 面板链路（接入状态、收发队列） | SimulationSession.link（SimulationLink） |

- **修改标记**（是否有未保存内容）由三项得出：历史序号与保存点的比较、未应用的草稿、文档顺序的变化。
- **撤销合并：** CommandHistory 提供 undo / redo。连续操作（例如拖动）用 merge_key 合并成一步；操作结束、切换选择或工具、应用或保存后，这一步就结束，之后的修改另起一步。
- 面板只缓存派生的绘图和展示数据，不复制上表中的任何状态。

## 应用与常驻场景

```text
EditorApplication
├── ProjectManager
├── ProjectArea
│   ├── ProjectHeader
│   └── EditorWorkspace
│       ├── TopBar / LeftDock / InspectorDock / StatusBar
│       ├── ViewportWorkspace
│       │   ├── SceneHeader（地图页签）
│       │   └── ViewportSplit
│       │       ├── MainWorkspace
│       │       │   ├── CanvasWorkspace（Toolbar + MapView）
│       │       │   └── NodeScriptPanel
│       │       └── BottomDock（Output / Validation / Map overview / 条件 Terrain）
│       ├── EditorContext / EditorActions
│       ├── ProjectController / ScriptController / SimulationController / GatewayController / AnalysisController
│       └── NewMapDialog / GridInitWindow / GridSizeDialog / DeleteMapDialog / ExportDialog / InfoDialog
├── WindowController
├── UnsavedDialog / RevertDialog
└── SettingsWindow
```

- **Application** 在项目管理页与整个项目区域之间切换，处理保存 / 放弃 / 取消；进入项目页时释放 GUI 焦点。F5 和直接运行项目都从 [Application](../editor/application.tscn) 的项目管理页进入。
- **Workspace** 设置各 controller、绑定面板、注册动作、持有对话框，并转接 hover、zoom 等视图信号；不持有文档状态。
- **[WorkspacePreview](../tests/scenes/workspace_preview.gd)** 是开发预览：通过公开的项目与创建接口准备开发地图，只在单独运行当前场景（F6）或在命令行显式指定时使用，目录为 `user://workspace_preview_v10`。

**三种中心模式：** ViewportWorkspace 持有互斥的 2D、Script、Analyse 三种中心模式。

- 2D 和 Analyse 共用常驻的 CanvasWorkspace 和 canvas 动作作用域，Analyse 下地图只读；Script 显示常驻的 NodeScriptPanel。
- 进入 Script 时取消画布手势，离开时释放代码编辑器的焦点。隐藏的 MapView 继续 process 和 resize，保留纹理、相机和选择。
- BottomDock 独立保留高度、页签和折叠状态。
- 切换地图时恢复 session.view，并绑定该地图的文本。
- 只有当前地图有效且没有运行仿真时才能进入 Analyse。在 Analyse 中失去有效地图、关闭项目或开始运行时，回到 2D。损坏的地图仍可进入 Script 修复。

## Controller 与面板

**ProjectController** 负责打开、保存、重新读取、外部变化、新建和删除地图，以及导出；不引用面板。它把 ProjectStorage 的结果转换成 DocumentSession，加载底图，写入诊断通道，再交给 context。日志、提示和显示 Output 都通过 context 信号。

**ScriptController** 只协调 NodeScriptPanel：

- 输入写入 SourceDrafts（文本草稿），防抖后交给 context 校验。面板隐藏时不生成节点文本，显示或收到 source_requested 时再绑定。
- 正常文档的全部草稿作为一个事务应用；失败时保留有效模型和草稿。
- 同一节点的模型已经变了、而草稿的基线还是旧文本时，报告 SOURCE_CONFLICT。
- 会移除带草稿节点的操作（包括 undo / redo）整体拒绝。

**GatewayController** 管理编辑器启动的监控面板，只依赖 context 与 core：

- 读取设置中的 uv 路径和 simulation_port，经 ChildProcess 启动和停止 `pysim.gateway`（传入 `--sim-port` 与当前界面语言 `--language`）。
- RuntimePaths 定位源码的 `res://pysim` 或导出程序旁的 pysim（macOS 为 .app 旁）；uv 以 `--no-dev --locked` 启动。ChildProcess 在 macOS / Linux 发 SIGTERM，在 Windows 结束整个 uv / Python 进程树。包结构与待验证的平台限制见[打包与平台说明](packaging.md)。
- 编排有 formatInput 角色时的「运行」：先通过注入的接口让 SimulationController 建会话并接入面板；连接被拒绝时启动面板，就绪后再接入一次；面板正在启动时等它就绪；面板启动失败或 uv 未设置时，经 refuse_simulation 拒绝运行。
- 编辑器启动的面板用的是另一个仿真端口时，它把拒绝原因交给 start_simulation。SimulationController 通过 context 应用草稿并导出后，按 SimulationSession.uses_panel 只拒绝需要接入面板的 formatInput 运行，不建会话也不连接；其他场景照常在本地运行。
- 它不引用面板。日志、提示与显示 Output 通过 context 信号；state_changed 由 Workspace 转给 SimulationPanel 的连接提示和动作刷新，settings_requested 由 Workspace 转给 Application 的 SettingsWindow。
- 设置窗口通过 context.settings / set_setting / setting_lock 读写，不复制设置值；core 的 LocalSettings 只负责登记、校验和文件读写。

**损坏的会话：** document 为 null。树用 NodeCodec.outline 读取能识别的文本身份，画布显示修复提示；原文与草稿一起交给 decode_scene，成功后整体替换文档并重置历史，失败时不构造替代数据。底图加载失败时仍可保留正常的数据模型；纹理由 BasemapCache 按资产哈希和尺寸校验。

| 面板 | 主要职责 |
| --- | --- |
| SceneTreePanel | 结构、选择、继承显隐、错误标记；创建 / 显隐经事务，文本定位经 reveal |
| InspectorPanel | 按 spec 生成属性行；只提交正在编辑的输入，连续编辑合并，拒绝后重新绑定模型 |
| TerrainPanel / ToolbarPanel | 登记的种类与工具；按钮触发动作，可用 / 勾选状态读取自状态层 |
| ViewportWorkspace | 文档页签、中心模式、条件 Terrain、独立 BottomDock |
| OutputPanel / ValidationPanel | 活动日志或诊断范围、筛选与定位；warning 不标红 |
| FileSystemPanel | 打开项目和保存后扫描；登记的节点文件经 context.reveal 定位 |
| NodeScriptPanel | 编辑控件、光标与诊断展示；不拥有草稿或文件 IO |
| StatusBarPanel / MapOverviewPanel | 当前工具、提示、视图信息与文档摘要 |

context.reveal 激活场景、选中有效节点并发出 source_requested；过期的文件或诊断目标不会定位到别的节点。DiagnosticStore 按通道保存诊断：project、scene:<uid>、draft:<uid>、load:<uid>、analysis:<uid>。Output 的活动日志与诊断分开，清空日志不清除当前诊断。

## 画布

### 手势与工具

MapView 管理相机、导航修饰键、坐标换算、hover、提示、视图快照和当前的 CanvasTool；工具处理 press / drag / release / cancel / draw。左键松开只走一条输入路径，无论在画布内外都只结束一次手势。编辑、Esc、失焦、导航、切换节点 / 工具 / 文档或进入 Script，都会取消未完成的手势。

CanvasTools 登记每个工具的工厂、适用的目标 kind、默认工具、工具栏入口、图标和名称。CanvasTool 基类只提供通用的手势接口和目标格数，不判断 terrain 类型。

**CellTarget**（当前编辑的格子目标）是「节点 id + 属性名 + kind + 可选帧索引」组成的地址，由登记的 cells / cell / cell_frames 属性派生：

| 节点 | 目标 |
| --- | --- |
| terrain、area、detection | cells |
| jump | 单格端点 |
| object、character | position |
| camera | 未选帧时为 position，选帧时为该帧的 cells |

- 帧选择保存在 DocumentSession，由 context.select_frame 修改，通过 frame_selection_changed 通知。切换节点或地图、帧不存在时清除；删除选中帧时清除，排序时跟随。
- CellPaintTool 通过当前目标实现六种选区工具：拖动只更新预览，松开时调用一次 context.edit，由 SceneOps.edit_cell_target 提交。这六种工具的 id 沿用 terrain_*，工具栏和提示也不变。

### 格子几何与占位

core/cells 下：

- **CellShapes**：网格范围、直线、矩形和矩形边缘。
- **CellGeometry**：填充 runs 与轮廓。
- **CellOccupancy**：按登记的 collision_layer 及其 requires 条件识别占位对象（要求 independent_occupy=true），扫描其全部 cells / cell 属性。SceneRules 和工具的增量检查共用它；冲突诊断为 OCCUPANCY_OVERLAP，拖动中出现冲突会取消整次笔划。

SceneRules 的范围检查和 SceneOps.resize_grid 同样扫描所有格子属性：cells 和各帧可以裁剪，cell 越界则拒绝整次缩小。占位枚举显式排除检测帧。

### 绘制

- **CellRenderers** 按节点类型登记格子集合的绘制和提示，目前登记了 terrain、area、detection 和 camera 帧。MapScene 统一绘制填充、选中高亮和轮廓，不改模型。几何按「节点 id + 属性名 + 帧索引」缓存，格子变化时重建；相机、缩放、名称、颜色和不透明度变化不重建拓扑。
- **CellMarkers** 单独登记标记形状：camera 为摄像头，object 为物品，character 为带朝向的人形，jump 为写着 S / E 的圆。绘制和放置预览按形状处理，MapScene 负责显示、选中高亮和点选数据；格子填充不参与点选。只绘制选中 camera 的选中帧；object、camera、character 的标记使用各自的颜色和不透明度。
- **[CellMarkerLayout](../editor/ui/canvas/cell_marker_layout.gd)** 按格分组，再按 character、camera、object、jump 和同类型的文档顺序排列。单个标记居中、尺寸不变；多个时缩小，依次占左上、右下、右上、左下；超过四个保留前三个，第四角显示剩余数量。MapScene.marker_entries 合并已提交的标记与放置 / 移动预览，生成中心、尺寸、命中矩形和高亮；逆序绘制，让角色在最上层。SelectTool 与多端点的 CellMoveTool 共用 marker_at_point。数量标记不命中对象，被数量隐藏的对象仍可从树里选择。布局只是派生视图，运行中的位置变化和对象移除也走同一入口。
- **人形图标**保持自身的颜色、透明度与轮廓。朝向三角沿 facing 绘制，长为图标半径的 0.7、宽为 0.9，带深色描边，画在选中圆环之后；格宽 17 像素时约 4.2 × 5.4 像素。同格时与图标等比缩放，极小缩放下另受格宽约束，不超出本格或所在角落。编辑、放置预览和运行共用同一绘制入口。

### 检测帧编辑

CellFramesEditor 用静态行模板显示 detectionAction，只持有状态引用和交互中的行索引，不复制帧数据。

- 添加、删除、排序与 tick 修改都经 context / SceneOps 的事务完成，帧选择独立于模型。
- tick 文本先经 StrictJson 解析，再由事务检查范围和整数类型。按住加减按钮时由定时器连续提交，松开时结束这一步撤销。
- 移除行之前先断开输入连接并停止定时器，避免焦点离开时用旧索引提交。

### 校准窗口

GridInitWindow 持有一份符合不变式的私有 SceneDocument，使用另一个 MapView 实例。

- MeasureTool / OffsetTool 只回调端点和偏移，由窗口通过事务写入草稿。
- 显示开关控制测量线和网格是否绘制；取消测量回到未测量状态；确认时把有效草稿和源图片交给 ProjectController。
- GridCalibration 计算米与原图坐标的换算和行列数；BasemapLoader 按内容解码，原图只读。

### 放置、移动与删除

- **PlacementTool** 不在工具栏里，从 EditorContext 读取待创建状态；在树上选择带 cell 属性的类型时请求画布。在 Script 中发起会切回 2D，在 Analyse 中保持当前模式。
- object / camera / character 的单个格子，或 jump 的 S / E 都确定后，用一个事务创建。点击任何工具按钮、切换选择或地图、进入 Script、编辑、撤销 / 重做、关闭项目都会清除待创建状态。
- **CellMoveTool** 对单格对象接受任意目标格的点击或拖动，对多端点对象要求命中标记；只预览位置，松开后更新单个属性，不移动帧格子。同格的 S / E 按各自图标区域分别命中。
- 树的对象菜单和 Delete / Backspace 共用 node.delete 动作，文本焦点与模态阻断沿用 EditorActions；草稿与引用的拒绝由事务规则处理，并在 Output 显示。

### 角色视野

角色的 faction、vision 和 controller 参数保存在模型里，图标从 facing 读取初始朝向。

- core/cells 的 **CharacterVision** 提供 document 入口、遮挡集合、纯可见格计算和整数穿格射线检查，不依赖 state / UI；只接受有效模型，不重复表单校验。候选格为扇形与贴身感知的并集，地形遮挡规则见[视野计算](scene_format.md#视野计算)。
- **MapScene.vision_cells** 返回选中且可见角色的只读派生结果，以网格、角色相关字段和实际遮挡格的快照作为缓存键，输入相同就复用格集合与 CellGeometry 轮廓。角色颜色、opacity、阵营、控制参数及相机变化不触发重算；显隐只控制绘制，地形显隐不改变遮挡。
- MapView 已有的编辑 / 撤销 / 选择信号会请求重绘，MapScene 绘制时按当前有效模型更新缓存；Script 隐藏画布期间不重建。视野画在标记之下，填充 Alpha 固定为 0.16、轮廓为 0.65，不进入 CellTarget、点选或保存；切换地图或重新绑定时清空缓存。
- 运行中的角色位置与时间线由独立的仿真内核持有。

## 规则与专用属性编辑器

**规则层：** rule 是位于 semantic 与 signal 之间的固定 LogicLayer；规则节点同名，id 从 rule_1 起编号。

- LogicTypes 登记可信的时机 / 条件 / 动作模块，模块声明 id、category、label、PropertySpec 参数和运行钩子。
- PropertySpec.logic_rows 按登记表校验并规范编码；SceneRules 检查行内引用与通道 payload；schema.logic 导出同一套登记结构。
- signalFormatOut 在通道实例上声明 fields，NodeTypes.signal_payload 的 fields 描述通过 keys_from 指向这个实例属性；SceneRules / SignalFields 检查动作 payload 的键与顺序。
- 检测源 detection 与 area 位于 semantic。

**键值、规则和引用编辑器：**

- KeyValuesEditor 用静态行模板和只读 getter 编辑物品或信号里的文本键值；它的固定字段模式用于发送行，只能改值。
- 规则名称和 max_runs 使用通用属性行；LogicRowsEditor / LogicRowEditor / LogicParameterEditor 按 LogicTypes 参数和通道的字段声明生成「当 / 如果 / 执行」三个列表；LogicPresentation 提供默认值、模板和一句话摘要。
- NodeRulesGroup 从当前文档派生反向引用及用途；模板经 SceneOps.add_rule 创建并选中。NodeReferenceEditor 共用引用筛选、转到和通道快速新建。
- 创建通道与修改规则在同一个事务中提交。SceneOps.set_signal_fields 按表单操作的原行对应关系同步全部引用动作：改名、排序保留值，只改默认值不动已有动作。切换通道时同名字段保留值，新增字段取默认值。失败时文档和历史都不变。
- 嵌套候选只在提交时复制；控件只保存绑定、展开等视图状态。数字的连续操作合并成一步，结束时这一步完成。编辑、撤销、重做实时刷新。Script 编辑的是同一份数据。

**动作列表与唯一值：**

- ActionListEditor 用静态行模板按 PropertySpec.ACTION_NAMES 显示固定的动作顺序，不提供重排；wait 不能删除，destroy / jump 不持有本地耗时。
- fps 的共享 attack 使用独立的静态只读行，直接从 Map 读取耗时和伤害；Map 的编辑及撤销 / 重做通知会刷新已打开的角色 Inspector，不写入 action_list。
- PropertySpec 在解析与事务边界规范化 action_list，行字典及数组深度冻结。
- PropertySpec.unique 登记同类型属性的唯一性：SceneRules 在每个冲突节点上报诊断；SceneTransaction.add_node 在登记范围内分配最小的空闲整数；Inspector 的 Priority 下拉通过 SceneOps.set_unique_value 在同一事务中交换两个节点的值。schema 输出 unique 与 max_count。文本里出现重复只拒绝，不自动交换。

## 快捷键、项目存储与导出

**EditorActions** 是唯一的快捷键分派入口，依次检查模态阻断、文本焦点、作用域和 enabled。

- 菜单禁用自身的 shortcut 输入，只显示共享的 Shortcut；菜单、工具栏和 Script 按钮触发同一个动作。
- 作用域：canvas 在 2D 与 Analyse 生效，script 在 Script 生效，global 始终生效。文本框保留自身的撤销。
- 动作节点的处理模式常驻 ALWAYS，所以项目管理页的退出和窗口动作仍可用。WindowController 保留公开的窗口模式和尺寸接口。

**ProjectStorage** 管理 sim-project / 10 的私有项目目录，节点为 sim-node / 9。

- 旧清单只返回版本诊断，不继续加载场景；项目管理页据此拒绝进入项目。
- 创建地图时 import_asset 复制底图，按内容寻址。
- 保存流程：先应用所有草稿，拒绝损坏的模型，检查指纹；复用未变的节点、为变化的节点写新版本，最后重命名临时清单。指纹覆盖完整清单（含 analysis）和被引用的节点；资产另按哈希校验。
- 规范化后的内容没变时，保留清单原有的字节及 revision。保存失败时保留旧清单和未保存内容，旧文件不自动删除。
- **分析设置：** AnalysisSettings 只在清单边界检查固定字段、类型与范围，几何、引用等语义由分析入口处理。缺少 analysis 时得到干净的默认设置；结构非法时只有该图回退默认值，单独的 analysis:<uid> 诊断通道在 Validation 里显示带定位的警告，不混入节点加载警告，也不阻止使用模型。保存前规范化全部输入，随清单一起原子提交。

**SceneExport** 输出 sim-scene / 8，只接收正常的 SceneDocument，按 sim / requires 生成对外场景和 schema。

- 导出文件先在同目录暂存，再原子重命名。
- 导出前提交当前输入、应用该文档的草稿，不更新保存点或 disk_texts。
- 命令行只导出磁盘上的项目，路径必须是绝对路径。编辑器第一次导出时定位到项目的上一级目录，之后沿用上次选择的目录。
- [导出格式](scene_format.md#场景导出对外格式)是仿真输入的唯一模型转换入口。

## 编辑器内仿真

### 行为树数据

behavior 是 map 下位于 signal 之后的固定 LogicLayer，behaviorTree 属于这一分类。

- BehaviorTemplates 提供四个模板。BehaviorTreeData 只负责树结构的边界校验、规范化、嵌套格坐标遍历和冻结，不持有运行状态。
- PropertySpec 登记 behavior_tree / route；SceneRules 检查树和路线的网格边界，以及角色的必选引用。
- Inspector 的 BehaviorTreeEditor / RouteEditor 直接绑定冻结节点，只在提交表单时复制候选，经 PropertySpec 与事务校验；每次操作提交完整的 root / route，形成一个撤销步骤。
- BehaviorTreePresentation 共享固定英文名称与参数摘要；默认参数只用于界面创建，不影响文本边界。Script 同样走事务。

### 观测等级

SimulationObservation 按角色的 observation_level 投影观测：

- local / map 的瞬时数据只含 seen；map 的初始知识来自 hello.scene，去掉其他角色。
- global 额外投影全图其他角色、现存物品 / camera 和地形变化。
- seen.terrain 是当前已加载格的列表；角色、camera、地形各带相对于观察者的 blocked。
- world.state 的角色带 exists，fps 场景再加 health。

当前版本：协议 v5，场景导出 v8，节点 v9，项目 v10。

### 行为树运行

[BehaviorRuntime](../editor/core/sim/behavior_runtime.gd) 按角色持有节点的临时状态、冷却与巡逻的持久状态、last_enemy，以及记忆中的阻挡格。

- 它只接收角色自己的静态属性、树、网格、获准使用的初始地形和 SimulationObservation 的观测，不持有 Simulation、SceneDocument 或 UI。
- 每个角色的事件游标由内核单独持有，reset 时随内核重建。共用一棵树的角色不共用状态。
- BehaviorRuntime.snapshot 经 Simulation.behavior_state 返回独立的节点类型路径与记忆快照；SimulationPanel 只负责界面本地化呈现，不访问内核私有状态，也不改变协议。

[BehaviorNavigation](../editor/core/sim/behavior_navigation.gd) 负责寻路：

- 按角色缓存从目标反向扩展、可以续算的 BFS 步数表，最多 16 个目标（每个目标分别保存「含占位」和「仅地形」两张表），超出时清空重建。
- 移动只需读取相邻格的剩余步数；等长路线仍按上 / 下 / 左 / 右取第一个动作。含占位不可达时退回仅地形；起点在障碍中时改用正向搜索。
- 已知阻挡格的实际并集变化时才递增版本：local / map 比较本次可见的变化，global 按各地形的开关 / 破坏差量及重叠计数更新。版本或感知到的占位格集合变化时清空路线表，没有变化时沿用，不复制整张地图。
- flee 使用反向多源 BFS，直接查询地形和占位集合。

执行、复位与平局规则见[行为树](behavior_tree.md#执行与复位)。

### 仿真内核

[Simulation](../editor/core/sim/simulation.gd) 属于 core，只接收 SceneExport.encode 的有效导出结果，复制成独立的运行节点和角色时间线，不读取 SceneDocument、state 或 UI。

- **时间：** 每 tick 分成 60 个整数单位，能精确表示 Quota 1–5 的每一份耗时。
- **每个时刻的顺序：** 整数时刻先切换所有 camera 帧并更新检测，再执行 every 规则，然后按 Priority 逐个完成动作并更新检测，最后交出这一时刻的 waiting 列表。
- submit 锁定意图、目标和耗时；advance_to 推进到下一个决策边界停下。
- **视野与占位：** 运行视野调用 CharacterVision.compute 的纯数值接口，占位复用 CellOccupancy.occupancy_bits / shared_bits。内核按 collision_layer 缓存视野障碍集合，只在实际破坏地形格、打开地形或成功关闭地形时失效。角色自身的视野缓存以位置、朝向、视野参数、层和地形版本为键；角色移动不会重建整张图的障碍集合。
- **输入方式**由宿主选择，默认 directInput：命令行协议托管 formatInput，directInput 在命令行里 wait，behaviorTree 始终由内核自动决策。

内核持有的运行状态：camera 帧索引、每个检测源对各角色的进入状态、移除标记、打开的地形和携带的物品 id。

- **规则：** 时机按规则的文档顺序分派，匹配去重后检查全部条件与执行次数，再记录 rule 并依次执行动作。区域检测和敌方检测共用「来源顺序 / Priority」的次序；出局规则在 eliminated 之后、drop 之前。
- **关门：** 检查当前剩余地形格上共享 Layer 的占位者；当前的 open 状态供观测、地图知识和画布读取。
- **被移除的对象**保留 id 和名称，供已锁定意图的失败结果和携带列表使用；exists 表示它当前是否仍在地图上。
- 各角色的事件与 last_action 分开保存，检测和 signal 不会覆盖最后动作的结果。
- elimination 返回独立的出局时间 / by / cause / message 快照，运行页签不必扫描事件历史；reset 时随内核重建。
- drain_logs 交出按执行顺序生成的日志，不依赖 Output。

### 观测投影

[SimulationObservation](../editor/core/sim/simulation_observation.gd) 是只读投影，生成角色视野内的观测、完整世界状态和带稳定代码的世界事件。

- 用初始 terrain 格子与打开标记计算变化，不从 UI 或日志文字推断状态。
- 角色观测不含 signal，只保留角色自己的 action / enter / exit。对外 message 固定英文；编辑器在显示边界按模板本地化，协议只解析 code / 字段。
- 只有 global 等级才计算全图投影与地形变化。当前视野内的地形由较小的视野 / 地形集合求交，再按 y、x、文档顺序输出。
- 行为树和 formatInput 共用这套计算，权限和字段顺序相同。内核在请求阶段先为同一时刻的行为树生成观测并决策，全部完成后才通过 submit 安排意图。

### 协议与链路

- **[SimulationProtocol](../editor/core/sim/simulation_protocol.gd)：** 严格的文本消息校验、批量动作、回合与事件游标、固定键顺序的序列化；observe 不移动游标。receive 只接收消息：命令行宿主调用 advance 推进到下次决策，编辑器宿主按墙钟推进内核后调用 request_due。编辑器模式同时托管 directInput / formatInput 的内核等待，只把 formatInput 编入外部请求；每个决策时刻的请求只发送一次，没有重连和重发。
- **[SimulationLink](../editor/core/sim/simulation_link.gd)：** 只处理主动连接面板仿真端口的 loopback 链路。连上即发送 hello；第一行必须是面板的 link 接入结果（accepted / busy），之后逐行以 UTF-8 收发 v5 消息，并维护非阻塞的发送队列。拒绝、busy 和断开都记录原因；链路结束后不重开；shutdown 先发完 ended 再断开。仿真侧不监听任何端口。
- **[run_sim.gd](../tools/run_sim.gd)：** 复用 ProjectStorage 读取并校验所选地图，经 `--connect` 接入面板，被接受后打印就绪行；推进协议、不限速运行，等待时让出 CPU。不写项目，不依赖 state / UI。

完整协议见[仿真外部协议](sim_protocol.md)。

### 运行会话与控制器

[SimulationSession](../editor/state/simulation_session.gd) 负责暂停、当前输入角色、每秒 4 tick 的墙钟节奏和面板链路的生命周期。

- 有 formatInput 角色时持有协议与链路，否则直接持有内核；kernel 始终指向当前的运行世界，reset 后也从这里取得新内核。
- 面板「开始」之前不推进；directInput 与外部批次都提交后才推进。
- 链路在被接受之前失败（busy、无法识别）时拒绝运行，被接受后断开则结束运行；failure 与 attached 给出原因并区分这两种情况。link_status 给出「正在接入面板…」等状态文字。

EditorContext 只持有 simulation 引用、simulation_port 和三个仿真信号：

| 信号 | 含义 |
| --- | --- |
| simulation_changed | 运行、暂停、结束 |
| simulation_updated | 时间、输入或接入状态变化 |
| simulation_input_requested | 新的角色输入请求 |

SimulationController 由 Workspace 注入 context，负责 start / pause / stop / refuse_simulation / submit_simulation_action，并在 _process 中推进。

- 开始时和每次推进后取出内核日志，加上精确 tick，经 context.log_message 送到 OutputPanel。
- 结束后，还没发完的链路由控制器继续轮询，直到断开。
- 项目或文档切换前，context 先发出 project_changing / active_document_changing，Workspace 把它们连到控制器的停止接口，保证先停止再切换。
- 「运行」的编排在 GatewayController.run_simulation（见上文），不进入 state。
- EditorContext.can_edit 是所有事务、历史、放置、地图和帧操作的运行锁；ScriptController 与 ProjectController 在各自的公共修改入口拒绝运行中的修改。

### 运行界面

- SimulationPanel 的动作按钮只发出 action_requested，Workspace 把它连到控制器，并把启动 / 拒绝的 Callable 注入 GatewayController；暂停 / 停止动作也直接调用控制器。
- InspectorDock 静态包含 [SimulationPanel](../editor/ui/panels/simulation_panel.tscn)，用 DockTabs.set_page_enabled 控制页签；Workspace 记录原来的页签并转接输入请求。
- SimulationPanel 只读这些数据：运行状态、面板接入状态与地址提示、目标耗时、携带物品名称和 last_action。优先展示所选角色，没有选中时取 focus_actor；fps 的 health 来自规则的 character_fields，出局说明来自 elimination。只有当前待输入的 directInput 角色可以从界面提交动作；Inspector、树和 Script 显示只读的初始值。
- MapScene 从 simulation 读取位置、朝向、视野、当前检测帧、地形格与移除 / 开门状态，颜色和显隐仍读编辑文档。运行格子缓存保存快照，原地删除单个格子也会让它失效。常驻的 MapView 不重建。
- 顶部按钮与 Run 菜单绑定 simulation.run / pause / stop，同组动作负责可用状态；状态栏监听运行信号。
- 仿真端口来自本机设置的「运行」分类，运行期间锁定，不写入项目。切换地图或关闭项目前先结束 simulation 并通知客户端；运行数据不进入保存、导出、历史或 session.view。

**路线工具：** RouteTool 在 CanvasTools 登记，只用于 character 的单格目标；CellTarget.node_type 是从节点派生的类型信息，不保存到场景。点击追加或拖动已有路线点时只持有临时预览，松开时经 EditorContext.edit 提交，Esc 或切到 Script 时取消。MapScene.route_entries 统一提供编号、绘制中心和命中位置；编辑和运行时都绘制选中角色的静态路线，显隐沿用文档的父层规则。运行期间工具和表单由 can_edit 锁定。

## 交互规则模块

InteractionRules 登记可信的 NoneRule / CaptureRule / FpsRule 模块，每个模块提供 id、固定英文名称、地图的 PropertySpec 和规则动作名。

- NodeTypes 读取登记的 Map 属性；PropertySpec.rule 用于在 Inspector 隐藏其他规则的分组，以及生成 schema。SceneExport 在 grid 之后输出 rule，只含所选规则的设置。
- 新增规则只需添加模块并登记，不加载用户脚本，不修改已有规则或内核主流程。

InteractionRule 的固定钩子为 setup、actions、complete_action、after_action、after_time、character_fields。Simulation 合并可用动作，并在固定时序调用这些钩子；规则不接管调度。

- fps 的 health 与第一个把它打到 0 的攻击者只保存在规则实例里，每次 reset 重建。
- Simulation.eliminate 统一处理移除、取消动作、掉落与检测；record_rule_event 把有序的规则字段投影到 world.events，同时产生 Output 日志。
- capture 在移动完成后立即判定并检测；fps 在时刻末统一出局后检测。
- 协议的 request_due 在最终时刻检查 external_eliminated；ended 携带未发送的世界事件和可选的 state。编辑器先排出终局日志、发送消息，再恢复编辑状态。
- MapScene 的标记、视野与路线都排除已出局的角色。没有 formatInput 角色的编辑器运行不会自动结束。

完整规则见[交互规则](interaction_rules.md)。

## 路径分析

Analyse 模式的界面用法见[使用说明](instruction/usage.zh.md#48-analyse-路径分析)。

### 静态分析核心

- **[SceneAnalysis](../editor/core/analysis/analysis.gd)：** `analyse(document, options, rules, cache)` 和 `custom_route(document, options, rules, cache)` 只读有效的 SceneDocument，返回结果或带字段路径的 Diagnostic；cache 可省略。它不持有编辑器状态，不写模型、历史、项目或导出。分析表单、地图会话和画布都通过这些公共 API 调用核心。
- **[AnalysisRules](../editor/core/analysis/rules.gd)：** 登记可信的规则模块（id、固定英文 label、适用节点类型、dynamic 标记和事件钩子）。经过、从区外进入和破坏分别由 `types/` 下的模块声明；单个节点的规则覆盖同种类的分类规则。
  - 目标写法：terrain 用 `kind:wall_preset` / `entrance_preset` / `ground_preset` / `floor_preset` 或 `node:稳定ID`；area、detection、object 用 `all` 或节点目标。
  - 规则行的字段为 `node_type`、`target`、`type`、`pd`。核心只读调用者提供的规则；编辑器把规则作为每张地图的分析输入，保存在项目清单里。
- **[AnalysisRequest](../editor/core/analysis/request.gd)：** 校验参数和规则。`options` 包含可选的 `intruder`、`start`、`risk_cost`、`response_time`、`waypoints`，以及必填的 `goal`；格坐标用 Vector2i，响应时间用整数 tick。只有一名红方时可以省略入侵者，起点默认为其位置。
- **[AnalysisGraph](../editor/core/analysis/graph.gd)：** 沿用占位判断的 Layer 规则。状态为「格子、朝向、朝向目标的破坏进度」，展开转向、按内核顺序破坏和进入格子三类独立的边。当前格的 jump 终点正是被破开的格时，也可以破开后直接跳入；障碍按跳跃发生时的状态判断。时间用每 tick 60 个整数单位，精确表示 Quota 1–5 的分数。它忽略其他角色，不模拟摄像头帧、行为树和规则开关门。
- **[AnalysisCooperativeSearch](../editor/core/analysis/cooperative_search.gd)：** 静态任务唯一的搜索流程，可随时取消。它用反向最短时间作 A* 启发，分别求加权、最快、最隐蔽和最低 PI 的路线；最低 PI 使用风险最低的前缀加响应时间范围内最快的后缀。[AnalysisSearch](../editor/core/analysis/search.gd) 只保留共用的堆、不可达常量和路径重建工具。
- **搜索约定：** 开始破开一格后继续破坏直到清空，下一步就走入或跳入该格。不搜索先离开、以后再回来进入已破开格子的走法，也不把整张图的已破坏集合放进搜索状态，以免状态数随可破开格数指数增长。自定义路线在各段之间仍保留真实的破坏结果。

**风险与折中：**

- 每个事件的 `-ln(1-pd)` 四舍五入为 `10^-9` 的整数风险单位，再用整数累加；加权代价由累计风险与整数时间总量重新计算，不逐边累加浮点代价。代价相同时取到达更早者。
- 折中（内部标识 selected）始终同时比较时间与风险：`tick + risk_cost × 风险`，相同时取 tick 更少者。risk_cost 默认 10，必须大于 0、不超过 100000，可以带小数。
- 实现按 `风险 + (1 / risk_cost) × tick` 归一化，默认值时 tick 系数正好是 0.1。极小的合法正数使倒数与整数时间相乘会溢出时，改用等价的未归一化表达式；不限制也不夹取输入。
- 最快、最隐蔽、最脆弱不使用风险代价。指标中的 PD / PI 和事件 pd 按原始概率计算。

**[AnalysisPath](../editor/core/analysis/path.gd)** 执行动作序列，记录来源、规则、格子与事件时刻，输出 `time`（整数单位）、`ticks`、`steps`、`destructions`、`pd`、`pi`、`cdp`（事件数组索引或 null）、`events`、`actions` 和 `cells`。

- PD=1 只在搜索代价中裁到 `1-1e-9`，显示的指标保留真实值；响应时间与剩余时间相等时不算及时。
- 动作序列相同的结果合并 `labels`（selected / fastest / stealthiest / weakest / custom）。
- 自定义路线逐段走最快路径并保留已破坏的对象，失败诊断定位到 `segments[i]`；友方 detection 列在 `ignored_rules` 中。

### 动态分析核心

动态规则种类 `vision_enter` / `camera_enter` 由 AnalysisRuleType 的 `coverage` / `matches_event` 钩子登记；同阵营的来源和入侵者自身不生效，并列出原因。只有 `entries(type, true)` / `node_types(true)` 才包含动态种类，界面用这两个参数枚举静态和动态项；默认只枚举静态种类。

**任务接口：** `SceneAnalysis.create_task(document, options, rules, cache, custom_only)` 返回 AnalysisTask，cache 为可选的 AnalysisTimelineCache。

- 调用者反复调用 `step(12000)`，读取 `phase` / `repair_round` / `progress` / `done` / `result`，或调用 `cancel()`；`run()` 把同一任务驱动到完成。SceneAnalysis 的两个同步入口也用 `create_task(...).run()`。
- `options.time_limit` 为空时取静态最快耗时的两倍，手动为 1–100000 的整数 tick；`strength` 为 low / medium / high，默认 medium。
- 没有生效的动态规则时，保持静态的结果与顺序，不预演、不复核。同步、按步与线程三种入口共用 AnalysisTask 中可取消的静态流程。

**阶段与让出：**

- AnalysisTask 在复制 / 导出复核副本和预演副本之前各强制让出一次，阶段名为 `prepare:review_copy` / `prepare:preplay_copy`，控制器分别显示「准备」与「预演 · 准备」，短预演也有可见的阶段。
- 时间搜索在每层末尾清空标签时，按固定状态数检查截止时间：按步驱动保留预算边界，工作线程用这些检查点响应取消。
- `max_analysis_step_phase` 和 `max_step_phase` 记录最长的普通步骤和整步的起止阶段，只供测量，不进入结果、设置或项目。
- `_work` 只编排准备、预演、搜索域、代价表、候选、自定义路线和收尾各阶段；阶段名、让出与发布顺序与函数如何拆分无关。AnalysisObjective.key 与静态候选共用 coefficients()，包括极小风险代价的归一化分支。

**预演与复核副本：** AnalysisSceneCopy 只在私有 overlay 上通过 SceneTransaction 修改，模型、历史和磁盘都不变。

- 预演副本删除入侵者，同时删除引用它的时机行、条件引用它的整条规则，以及时机为空的规则。
- 复核副本把入侵者改为唯一的 formatInput，其他非行为树角色改为 directInput，由内核自动等待。

**预演缓存：** AnalysisTimeline 保存真实内核在每个完成时刻的角色位置 / 朝向 / 视野和摄像头帧 / 存在状态。缓存身份比较入侵者、节点顺序和冻结节点的身份；覆盖更长时限的记录可以复用。PD、风险代价、起终点和响应时间不属于缓存身份。

**各档搜索：**

| 档 | 做法 |
| --- | --- |
| 低 | 从真实预演统计每格按 PD 加权的覆盖次数，提出静态最快路线和带覆盖 / 已用格惩罚的不同路线，在这些路线周围的走廊内做时间搜索，每个状态保留一条；四类各复核最优的一条，不修正 |
| 中 | 在全图规模上限内保留全图候选、复核和最多两轮修正；超过上限时改用最多四条路线、半径从 6 起步的宽走廊，逐步收窄后才回退 |
| 高 | 先完成中档的全图或同一宽走廊候选流程，再保留最多八条不同的破墙记录并加强修正（仍受 8000 万标签规模限制） |

- AnalysisCorridor 按半径和路线数逐步收窄走廊。规模按 `静态状态数 × (上限 tick × quota + 1)` 计算，时间量子为 `60 / quota`。低 / 中档的实际搜索域不超过 3000 万；最窄的走廊也放不下时，才退回插入等待。等待只来自角色的 Action 栏，使用该动作的 quota。
- 高档继承中档的宽走廊，宽度受 8000 万限制；最窄域仍超限时，与中档一样退回插入等待并提示，结果同样经内核复核。
- 代价表和滚动时间状态表用走廊内格 / 状态的紧凑索引存储，路线和事件仍用原地图坐标。
- 破墙集合是持久化记录：指纹相同时仍比较真实集合，已破开的格可以直接再次进入。候选的父链按固定大小的块存放，避免大数组重新分配阻塞分帧。
- 结果包含实际宽度、降级原因和可行的最大上限。

**高档常量：** HIGH_WIDTH / HIGH_TOP / HIGH_ROUNDS / HIGH_PROPOSALS 分别为 8 / 5 / 5 / 5，即主搜索每个状态最多保留 8 条，每类最多复核 5 条，累计最多修正 5 轮，每轮最多 5 次续路提案。实际宽度取 HIGH_WIDTH 与 `80000000 / 实际时间维规模` 中较小的一个。低 / 中档不受这些常量影响；最脆弱的候选池只在高档主搜索时随复核数扩大。高档主要改进最快和折中：比较使用 AnalysisObjective.measured 的各类键，可以用 PD 换更少的 tick，不用平均 PD 代替目标比较。

**内核复核：** 预演只用于产生候选。AnalysisKernelReview 为每条候选重新运行真实内核，逐个动作核对可用性、位置、完成时间和破坏目标；失败时记录动作步号、原因和 tick。破墙前的原地转向沿用静态阶段的合法准备动作，与意外被角色挡住区分开。AnalysisKernelEvents 从这次运行中提取摄像头 enter、完成时刻的视野进入，以及按实际位置 / 破坏事件计算的静态规则，最后按原公式计算 PD / PI / CDP。守卫追击、破口视野和规则开关门都体现在复核结果里。动态自定义路线也走这个复核器。

**修正：** 中档只对偏差 / 失败的类别最多修正两轮；高档合计最多五轮，包含继承的中档修正。

- 每轮从偏差或失败之前最后一个真实决策点接上实际的动作前缀，带入实际的破坏和开门状态，再用观察到的轨迹重新规划。
- 高档每轮最多提出五条续路，交替使用观察轨迹和原预演；对发现入侵者的来源在事件时刻的完整视野 / 检测帧、偏差来源在偏差时刻的覆盖范围加罚，再对已提案的格子加罚以分散路线。
- 去重后按实际条数逐条内核复核：不承诺至少几条，不复制路线凑数，也不据此断言所有走法都已试过。每次修正搜索的宽度固定为一；惩罚只影响候选，不进入报告的概率。repair_log 记录轮次、方法、起始点、提案号、来源、覆盖格数和重复情况。
- 四类自动路线各自按实测目标，比较本次任务中所有复核成功的候选，包括其他类别、各档、各修正轮和自定义候选；自定义标签只选自定义路线。
- 合并行的 `verification` 按标签保存实际选中的那次复核的说明、来源类别、复核序号和当时的修正轮次，与任务累计的修正数分开。

复杂场景不保证最优。预演准确、不破墙、不共享占位、没有 capture 或入侵者触发规则的场景，其结果另有独立的穷举测试核对。

### 任务与线程

**AnalysisController** 经 setup(context, panel) 协调校验和任务。

- 当前地图有未应用的 Script 草稿时拒绝求解，不调用 apply_drafts。
- 每个任务开始时，在主线程用 SceneDocument.overlay({}, []) 复制节点表，共享已冻结的节点；之后的编辑替换原文档的节点，不影响这份工作快照。
- 主任务传入空的 waypoints；自定义路线单独走 custom_only 任务。静态、动态主分析和自定义路线都交给控制器层 AnalysisWorker 的专用线程。
- 动态自定义路线失败只生成一行自定义错误，自动结果保留。

**AnalysisTask** 的计算字段由唯一的驱动线程独占。phase、progress、repair_round、自动时间上限、done、result 在 Mutex 保护下一次发布，形成一份不可变的状态字典。

- AnalysisController 每帧只调用一次 worker.poll() 读取状态，在主线程更新会话与界面、串接下一个任务并发布最终结果。
- 两次读取之间的短阶段随快照附带摘要，状态标为「已过」，不会把短暂的预演误当成尚未发生。
- 核心没有 Node、场景树或 Engine.get_process_frames() 调用；后者只用在主线程控制器的「每帧一次」约束上。

**AnalysisWorker** 为每个任务持有一个专用 Thread，用大预算循环调用 step()。

- 线程启动失败时，发布带「无法启动分析线程」诊断的终态，主线程照常收尾并解锁界面；没启动的线程不进入 join 列表。
- 取消只设置线程安全的标记，由线程内的驱动在 checkpoint 处退出。被取消的任务进入退役列表，主线程在它结束后 wait_to_finish() 并丢弃结果。
- 立即重新开始时，可以先创建待启动的任务，等退役线程结束才启动：任何时候最多一个分析线程在运行。主线程立即更新取消提示并清空结果，不等普通取消完成。
- 关闭项目和 _exit_tree 时取消并等待所有退役任务；大块工作缓冲由工作线程在退出前释放。
- step() / cancel() 接口供按步测试和命令行测量使用；request_cancel() 不会从主线程恢复协程。
- 编辑、撤销、重做、文档替换、切换地图、重新读取或关闭项目、开始仿真都会取消任务；切换到 2D 或 Script 不会。

**预演缓存的线程安全：** AnalysisState.cache 按地图持有 AnalysisTimelineCache，lookup / store / clear 由 Mutex 保护。预演记录建好后只读，工作快照与原图共享冻结节点的身份。地图变更或重新读取时清除；概率、风险代价和响应时间变化时保留缓存，由核心再次核对身份和覆盖时限。

### 状态与设置保存

DocumentSession.analysis 持有 AnalysisState：参数、规则、四类搜索结果、自定义结果或错误、选中行、时间上限、搜索强度、预演缓存、任务进度与过期状态。

- 这些状态不进入 SceneDocument、view 或 history。只有输入部分经 AnalysisSettings 编解码为 SceneSnapshot.analysis，随 ProjectStorage 写入每张地图的清单条目。
- DocumentSession.saved_analysis 保存上次保存的输入，is_dirty 比较当前输入；分析设置更新通过 documents_changed 同步修改标记。结果、缓存、进度和选中行不保存，也不影响修改标记。
- 派生的合并行缓存只复制行与标签，动作和事件仍引用核心结果；画布每帧不深复制路径。
- 文档编辑、撤销或替换时，曾有成功结果的地图标为过期，从未有结果的地图提示开始分析；这个标记只在会话内。过期的表格整体灰显并标注「已过期」，仍可选择查看数值和事件，selected_path 拒绝设断点；新结果恢复常规显示。
- 切换地图时各自保留状态，关闭项目释放会话。
- 重新读取和外部干净重载都创建新的 AnalysisState，从磁盘清单恢复输入，不复用同项目的内存状态；进行中的旧任务照常取消并报告原因。有未保存的分析设置时按外部冲突处理，不自动重载。
- 任务进度通过 analysis_progress_changed 更新状态区；普通的 analysis_changed 更新表单与画布，避免每帧重建输入。AnalysisTask.repair_round 公开当前修正轮次，基础搜索和修正搜索各有固定格式的 phase 字符串。

### 界面

- AnalysisPanel 与 AnalysisRuleRow 的布局在各自相邻的 .tscn 里；规则的节点类型、种类和目标从 AnalysisRules 生成，面板只读取状态并发出意图。InspectorDock 的分析页沿用运行页的启用与页签恢复方式。
- 三个 analysis_* CanvasTool 登记为 toolbar=false，通过 context 信号发出起点、终点和路线意图，不修改模型或历史。
- MapScene 的 analysis_geometry 从会话和手势派生几何，绘制起终点、路线、破坏、动态 PD 与 CDP，以及按格累计时长的等待标记。退出 Analyse 或运行仿真时隐藏分析叠加；结果过期时只隐藏路径、破坏、PD 与 CDP，起终点和路线点继续显示并参与命中。
- Analyse 下画布默认显示只读说明；AnalysisTool 激活时用工具自己的提示，退出后恢复编辑提示。画布始终常驻。

**表单提交：**

- 分析表单以最后显示的文本判断是否真的编辑过，只提交与该文本不同的字段，并按当前会话规范化。commit_pending_requested 提交到原来的地图，未编辑的旧显示值不会回写状态。
- 会话切换前先阻断控件的 focus_exited，再释放焦点；移除规则行同样先清除绑定，避免旧行提交到新地图。
- 路线修改在写入前统一检查 Script 草稿；空路线清除自定义结果；没选终点时只保留输入。
- 切换规则类型时，按登记顺序选择该类型下尚未占用的组合；new_rule 的 include_dynamic=true 与 entries / node_types 的对应选项生成完整表单。
- 运行时表单和分析画布工具锁定，取消按钮固定在滚动区外。
- 结果表默认显示七列，折中的短标签为「折」；紧凑的标签和数值另有完整的 tooltip 和事件明细。参数区只有风险代价，随输入显示 PD 折合 tick 的例子。完成状态按实际成功的类别报告路线条数和相同的类别，自定义路线不计入四类自动结果。

### 只读模式、时间链与断点

- EditorActions 在登记处用 Action.edits_scene 标记编辑动作，scene_read_only 在 Analyse 模式下统一禁用这些菜单、快捷键和按钮。context.can_edit 同时守住事务、草稿应用、创建等模型入口；分析参数表单只检查仿真和任务的运行锁。
- MapView 在 Analyse 下只接受 AnalysisTool 的手势和相机导航，进入时取消旧的手势与放置，普通选取也不改变模型的选择。网格开关使用临时的 analysis_grid，不走 SceneOps；退出模式时恢复模型的显隐值。本机运行设置的锁定只取决于仿真。
- SceneDock 在 left_dock.tscn 中静态包含 AnalysisTimelinePanel，Analyse 中只启用时间链；InspectorDock 只启用分析页。Workspace 保存两侧原来的 Control 引用，离开后恢复原页，避免页索引随启用的页面集合变化；所有面板和画布常驻。
- 进入 Analyse 前先提交未完成的表单输入，再加只读锁。analysis_mode_changed 只同步控件的可编辑状态。时间链发出 seek_requested / steps_requested，由 AnalysisController 校验断点范围并更新状态；analysis_breakpoint_changed 只更新游标和画布，不重建分析输入。

**回放数据：** AnalysisPlayback 从成功路线生成按时刻排列的关键条目，合并连续等待，并可加入每个动作的完成时刻。

- 动态路线带一个 trace 数组，来自 AnalysisKernelReview 的真实 AnalysisTimeline 帧：除守卫和摄像头的记录外，还补记入侵者的位置 / 朝向、对象在场集合、显示格子、门的开关和实际破坏事件；相同的格集合复用只读字典。
- 预演不记录这份显示数据，differs 的判定不受影响。成功结果只附带实际选中的那次复核的轨迹；失败候选不进入时间链。

**断点：** AnalysisState 的 cursor_time（内核时间单位）、breakpoint_entry 和 show_steps 只在内存里，不进入 AnalysisSettings、项目清单、历史或修改标记。

- 切换所选路线、开始新分析或结果过期时清除断点。
- AnalysisPlayback.sample 用二分查找取不晚于断点的最后一帧，不推进内核，也不插值动作；静态路线从已完成的动作推导入侵者与破坏状态。
- MapScene 按所选行的身份和时间缓存显示投影，使用真实的守卫视野、摄像头帧、开门样式和剩余地形；已走与未走的路线分色，黄色圈标出入侵者。静态断点不显示模拟的守卫和摄像头帧。模型、选择和视图相机保持独立。

## Python 仿真与监控面板

**pysim：** 仓库根目录的 pysim/ 是 uv 管理的独立 Python 包，不依赖 Godot 运行时；.gdignore 让 Godot 的资源扫描跳过虚拟环境和缓存。

| 模块 | 职责 |
| --- | --- |
| scene | 在加载边界完整校验导出文件；之后各模块直接使用有效数据 |
| kernel | 确定性的运行时：调度、动作、移除与检测 |
| cells | 格子占位和与 Godot CharacterVision 相同的整数射线遍历 |
| behavior | 每个角色独立持有节点状态、路线、记忆和地图知识，只使用该观测等级允许的数据 |
| rules | none / capture / fps 的钩子；调度、移除与检测留在 kernel |
| observation | 观测投影 |
| protocol | 回合与游标；公开 Session、字典 / JSON 行接口和 receive / advance 宿主边界。全部外部角色出局后在最终时刻返回 ended；reset 重建行为树和规则状态 |

schema.json 是 dump_schema.gd 输出的副本，由测试保证一致；浮点数编码复现 Godot 的 Grisu2。

**pysim.rl（可选）：** rl.encoding 只用角色允许看到的自身属性、初始地图和 observation 构造固定张量；rl.environment 管理多个独立 Session 的固定 Priority 槽位、掩码、精确时限与 reset。世界事件和状态提供给外部的奖励函数或 critic，策略编码器不读取 world。仿真在 CPU 上运行，张量和网络可以放在 CPU / MPS / CUDA；核心不导入 torch。

**对拍测试**（用同一输入分别运行 Godot 与 Python 内核，逐字节比较输出）：生成器在 tests/pysim_parity/，通过事务保存真实项目并导出。Python 测试扮演面板，让 run_sim.gd 和 `pysim connect` 都经内部链路接入，比较服务端发出的全部消息字节；另经真实面板，比较外部程序收到的字节。测试代码不会读取用户脚本。verify.sh 默认运行 Python 测试，并要求对拍能够运行。模块对应、接口和同步规则见 [Python 仿真](python_sim.md)。

**监控面板 `pysim.gateway`** 是外部程序与仿真进程唯一的交汇点：

| 部分 | 职责 |
| --- | --- |
| hub | 不依赖网络的会话状态机：按模式决定转发、吸收和记录状态，计算控制按钮的可用性和人工表单 |
| server | 监听仿真端口、外部程序端口和网页端口，执行 hub 的决定，管理面板启动的 pysim 子进程 |
| recording | 用独立线程保存记录 v2 的精确行字节、来源与转发状态，生成实时和离线共用的展示投影 |
| HTTP 线程 | 服务静态页面、事件流、记录与控制接口，只把请求提交给事件循环；页面只显示 Python 计算的结果并提交操作 |

格式和生命周期见[面板中间件](python_sim.md#面板中间件)。

## 界面语言边界

EditorApplication 在进入树时由本机 LocalSettings 初始化 EditorLocale（缺失项为 en，不跟随 OS）。Interface / Language 是 option kind 的登记设置，选项写入本机配置；重启动作复用 Application 的未保存流程。进程中 locale 不变。

UiText 位于 state，是主线程专用展示入口；TextMessage 位于 core，只保存英文 id 与参数，不访问 TranslationServer。Diagnostic 保留固定英文 message 和结构化 text；分析 warning、复核失败及时间链带展示消息，工作线程与按步驱动生成同样的数据。共享英文诊断只在 Output / Validation / 状态栏等显示边界匹配翻译模板，不修改原始诊断和文件。SimulationSession 按链路状态生成本地化原因，内核和对外消息仍与语言无关。

Application 禁用继承的自动翻译，静态文本控件显式开启，动态文本用 UiText.t / render。用户名称、路径、动作 id、节点路径与模型值不能翻译；登记名称在两个 locale 中一致。唯一翻译资源为 editor/i18n/zh_CN.po。参见 [文字规范](i18n.md)。

### 地图页签与建图表单

ViewportWorkspace 使用静态 MapTabs / MapTab 模板。MapTabs 按 session uid 保留页签实例，只在增删时调整结构；名称、tooltip、当前 / 修改状态更新固定布局。等宽 200–96 px，缩到下限才滚动；滚动不负责选择，已可见的当前地图不移动滚动位置。独立 + 在不溢出时跟随最后一页，溢出时固定右端；状态位在信息按钮与未保存圆点之间切换。

NewMapDialog 发出 image_selected 或 black_requested，由 Workspace 组装到 GridInitWindow 或 ProjectController。纯黑表单先校验范围及登记数值，再生成 PNG，沿用 ProjectStorage.import_asset 的哈希资产导入和 create_map；结束后删除自己生成的临时源。格式和仿真导出不变。搜索强度说明是 analysis_panel.tscn 的常驻 PopupPanel，通过 ? 打开，风险换算例子仍在参数区。

### 监控网页的展示语言

GatewayController 在启动参数尾部加入当前 EditorLocale.current。gateway.settings 登记 external_port / language，共用设置事务锁，保留未知键并报告。Gateway.status 含有效语言及英文 UI 消息的 id / 参数，网页语言更新不进入 Journal。

recording.Projection 的英文摘要与 UI text 元数据仅用于显示；Journal 写盘在投影之前，export 排除 view，所以原始记录与协议字节不受语言影响。Hub 的控制和转发判断不读取语言。浏览器 I18n 对静态 data-i18n 和显式消息渲染，切换时保留行实例、筛选、人工选择、未提交端口和离线 File。错误原因的模板识别仅在 UI 边界进行，不决定协议接受或拒绝。
