# 架构与目录

[返回 README](../README.md) · [开发与验证](development.md) · [后续规划](roadmap.md)

## 目录职责

```text
sim-front/
├── project.godot                 Godot 配置，F5 使用工作区开发入口
├── editor/
│   ├── application.gd/.tscn      应用导航：项目管理页 ↔ 工作区
│   ├── workspace.gd/.tscn        地图生命周期、公共选择与面板刷新
│   ├── controllers/
│   │   ├── terrain_controller.gd 地形库、检查器、工具栏之间的操作协调
│   │   └── scene_document_controller.gd 文本、保存、诊断与场景同步
│   ├── core/                     数据规则与算法，不访问 UI 节点
│   │   ├── project/
│   │   │   ├── project_folders.gd 文件夹校验、创建与打开
│   │   │   └── project_store.gd   项目清单、版本节点文件与底图 IO
│   │   ├── scene/
│   │   │   ├── scene_codec.gd     JSON、节点模式与场景关系校验
│   │   │   └── scene_document_session.gd 草稿、保存基线与诊断状态
│   │   ├── map/
│   │   │   ├── basemap_loader.gd 外部底图兼容读取
│   │   │   ├── grid_calibration.gd 比例计算与地图草稿
│   │   │   ├── map_layers.gd     分类、节点数据与显隐继承
│   │   │   └── map_validation.gd 地图校验
│   │   └── terrain/
│   │       ├── terrain_presets.gd 默认属性模板
│   │       ├── terrain_region.gd 单元格集合、组合属性与占位规则
│   │       └── terrain_geometry.gd 填充区间与多边形边界算法
│   └── ui/
│       ├── project/              项目管理场景及脚本
│       ├── workspace/            地图页签、新建与校准窗口
│       ├── terrain/              地形库、检查器、预设卡片及对应脚本
│       ├── scene/                NodeScriptPanel 节点文本编辑场景
│       ├── canvas/
│       │   ├── map_view.gd/.tscn  共用画布、相机与测量输入
│       │   ├── terrain_canvas_tool.gd 地形笔划的预览 / 提交 / 取消
│       │   ├── map_scene.gd      画布渲染与几何缓存
│       │   └── map_ruler.gd      坐标尺绘制
│       ├── panels/               通用内容面板、菜单、工具栏与状态栏
│       │   ├── map_overview_panel.gd/.tscn 地图概览
│       │   └── output_panel.gd/.tscn 结构化日志与可定位诊断
│       ├── docks/                左侧、右侧与底部停靠区
│       ├── components/           通用停靠页签、RGB 与位选择器
│       ├── icons/ 与 icons.gd    SVG 图标与访问入口
│       ├── editor_style.gd / editor_theme.tres 共享样式
│       └── window_controller.gd  主窗口尺寸与模式
├── fonts/                        字体资源
├── tests/                        验证脚本、开发场景与 example.png
├── tools/                        检查入口、场景树与截图工具
├── docs/                         架构、开发入口与后续规划
└── .godot/                       可重新生成的缓存、日志与预览
```

场景与对应脚本放在同一目录。移动脚本时一起移动 `.gd.uid`，更新 `res://` 引用并重新导入；保留资源旁的 `.import` 配置，`.godot/` 内的导入产物可以重新生成。静态 UI、计算逻辑和开发工具分别维护。

## 代码阅读顺序与职责边界

1. 打开 [application.tscn](../editor/application.tscn) 和 [workspace.tscn](../editor/workspace.tscn)，从 Godot 场景树理解 UI 组成；静态控件在这些场景和子场景中维护。
2. 阅读 [workspace.gd](../editor/workspace.gd)：`_wire` 连接通用信号，`add_map` / `select_map` 管理地图，`select_entity` 同步公共选择，`mark_map_changed` 集中刷新修改标记与面板。
3. 修改 terrain 交互时阅读 [TerrainController](../editor/controllers/terrain_controller.gd)。这是工作区中的一个静态 Node，通过 `setup` 获取具体面板并连接其信号；`update_context` 绑定当前地图 / 节点，控制库页签与工具栏。
4. 修改单元格编辑时阅读 [TerrainCanvasTool](../editor/ui/canvas/terrain_canvas_tool.gd)，再看 [TerrainRegion](../editor/core/terrain/terrain_region.gd) 和 [TerrainGeometry](../editor/core/terrain/terrain_geometry.gd)。前者保存一次笔划的临时状态，后两者处理数据规则与几何。
5. 修改持久化与文本时阅读 [SceneDocumentController](../editor/controllers/scene_document_controller.gd)、[SceneDocumentSession](../editor/core/scene/scene_document_session.gd)、[SceneCodec](../editor/core/scene/scene_codec.gd) 和 [ProjectStore](../editor/core/project/project_store.gd)：控制器协调工作区，session 管理草稿与保存基线，codec 管理格式与校验，store 管理磁盘 IO。
6. 修改画布外观时阅读 [MapScene](../editor/ui/canvas/map_scene.gd)；修改相机与测量时阅读 [MapView](../editor/ui/canvas/map_view.gd)。二者共用于工作区与校准窗口。

`core` 接收明确的数据参数，不查找场景节点，也不弹出对话框。`controllers` 负责一次操作涉及多个面板时的协调、拒绝后的控件恢复和统一刷新。`ui` 场景定义外观，脚本绑定数据、发出用户操作信号；画布工具保存拖动过程，渲染脚本绘图。功能相关的场景和脚本相邻放置，跨功能复用的控件留在 `components`。

```mermaid
flowchart LR
    Panels[地形库与检查器] -->|用户操作信号| Controller[TerrainController]
    View[MapView 输入路由] --> Tool[TerrainCanvasTool]
    Controller --> Region[TerrainRegion 数据规则]
    Tool --> Region
    Controller -->|mark_map_changed| Workspace[EditorWorkspace 面板刷新]
    Tool -->|MapView.map_changed| Workspace
    Region --> Data[当前地图字典]
    Data --> Scene[MapScene 渲染]
    Geometry[TerrainGeometry] --> Scene
```

跨模块使用 `EditorWorkspace.select_entity`、`apply_tool`、`set_layer_visibility`、`request_tree_action`、`mark_map_changed` 等公开入口。`MapView.refresh_hint` / `refresh_terrain_count` 更新提示栏，`DockTabs.get_page_index` 查询页签位置。下划线方法和字段属于实现细节，生产代码不调用其他模块的私有方法。

地图仍采用内存字典，字段约定见下文。`set_preset` 与 `set_attribute` 必须显式传入地图上下文，以便始终执行占位与引用验证；无需为当前阶段添加自动加载单例或全局事件总线。

## 应用与场景

当前 `application/run/main_scene` 为 [tests/scenes/workspace_preview.tscn](../tests/scenes/workspace_preview.tscn)。它实例化完整的 `EditorApplication`，通过原有项目打开接口进入测试底图目录，目录已有 `project.sim.json` 时保留正常项目加载结果；没有清单时才用 `BasemapLoader`、`GridCalibration` 和 `EditorWorkspace.set_map` 初始化演示地图。测试参数、底图与启动脚本集中在 `tests/`；正常应用场景仍从项目管理页开始。返回项目管理页后，测试地图不会再次自动注入。

下面是场景主干，省略布局容器和叶控件：

```text
EditorApplication
├── ProjectManager                创建 / 打开项目文件夹
├── ProjectArea
│   ├── ProjectHeader             项目名称、路径、返回、保存
│   └── EditorWorkspace
│       ├── Layout
│       │   ├── TopBar / StatusBar
│       │   └── WorkspaceMargin / WorkspaceColumns
│       │       ├── LeftDock
│       │       └── InspectorSplit
│       │           ├── ViewportWorkspace
│       │           │   ├── SceneHeader     地图页签与末尾 ＋
│       │           │   └── ViewportSplit
│       │           │       ├── MainWorkspace
│       │           │       │   ├── CanvasWorkspace   常驻 2D 区域
│       │           │       │   │   ├── Toolbar
│       │           │       │   │   └── MapView       共用画布场景
│       │           │       │   └── NodeScriptPanel   常驻节点文本编辑器
│       │           │       └── BottomDock
│       │           │           ├── OutputPanel
│       │           │           ├── ValidationPanel
│       │           │           ├── MapOverviewPanel
│       │           │           └── TerrainPanel     条件页签
│       │           └── InspectorDock
│       ├── TerrainController     terrain 面板操作协调
│       ├── SceneDocumentController 文本编辑、保存、恢复与诊断协调
│       ├── NewMapDialog          底图选项与文件选择
│       ├── GridInitWindow        独立原生窗口，内含另一个 MapView 实例
│       ├── GridSizeDialog        修改已建网格的行列数
│       ├── DeleteMapDialog       删除当前地图；保存后更新清单
│       └── InfoDialog
├── WindowController
├── UnsavedDialog                 保存后继续 / 放弃 / 取消
└── RevertDialog                  重新读取磁盘项目的确认
```

[EditorApplication](../editor/application.gd) 管理项目管理页与工作区的互斥显示，隐藏一方时禁用其处理；这是项目管理页与整个项目区域的导航，不是中心 2D / Script 模式切换。创建项目生成空文件夹，打开时通过 ProjectStore 读取项目清单；无清单的文件夹作为空项目。返回项目管理页或退出时处理未保存内容，只有保存成功或明确放弃后才继续；取消或保存失败保留工作区。Revert 重新读取磁盘项目，有修改时先确认。

[EditorWorkspace](../editor/workspace.gd) 连接窗口、菜单、地图页签和面板。Scene 树显示底图、网格和对象分类；Inspector 在 terrain 上下文显示组合属性，其他节点显示名称、支持的可见性和由 codec 生成的结构属性摘要，地图 / 图片 / 网格保留尺寸与比例信息。底部概览显示地图摘要，Validation 校验纹理、比例、格距和数量，Output 显示文本与 IO 诊断；中心 Script 编辑节点文档，可同时显示底部 Output。FileSystem 浏览当前项目目录，选择已登记节点文件会定位到文本。新建地图通过页签末尾 **＋**、空画布按钮或 Scene → New Map 进入；Scene → Save 保存整个项目，Open、Save As 与 Export 仍待实现。

## 中心工作区与底部停靠区

[viewport_workspace.tscn](../editor/ui/workspace/viewport_workspace.tscn) 在 `ViewportSplit/MainWorkspace` 下静态保留两个铺满中心区域的实例：`CanvasWorkspace` 包含 `Toolbar` 与 `MapView`，`NodeScriptPanel` 包含文档编辑器。顶部 `MenuBarPanel` 的 **2D / Script** 按钮与 `ViewportWorkspace.show_2d` / `show_script` 同步，始终只有一个中心区域可见。两个实例都保留在场景树中；切换模式只改变显示与焦点，不卸载地图、不重建纹理、不销毁控件，也不禁用节点的 process。

`MainWorkspace` 是普通 Control，其 `CanvasWorkspace` 与 `NodeScriptPanel` 按父节点全区域锚定；隐藏画布不改变中心布局。后台 MapView 继续执行 `_process`，目前负责首次适配和提示计时；resize 信号和相机尺寸适配持续有效。切回 2D 时保留地图、纹理、选择和视角，窗口在 Script 模式下改变尺寸也会按原有规则保持手动视角中心或重新适配。切地图仍使用 `_map_states` 捕获与恢复各地图视图，中心 Script 模式保持，编辑器重新绑定当前节点。

进入 Script 前调用 `MapView.cancel_gestures`，取消平移、测量、偏移拖动和未提交的地形预览，并清除 hover。隐藏 MapView 的 `_input` 通过 `is_visible_in_tree` 提前返回，GUI 输入不会命中隐藏控件；workspace 在 Script 模式跳过画布快捷键，菜单 G / C accelerator 同步解绑，回到 2D 恢复。CodeEdit 保留文本操作和应用 / 保存快捷键。返回 2D 时释放编辑器焦点，空地图列表和 `SceneDocumentController.clear` 同样恢复 2D，避免关项目后残留 Script 模式。

`BottomDock` 是 MainWorkspace 的兄弟节点，常驻页为 **Output、Validation、Map overview**，**Terrain** 按当前节点条件启用。打开 Script 不修改底部页签、分栏高度或折叠状态；Output 可以与中心 Script 同时显示。Terrain 选择和底部折叠沿用各自的页签规则，不承担中心模式切换。

## 地图页签与状态

`EditorWorkspace.maps` 保存地图字典，`current_map_index` 标识当前地图，`_map_states` 按相同索引保存修改标记与视图快照。切换前记录视角，切换后恢复。适配模式随画布大小重新适配；手动视角按尺寸变化保持中心位置。

[ViewportWorkspace](../editor/ui/workspace/viewport_workspace.gd) 使用原生 `TabBar`：选中页签通过 `set_tab_button_icon` 在末尾显示信息按钮，自然增加宽度；未选中页签移除该按钮。末尾 **＋** 只触发新建动作，保持当前地图选中。确认校准后追加地图并选中，同名地图自动编号；取消新增保留原有地图与视角。较多页签通过原生滚动浏览。

运行时地图使用下列字典字段；SceneCodec 将它们按节点转换为磁盘 JSON，纹理、渲染缓存和相机临时状态不写入节点文档：

| 地图字段 | 含义 |
| --- | --- |
| `scene_uid` | 场景的稳定 UUID，用于项目清单、目录与跨地图诊断 |
| `name` / `image_path` | 显示名称、运行时底图绝对路径；首次保存后指向项目资产 |
| `image_texture` / `image_size` | 图片纹理、原图像素尺寸 |
| `image_offset` | 相对网格原点的图片偏移，单位为图片像素 |
| `measure_start` / `measure_end` | 唯一测量线的原图像素端点 |
| `real_length_m` / `meters_per_pixel` | 测量线真实长度、每图片像素对应米数 |
| `cell_m` / `cell` | 单元格边长的米数 / 图片像素数，可为小数 |
| `w` / `h` / `grid_visible` | 网格列数 / 行数 / 已初始化并可用的网格标记；实际绘制开关对应 grid 节点的 `visible` |
| `visibility` | 按层或对象键保存本地显隐，未设置时默认显示 |
| `scene_items` | 对象列表：`id`、`name`、`layer`、`type`；terrain 还持有种类与单元格集合 |
| `scene_items[].terrain_preset` / `terrain_cells` | 每个 terrain 的唯一种类 ID / `Vector2i(x,y) → true` 独立坐标集合 |
| `scene_items[].terrain_revision` | 单元格修改版本，用于缓存轮廓；不因相机移动改变 |
| `scene_items[].terrain_attributes` | 按种类 ID 保存的独立属性副本：`visible`、`opacity`、`color`、`collision_layer`、`collision_mask`、`priority`、`can_be_destroyed`、`destroy_timecost`、`destroy_event_trigger` |

| 视图状态 | 含义 |
| --- | --- |
| `cam` / `zoom` / `canvas_size` | 相机位移、缩放、保存时的画布尺寸 |
| `fit` | 是否随窗口尺寸适配地图 |
| `show_grid` / `show_coords` / `selection` | 网格、单元格坐标开关与选中项 |
| `dirty` | 地图修改标记，与视图快照分别存储 |
| `terrain_presets` | 每张地图按 terrain 节点 ID 保存的库选择；取消时同步清空节点种类，保留坐标选区 |

## 节点文本与项目文件

本项目借鉴 Godot 的可读场景文本、节点身份 / 父子关系和外部资源引用组织方式。Godot 的 TSCN 描述节点及其属性，并区分外部资源与内部资源，参见 [TSCN 官方格式说明](https://docs.godotengine.org/en/stable/engine_details/file_formats/tscn.html) 和 [Resources 官方说明](https://docs.godotengine.org/en/stable/tutorials/scripting/resources.html)。这里使用自定义 JSON 模式保存兵棋场景数据；字段校验、模型转换和依赖检查共同组成当前的“类编译”流程，当前没有表达式语言、任意脚本执行或模拟运行器。

完整字段定义见[场景文本格式](scene_format.md)。节点格式版本为 `sim-node / 1`。每个地图具有 `scene_uid`，根节点的空选择键统一为 `map`；固定节点键为 `map`、`image`、`grid`、`entity`、`staticEntity`、`dynamicEntity`、`semantic`、`trigger`、`signal`，对象节点为 `item:<stable id>`。修改显示名称保留身份和文件关联。文档示例：

```json
{
  "format": "sim-node",
  "version": 1,
  "id": "map",
  "type": "Map",
  "parent": "",
  "properties": { "visible": true, "name": "example" }
}
```

`id`、`type`、`parent` 必须与当前树结构对应。`properties` 的必需和可选字段由节点类型定义：地图保存名称与显隐，底图保存路径、尺寸、偏移和可选校准线，Grid 保存尺寸与比例，可视分类保存本地显隐，逻辑分类为空属性对象。普通对象保存名称及其支持的显隐；terrain 另保存 `terrain_preset`、`terrain_cells: [[x,y], …]` 和按种类 ID 分组的完整 `terrain_attributes`。Vector2 转成二元素数组，RGB 转成三个 0～1 分量；32 位 Layer / Mask 保存为非负整数。运行时纹理、terrain_revision、几何缓存和视图快照不属于此格式。

| 模块 | 公开入口及职责 |
| --- | --- |
| [SceneCodec](../editor/core/scene/scene_codec.gd) | `ensure_identity`、`node_keys`、`encode_node`、`node_text` 生成身份和规范文档；`parse_document` 严格解析；`compile_node` / `compile_scene` 在地图副本上应用草稿并校验；`validate_map` / `decode_scene` 验证模型与完整文件集合 |
| [SceneDocumentSession](../editor/core/scene/scene_document_session.gd) | `canonical`、`source_for`、`set_source` 管理有效文本和独立草稿；`validate_source` / `validate_scene` 保存结构化诊断；`discard_source` 放弃草稿；`mark_saved`、`map_dirty`、`project_dirty` 比较保存基线；`path_for` 关联实际节点文件 |
| [SceneDocumentController](../editor/controllers/scene_document_controller.gd) | 静态 Node，经 `setup` 连接面板；`bind_selection` / `show_script` 定位上下文；`apply_active` 提交有效当前文本（恢复模式联合校验场景），`discard_active` 正常模式恢复有效数据、恢复模式恢复磁盘原文，`save_project` 校验所有候选场景再保存，`load_project` / `discard_project` 读取磁盘并恢复工作区，`check_external_changes` 在窗口重新获得焦点时检查外部修改 |
| [ProjectStore](../editor/core/project/project_store.gd) | `save_project(root, maps, current_index, expected_fingerprint)` 写入新版本与清单；`load_project(root)` 返回地图、路径、原文和诊断；`fingerprint_project(root)` 计算清单、引用节点及底图内容摘要以检测外部修改 |

文本输入约 0.35 秒后验证并更新 Output，但不会直接覆盖有效模型。应用成功后更新地图、Inspector 和画布；应用失败保留草稿及上一次有效模型。Inspector / 画布修改重新生成对应规范文本；若同节点还存在以旧属性为基线的草稿，session 报 `SOURCE_CONFLICT`，避免静默覆盖任一来源。正常编辑时，**放弃文本修改只删除当前草稿**；恢复模式保留完整磁盘原文包，因此此按钮恢复该节点最初的磁盘原文，原有错误仍可存在。**Project Revert / 重新读取文件重新读取整个磁盘项目**，由应用处理确认，两者作用范围不同。

JSON 解析拒绝重复键、尾随逗号、非法字符串 / 数字和过深嵌套，再检查未知 / 缺失字段、类型、有限数值、范围及不可变身份。关系校验检查重复对象 ID / 名称、类型与分类、校准比例、当前地图的 eventTrigger 引用及两个已加载 terrain 的共同 Layer 占位。共同占位与重复名称会给涉及的节点分别生成诊断。`compile_scene` 先应用整组草稿再验证关系，保存可一起处理关联的网格 / 底图修改。任何失败都不修改传入的有效地图。

诊断统一使用 `severity`、`code`、`message`、`scene_uid`、`node_id`、`file`、`line` 和 `field`；文件 / 行号可追踪错误来源，字段关系错误尽可能定位到对应属性。OutputPanel 将活动日志与当前诊断分开保存，筛选只影响显示，清空日志不清除未解决错误。点击可定位的诊断切换地图、展开并选择节点、打开 Script 对应行。SceneTreePanel 的错误颜色独立于显隐，隐藏节点仍会标红；NodeScriptPanel 标出错误行。面板仅发信号和显示数据，不拥有模型、草稿或文件 IO。

项目磁盘布局：

```text
selected-project/
├── project.sim.json                       sim-project / 1 清单
├── assets/<sha256>.<image extension>       原始底图内容副本
└── scenes/<scene UUID>/<revision>/nodes/
    ├── map.simnode.json
    ├── image.simnode.json
    ├── grid.simnode.json
    ├── ...                                其他固定分类节点
    └── item-<id>-<key digest>.simnode.json  对象节点
```

清单保存版本、地图顺序、当前地图索引、每个场景的节点键 → 相对文件路径和底图资产列表。ProjectStore 先校验全部场景，拷贝或复用 SHA-256 命名的底图，再写入全新 revision 的节点文件并验证写入内容，最后重命名临时清单完成提交。清单是唯一提交点；保存失败或检测到外部修改时，原清单继续引用上次成功版本，工作区保留全部未保存内容。保存前与提交前都比较文件内容指纹，覆盖节点、底图的外部编辑和删除；管理文件必须位于项目内部的安全相对路径，不能经由符号链接。

窗口重新获得焦点时，controller 比较指纹：没有未保存内容就自动重新加载项目；有修改则保留有效模型和草稿，生成 `EXTERNAL_CHANGE` 诊断，等待用户处理。保存阶段再次检查，避免焦点检测之后的新变化被覆盖。

加载重建纹理并验证实际底图尺寸。某个场景损坏时，store 返回能正常读取的地图、诊断和全部原始文本；controller 尽可能重建可选择的节点，以恢复用地图 / 图片数据维持编辑入口。恢复场景的所有节点磁盘原文均保留为来源，包括依赖损坏节点而暂时无法在恢复模型中应用的有效文件。恢复模式 Apply 统一校验整张场景，Discard 恢复最初磁盘原文，避免用恢复用数据丢失真实校准、引用或地形信息。修复后校验和保存，不会自动覆盖坏文件。清单自身无法解析、节点类型无法识别或结构不可恢复时禁止保存，需修复磁盘文件后重新读取。旧 revision、失败暂存的版本和未使用资产目前不自动删除，因此目录会增长；历史浏览、压缩和清理尚未实现。

新增节点类型或属性必须同时补齐 codec 编码 / 解码 / 验证、Inspector 和有效模型的双向同步，以及 roundtrip 与拒绝输入测试；不能只添加 UI 字段或把新值塞进运行时字典。格式不兼容变更需要版本和迁移方案，详细流程见[开发规范](development.md#节点模式与持久化扩展约定)。

## 场景分类与显隐

[SceneTreePanel](../editor/ui/panels/scene_tree_panel.gd) 使用原生 `TreeItem` 的右侧按钮，保持 Godot 的行选择、折叠、筛选和悬停提示行为。树的顺序固定为：

```text
example                           地图根节点
├── 底图                           图片、测量线与测量文字
├── Grid (45 × 45)                网格线、单元格坐标与悬停格
├── Entity
│   ├── staticEntity              静态实体
│   └── dynamicEntity             动态实体
├── Semantic
├── Trigger                       无显隐按钮
└── Signal                        无显隐按钮
```

[MapLayers](../editor/core/map/map_layers.gd) 集中定义分类和父子关系。根节点、底图、Grid、Entity、两个实体分类及 Semantic 有眼睛按钮；`scene_items` 中可视对象使用 `item:<id>` 键接入相同机制，Trigger / Signal 对象不提供显隐。对象 ID 在同一地图内应唯一，`layer` 为 `staticEntity`、`dynamicEntity`、`semantic`、`trigger` 或 `signal`。

`is_local_visible` 读取本地开关，已加载 terrain 优先读取当前组合的 `visible`；`is_visible` 合并父层状态，隐藏父层不改写子项本地开关。继承隐藏的眼睛变淡，并提示父层已隐藏。工作区将修改写入当前地图的 `visibility`，terrain 同时写入当前组合，并刷新已有树行，避免在原生按钮回调中重建树；同时保留选择和筛选并设置地图修改标记。未加载种类的 terrain 使用地图中的本地开关。底图开关连同测量标注生效，Grid 开关与工具栏 / G 同步；黑色底板、坐标轴与标尺仍作为画布环境保留。terrain 渲染和编辑使用同一父层显隐判定，其余对象图形后续接入。

## 树节点右键操作

Scene 树启用原生右键选中。`SceneTreePanel` 使用 `item_mouse_selected` 在点击处显示共享主题的 `PopupMenu`，通过 `context_action_requested` 把操作交给工作区。地图根节点仅显示删除，Grid 仅显示行列设置，五个具体分类显示 `MapLayers.NODE_TYPES` 对应类型；底图、Entity 总层、具体对象和空白处无菜单。切换地图、刷新树或关闭项目会隐藏并清空旧菜单。

`MapLayers.add_item` 校验类型与分类后创建树节点的数据，使用独立 ID 和显示名称避免重复；可视项和逻辑项沿用原有显隐规则。terrain 初始化为空种类和空坐标集合，其余对象仅有类型数据。工作区标记修改、展开父层并选中新增项；若当前筛选遮住新增项，则清除筛选以显示结果。

[GridSizeDialog](../editor/ui/workspace/grid_size_dialog.tscn) 是固定表单：n 为 X 方向列数，m 为 Y 方向行数，仅接受正整数，总数不超过 `GridCalibration.MAX_CELLS`。确认只修改 `w` / `h`，保留已校准的格距与米数、测量线、偏移、对象及显隐，重新适配画布，并同步 Scene 树、Inspector、概览、工具栏、状态栏和页签提示。

删除先在 `DeleteMapDialog` 确认，再从 `maps` 与 `_map_states` 同时移除当前项，选中相邻地图；删除最后一张后保持项目已打开的空工作区。删除前清除当前地图索引，避免把已删除地图的视角写入其后继的状态槽。两个对话框都绑定当前地图；切换地图即关闭，旧回调也通过字典身份检查阻止操作其他地图。删除先作用于内存地图并设置项目修改标记；下一次保存从当前清单中移除此地图，底图和旧版本文件保留。

## Terrain 地形种类库

`terrain` 表示地形实体群。选中实际类型为 `terrain` 的静态节点时，TerrainController 将对应地图的 `terrain_presets` 编辑状态绑定到 [TerrainPanel](../editor/ui/terrain/terrain_panel.tscn)。底部增加 Terrain 页签并自动展开切换；换到其他树节点后移除页签，恢复此前的底部页签。若用户在 terrain 选中期间手动查看 Output 等其他页，退出 terrain 时保留该页。

[DockTabs](../editor/ui/components/dock_tabs.gd) 通过 `dock_enabled` 元数据控制条件页是否参与页签列表，`dock_title` 指定显示名称。TerrainPanel 仍静态编排在 BottomDock 场景中，以便在 Godot 中编辑；被排除的页隐藏且不影响 Output、Validation、Map overview 三个常驻页。Terrain 启用时加入底部页签，刷新时按控件身份保留当前页。Script 始终位于中心 MainWorkspace，与底部页签列表独立。

[TerrainPresetCard](../editor/ui/terrain/terrain_preset_card.tscn) 显示固定方形色块及预设名称。三种预设依次为 `ground_preset`、`floor_preset`、灰色 `wall_preset`，使用实例独立的 `ButtonGroup`，允许单选与取消，选中卡片显示蓝色边框；末尾 ＋ 为禁用的自定义创建预留入口。共享颜色由 `TerrainPresets` 提供。选择种类修改当前节点的 `terrain_preset`，整群坐标不变；取消同步清空库选择和节点的种类，卸载地形绘制并保留坐标。读取已有群时从其绑定初始化库选择。

[TerrainRegion](../editor/core/terrain/terrain_region.gd) 管理节点自己的 `terrain_cells` 集合，身份为节点 ID 与种类 ID 的二元组合，不能仅按种类聚合。每群独立存储，已加载群在没有共同 Layer 时允许占有相同坐标；未加载种类的选区不占位。坐标使用 `Vector2i`，不依赖网格宽度扁平索引；缩小网格仅隐藏范围外格子，扩大时恢复，编辑始终约束在当前范围。新增与擦除幂等，真实修改增加版本并标记地图已修改。

`ToolbarPanel` 在 terrain 上下文显示涂选、直线添加、矩形添加、矩形边缘、擦除和矩形擦除。六个工具只依赖当前 terrain 及其可见性，不依赖库选择；`TerrainRegion.apply_cells` 同样允许未加载种类的群编辑坐标。可先建立选区再加载种类，卸载后仍可修改选区，重新加载时通过占位检查后所有坐标使用所选种类。隐藏群或父层禁用编辑。

TerrainCanvasTool 用格子坐标插值避免快速涂选漏格。直线添加调用 `TerrainRegion.line_cells` 连接固定起点与当前终点；矩形边缘调用 `rectangle_outline_cells` 只生成四条一格宽的边，去除重复角点并支持单行、单列和单点。直线与矩形类工具每次移动都替换待提交集合，涂选累积鼠标轨迹。添加工具在拖动期间仅更新共享场景的预览，松开后提交；任意一步发生冲突即取消整次操作，不留下部分填涂或修改标记，空心矩形内部的格子不参与占位检查。所有形状最终写入同一 `terrain_cells`，由既有模型、Inspector、codec 与 ProjectStore 同步和保存。刷子擦除直接移除，矩形擦除松开时提交。Esc、切换节点、切换工具、失焦、切到 Script 和开始相机导航会取消未提交预览。画布外释放结束拖动，提交最后的有效预览区域。

`TerrainGeometry.build` 将格子合并为水平填充区间，仅提取外露边，再追踪并简化闭合多边形。相邻格子没有额外粉色内边；角接触保持分离轮廓，内部空洞保留空白和内轮廓。MapScene 以修改版本与网格尺寸缓存几何，相机改变只变换点。渲染依次绘制底图、各群绑定种类的颜色、网格、当前群的浅粉白透明选区提示与细亮粉色边缘。未绑定种类的群不绘制地形，选中时仍显示坐标选区；未选中的群显示当前组合的实际颜色与透明度。切换种类直接重绘颜色，无需重建几何；所有渲染均遵守节点及父层显隐。

## Terrain 检查器与属性所有权

[TerrainInspector](../editor/ui/terrain/terrain_inspector.tscn) 是 InspectorPanel 中的静态条件面板。绑定身份为当前地图、节点 ID 与种类 ID；切换上下文关闭 RGB 弹窗和事件引用菜单，离开 terrain 显示对应普通节点的名称、可见性和结构摘要；地图、图片、Grid 另显示既有地图信息。名称修改节点的显示名称，保留 ID；空名称或与其他对象重名时恢复原值。坐标列表默认折叠，仅在展开且单元格版本或网格尺寸改变时重建，列出当前网格内按 Y / X 排序的 `<x,y>`。画布编辑刷新时保留折叠状态，属性筛选可以显示匹配分组。

`TerrainPresets.attributes` 每次返回全新默认模板，先生成可见、1.0 不透明度、Layer / Mask 各第 1 位、Priority 1.0、单元格地形可摧毁 `false`、时间 `5 tick`、事件引用空字符串，再用对应种类的默认设置覆盖。ground 的 Layer 位掩码为 `1`、Mask 为 `0`、可摧毁为 `false`；wall 的 Layer 位掩码为 `2`（第 2 层）、Mask 为 `0`、可摧毁为 `true`；floor 保持共同默认设置。`TerrainRegion.attributes` 将模板副本首次保存到当前节点的 `terrain_attributes[kind_id]`，此后编辑该副本。节点、地图和种类之间没有共享修改；A → B → A 或卸载 / 重载均恢复 A 的属性。坐标集合仍属于节点，切换种类不清空。未加载种类时属性控件禁用，名称和坐标仍可用。

Visibility 复用 MapLayers 的显隐路径，与树眼睛双向同步，并保留父层继承。透明度 UI 使用 0–100%，模型保存 `opacity = 1 - transparency / 100`；`render_color` 合并当前副本的颜色与不透明度。编辑选区的粉色提示独立绘制。RGB 选色器采用固定大小 PopupPanel，三个通道各有 0–255 滑条与数值框，不修改库卡片颜色。

[CollisionMaskEditor](../editor/ui/components/collision_mask_editor.tscn) 支持 32 位独立多选，前 16 位按 Godot 的两个 4×2 块排列，后 16 位可展开。Layer 参与同层占位互斥，Mask 和 Priority 仍只修改组合数据。TerrainController 校验属性回调的节点与种类仍为当前选中组合，并统一刷新显隐、画布与修改标记。

`destory` 分组默认折叠。`canBeDestoryed` 对应布尔值 `can_be_destroyed`，描述该群内单元格上的 terrain 属性是否可被移除；一次摧毁作用于单个格子的该 terrain 属性，群节点和其他格子保持存在。`Timecost` 对应非负整数 `destroy_timecost`，`eventTrigger` 对应节点 ID 字符串 `destroy_event_trigger`。引用菜单每次打开从当前地图的 Trigger 层读取 `eventTrigger` 类型，显示节点名称、勾选当前引用；无节点时显示没有条目的空菜单，有引用时提供清除操作。保存前验证引用仍属于当前地图且类型正确，重命名只更新显示名称，不改变 ID。摧毁参数目前只存储，不执行模拟或触发事件。

`TerrainRegion.occupancy_conflict` 在当前地图的已加载 terrain 中检查候选坐标与 Layer 位交集，排除当前节点，返回冲突坐标、第一个共同 Layer 及占用者。判定不依赖种类是否相同、可见性、透明度、Mask 或 Priority；Layer 0 不参与占位。保留在缩小网格外的坐标也参与种类 / Layer 变更检查，避免扩大网格后出现重叠。

`apply_cells` 在任何添加前校验整批候选坐标，擦除不受阻。TerrainController 在加载 / 切换种类和修改 Layer 前检查，并将地图传入 `set_preset` / `set_attribute` 的同一保护逻辑。未来种类通过 `preset_attributes` 读取已有副本或默认模板，拒绝时不创建副本。失败后 TerrainPanel 恢复原有种类按钮与选择状态，Inspector 恢复原 Layer 位；模型、版本、坐标及修改标记保持不变。

`MapView.show_terrain_conflict` 将非模态提示显示到 NavigationBar 的 Hint，优先于导航说明，保留右侧格子计数；六秒后恢复普通提示，悬停可查看完整文字。成功操作、切换节点 / 地图及关闭项目会清除旧提示。没有新增警告对话框。

## 共用画布

[map_view.tscn](../editor/ui/canvas/map_view.tscn) 是主工作区与校准窗口共同实例化的画布场景。校准窗口使用独立的实例、Viewport 与相机状态。

| 组件 | 职责 |
| --- | --- |
| [MapView](../editor/ui/canvas/map_view.gd) | 共用画布、相机、缩放、测量、图片拖移、输入路由与视图快照 |
| [TerrainCanvasTool](../editor/ui/canvas/terrain_canvas_tool.gd) | 地形笔划、直线、实心 / 空心矩形添加与擦除、预览、冲突拒绝、提交与取消 |
| [MapScene](../editor/ui/canvas/map_scene.gd) | 黑色底板、裁切底图、透明网格线、地形填充与选区轮廓、测量线与悬停格 |
| [MapRuler](../editor/ui/canvas/map_ruler.gd) | 根据校准格距绘制单元格索引，支持负坐标，低缩放时跳过过密刻度 |
| `NavigationBar` | 画布下方 26 逻辑像素的固定提示栏；左侧操作提示、右侧 terrain 选区计数，Canvas、左标尺和空状态为其预留空间 |

相机适配与命中范围使用扣除标尺、提示栏后的实际画布尺寸。网格、零点坐标轴与标尺共用 `MapView.grid_axis_position`。底图裁切在网格范围内，不生成地形数组或预置实体。

NavigationBar 的 Row 将可缩略的 Hint 与右对齐的 TerrainCellCount 分开编排，计数只在工作区选中 terrain 时显示。`MapScene.terrain_selection_cell_count` 复用缓存几何的填充区间计算格子总数，限制在当前网格范围，矩形拖动时使用预览几何。MapView 在选择、编辑、取消和网格刷新时同步计数；种类加载与卸载不影响坐标数量。

macOS 使用 Command（`KEY_META` / `meta_pressed`），其他系统使用 Ctrl。修饰键 + 左键拖动平移，修饰键 + 滚轮或触控板滚动缩放，缩放保持鼠标下方的世界坐标不变。按键状态单独记录，兼容缺失修饰键标志的滚轮事件；滚动兼容鼠标按钮强度与 `InputEventPanGesture`。相机拖动优先于测量和图片偏移，释放修饰键或左键即停止，画布外释放和失焦也会结束拖动。

未预览时适配完整图片，包括放大小图片；预览后适配固定网格矩形。图片对齐只修改 `image_offset`，网格原点和相机保持不动。

## 底图校准

[NewMapDialog](../editor/ui/workspace/new_map_dialog.tscn) 通过文件选择器读取外部图片。[BasemapLoader](../editor/core/map/basemap_loader.gd) 按签名识别 PNG、JPEG、WebP、BMP，不依赖后缀或 Godot 资源导入。macOS 可通过 `/usr/bin/sips` 将其他编码转成临时 PNG，读取后删除临时文件；源图保持不变。失败时在选项窗口显示错误，成功时把纹理交给初始化窗口。

[GridInitWindow](../editor/ui/workspace/grid_init_window.gd) 设置 `force_native = true`，启用 `MapView.calibration_mode`，管理表单与按钮状态。设计尺寸为 1280×840，默认物理尺寸约为可用桌面面积的一半，通常最小 1100×740，小屏幕上保留系统边缘。图片尺寸不参与定尺寸；右侧表单宽度为 320 逻辑像素，画布扩展，底部操作栏固定，低高度时仅表单滚动。

| 状态 | 可用操作 |
| --- | --- |
| 刚载入 | 测量可用；真实长度为空且禁用；格长 1 m；预览、偏移、确认禁用 |
| 有效测量线 | 真实长度可填写；端点约束到图片范围，线段至少 1 图片像素 |
| 有效长度与数量 | 可点击预览；预计算本身不绘制网格 |
| 有效预览 | 可拖移图片、确认创建地图 |
| 重画 / 长度变更 | 撤销旧预览；重画还清空真实长度并恢复 1 m 格长 |

[GridCalibration.calculate](../editor/core/map/grid_calibration.gd) 集中处理计算，输入必须是有限正数：

```text
米 / 图片像素 = 真实长度(m) / 测量线长度(px)
格距(px) = 单元格长度(m) / (米 / 图片像素)
列数 = ceil(图片宽(px) / 格距(px))
行数 = ceil(图片高(px) / 格距(px))
单元格数量 = 列数 × 行数
```

预计算不分配单元格数组。数量大于 10,000 时警告并禁用预览，恰好 10,000 时允许。只有有效预览才能确认创建；取消、关闭校准窗口或关闭项目都不提交草稿。
