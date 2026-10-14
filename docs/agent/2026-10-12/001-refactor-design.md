# sim-front 架构重构设计

[实施阶段与验收](002-refactor-plan.md)

本文是重构的目标规格。实施按 [phases.md](002-refactor-plan.md) 分阶段进行；每个阶段只实现该阶段列出的范围，但最终形态以本文为准。重构期间，本文优先于 `AGENTS.md` 与 `docs/` 中绑定旧实现的条款（类名、接口名、v1 字段、具体实现手段）；那些文件中关于数据完整性与交互的原则继续有效。

**状态（2026-10-14）**：阶段 0–9 已实施并验收，最终标签 `refactor-p9`。此后 `AGENTS.md` 与 `docs/` 是当前约定；本文、phases.md 以及 `reports/`、`reviews/` 作为设计与验收记录保留，不再随代码更新。

## 0. 背景与已确认决策

### 现状问题

- 选择状态存放在渲染器 `MapScene.selected`，当前地图是 `map_view.map`；工作区与 controller 都从画布读取编辑器状态。
- 没有命令层：修改散落在 `TerrainRegion`、`TerrainCanvasTool`、`_resize_grid`、`MapLayers.set_visible`、`_commit_map` 中直接改字典，再手动调用 `mark_map_changed` 逐个刷新约 12 个面板。
- controller 越过接口操作控件（`script_panel.discard_button.disabled`、`_inspector.terrain.name_edit.text`），依赖整棵 UI 树。
- 同一状态多份副本：修改标记 3 份、网格显示 3 份、地形种类 4 份。
- 每次修改都把所有地图的所有节点重新序列化成 JSON 多次，以比较修改标记。
- 节点类型硬编码在约 6 处；快捷键处理分散在 4 处；校验有两套（`MapValidation` 与 codec）；诊断存储 3 种。
- 模型是无类型 Dictionary，且 `validate_map` 把内存模型当作不可信输入重新校验，导致大量防御代码。

### 已确认决策

| 编号 | 决策 |
| --- | --- |
| D1 | `AGENTS.md` 与 `docs/` 可以修订：保留本意，删除绑定旧实现的条款，最后阶段改写 |
| D2 | 重构后最先开发：对象放置与专用属性、撤销 / 重做。本次重构建好对应扩展点 |
| D3 | 损坏场景以纯文本文档打开，不构造替代模型，不按名称猜节点类型 |
| D4 | 目前没有需要保留的项目数据；格式升级到 v2，不提供 v1 迁移 |
| D5 | 采用分阶段原地重构，每个阶段结束时应用可运行、检查全绿 |
| D6 | 对外契约是导出的场景文件（第 15 节）。项目目录中的清单与节点文件是编辑器私有格式，外部程序不直接读取；存储布局保持第 7 节不变 |
| D7 | 后续方向是编辑器内仿真：运行中向外部程序发送环境状态并请求 agent 动作（第 16 节）。本次重构不实现，只保证不堵路 |
| D8 | 格式演进：读取磁盘文件时，缺失的登记属性补默认值并报 warning；未知属性仍然拒绝；改名、删除才升版本（第 6.5 节） |
| D9 | 借助撤销 / 重做去掉两处便利设计：terrain 不再按种类保存属性副本（B12）；缩小网格时删除范围外的格子（B13） |

D6–D9 在 2026-10-13 的设计评审后加入。阶段 1–3 已完成的代码由 [phases.md](002-refactor-plan.md) 的阶段 3b 对齐。

### 非目标

不实现：对象放置功能本身、自定义地形种类、模拟运行与外部 agent 接口、无底图或程序生成的地图、另存为 / 导入 / 历史版本 / 垃圾回收、已建地图重新校准。不为这些功能预先建抽象。场景导出在本次范围内（第 15 节）。界面外观保持现状，只有第 12 节列出的行为变化。

## 1. 设计原则

### 1.1 边界校验，内部信任

数据只在以下边界被校验：

1. 文本解析：`StrictJson`、`NodeCodec`、项目清单解析。
2. 文件系统 IO：`ProjectStorage`、`ProjectPaths`、`BasemapLoader`、`BasemapCache`。
3. 编辑事务：`SceneTransaction.validate()`，覆盖所有来自 UI、画布工具和文本应用的修改。
4. 用户在表单中输入的文本（数字框、名称框）。

边界之内，模型满足第 3 节的不变式，代码直接读取。以下写法在边界之内禁止出现：

- 对模型数据做 `is Dictionary` / `is Array` / `is String` 等类型检查。
- 对注册属性使用 `props.get("x", 默认值)`，或对已有类型的值再包一层 `str()` / `int()` / `float()` / `bool()`。
- 对自己持有的子节点使用 `is_instance_valid()`，或 `is_node_ready()` 守卫（确有生命周期原因时须在阶段报告中说明）。
- 上游已经保证的条件再检查一遍，例如表单已验证的行列数、调用方已关闭对话框后的过期回调守卫。
- 同一规则在调用方与被调用方各查一遍；规则只在一处执行，调用方使用其返回结果。
- 静默修正非法值（夹取、默认值替换）。非法值返回诊断并拒绝。唯一例外是第 6.5 节：读取磁盘文件时为缺失的登记属性补默认值，并且必须报 warning。

### 1.2 每个状态只有一个持有者

| 状态 | 唯一持有者 |
| --- | --- |
| 项目根目录、打开的文档列表、上次保存时的场景顺序 | `EditorContext` |
| 当前文档 | `EditorContext.active` |
| 场景数据 | `DocumentSession.document`（`SceneDocument`） |
| 选择 | `DocumentSession.selection`，经 `EditorContext.select()` 修改 |
| 当前画布工具 | `EditorContext.tool` |
| 撤销栈与保存点 | `DocumentSession.history`、`DocumentSession.saved_state` |
| 文本草稿 | `DocumentSession.drafts` |
| 磁盘文件路径与磁盘原文 | `DocumentSession.files`、`DocumentSession.disk_texts` |
| 诊断 | `EditorContext.diagnostics` |
| 底图纹理 | `EditorContext.basemaps` |
| 网格是否显示 | `grid` 节点的 `visible` 属性 |
| terrain 当前种类 | terrain 节点的 `kind` 属性 |
| 相机、缩放、坐标显示 | `MapView`；切换文档时快照存入 `DocumentSession.view` |
| 中心 2D / Script 模式 | `ViewportWorkspace` |
| 底部页签与折叠 | `DockTabs` |

面板只缓存渲染所需的派生值（例如几何缓存），不保存上表中任何状态的副本。

### 1.3 所有修改都是事务，面板只观察

```text
UI 意图 / 画布工具 / 文本应用
        │  EditorContext.edit(label, build)
        ▼
SceneTransaction ── validate() 失败 ──► edit_rejected(diagnostics)，模型不变
        │ 成功
        ▼
SceneEdit ──► CommandHistory.push ──► document_edited(session, edit)
                                              │
                         各面板按 edit.changed_ids() 自行刷新
```

不存在 `mark_map_changed` 这类集中刷新函数。修改标记由 `CommandHistory.state_id()` 与保存点比较得出，不做序列化比较。

## 2. 目录与模块

```text
editor/
├── application.gd/.tscn          应用导航、未保存决定（位置不变）
├── workspace.gd/.tscn            组装根：创建状态层与 controller，绑定面板，持有对话框
├── core/                         纯数据与文件服务，不访问场景树 UI
│   ├── scene/
│   │   ├── diagnostic.gd         Diagnostic
│   │   ├── strict_json.gd        StrictJson：严格解析 + 字段行号
│   │   ├── property_spec.gd      PropertySpec
│   │   ├── node_types.gd         NodeTypes：类型注册表
│   │   ├── scene_node.gd         SceneNode
│   │   ├── scene_document.gd     SceneDocument
│   │   ├── scene_rules.gd        SceneRules：节点规则与场景规则
│   │   ├── scene_transaction.gd  SceneTransaction
│   │   ├── scene_edit.gd         SceneEdit
│   │   ├── scene_ops.gd          SceneOps：常用编辑操作
│   │   ├── node_codec.gd         NodeCodec：节点文本 ⇄ SceneNode
│   │   └── scene_export.gd       SceneExport：SceneDocument → 导出场景与 schema
│   ├── project/
│   │   ├── project_folders.gd    创建 / 打开文件夹（保留）
│   │   ├── project_paths.gd      ProjectPaths：项目内安全路径
│   │   └── project_storage.gd    ProjectStorage：清单、节点文件、资产导入、指纹
│   ├── terrain/
│   │   ├── terrain_presets.gd    种类默认属性
│   │   ├── terrain_rules.gd      TerrainRules：形状、占位查询
│   │   └── terrain_geometry.gd   保留
│   └── map/
│       ├── basemap_loader.gd     保留
│       └── grid_calibration.gd   校准计算（保留；推导值在 SceneDocument）
├── state/                        编辑器运行时状态，不引用 Control
│   ├── editor_context.gd         EditorContext（Node）
│   ├── document_session.gd       DocumentSession
│   ├── command_history.gd        CommandHistory
│   ├── source_drafts.gd          SourceDrafts
│   ├── diagnostic_store.gd       DiagnosticStore
│   ├── basemap_cache.gd          BasemapCache
│   └── editor_actions.gd         EditorActions（Node）
├── controllers/
│   ├── project_controller.gd     打开、保存、重新读取、外部修改、新建 / 删除地图
│   └── script_controller.gd      节点文本、草稿、应用、放弃、损坏场景修复
└── ui/
    ├── canvas/
    │   ├── map_view.gd/.tscn     相机、输入路由、工具宿主、提示栏
    │   ├── map_scene.gd          渲染
    │   ├── map_ruler.gd
    │   └── tools/
    │       ├── canvas_tool.gd    CanvasTool 基类
    │       ├── canvas_tools.gd   CanvasTools：工具注册与默认工具规则
    │       ├── select_tool.gd
    │       ├── terrain_paint_tool.gd
    │       ├── measure_tool.gd
    │       └── offset_tool.gd
    ├── components/               通用控件；新增 property_field.gd/.tscn 等属性编辑器
    └── …                         其余面板保留现有位置
```

### 依赖方向

- `core/*` 只依赖 `core/*` 与 Godot 非 UI API。
- `state/*` 依赖 `core/*`；可以继承 `Node`，不得引用任何 `Control`。唯一例外：`EditorActions` 判断焦点控件是否为 `LineEdit` / `TextEdit`。
- `controllers/*` 依赖 `state/*`、`core/*`，以及在 `setup()` 中显式传入的面板的公共方法。
- `ui/*` 依赖 `state/*`、`core/*`。面板之间互不引用；`ui/components/*` 不依赖项目类型。
- 任何模块不调用其他模块以 `_` 开头的成员，测试也一样。

### 旧模块去向

| 旧模块 | 新位置 |
| --- | --- |
| `SceneCodec` | `NodeCodec`、`StrictJson`、`SceneRules`、`NodeTypes` |
| `SceneDocumentSession` | `DocumentSession`、`SourceDrafts`、`DiagnosticStore` |
| `SceneDocumentController` | `ProjectController`、`ScriptController` |
| `TerrainController` | 删除。`TerrainPanel` / `InspectorPanel` 通过 `EditorContext.edit` + `SceneOps` 修改 |
| `ProjectStore` | `ProjectStorage`、`ProjectPaths` |
| `MapLayers` | `NodeTypes`、`SceneDocument.is_visible`、`SceneOps.add_node` |
| `TerrainRegion` | `TerrainRules`（查询与形状）、`SceneOps`（修改） |
| `MapValidation` | 删除。Validation 页显示 `DiagnosticStore` |
| `EditorWorkspace` 中的地图列表、`_map_states`、`mark_map_changed` | `EditorContext` 及其信号 |
| 地图 Dictionary 与 `scene_items` | `SceneDocument` / `SceneNode` |
| `TerrainCanvasTool`、`MapView` 中的测量 / 偏移交互 | `ui/canvas/tools/*` |
| `application.gd`、`workspace.gd`、`node_script_panel.gd`、菜单 accelerator 中的快捷键 | `EditorActions` |

## 3. 场景模型（`core/scene`）

### 3.1 SceneNode

```gdscript
class_name SceneNode extends RefCounted
var id: String
var type: StringName
var parent: String          # 根节点为 ""
var props: Dictionary       # 恰好包含 NodeTypes 为 type 注册的属性，值为运行时类型
var revision: int           # 运行时字段，不保存；同一文档内每个新节点对象取新值

func clone() -> SceneNode   # props 深拷贝，副本可写；revision 不变（由事务重新分配）
func freeze() -> void       # 把 props 以及其中的容器值（cells）设为只读
```

属性都是顶层属性，直接用 `node.props.<name>` 读取，没有路径语法。

### 3.2 SceneDocument

```gdscript
class_name SceneDocument extends RefCounted
var uid: String

static func create(name: String, basemap_path: String, image_size: Vector2i, measure_start: Vector2,
	measure_end: Vector2, real_length_m: float, cell_m: float, columns: int, rows: int) -> SceneDocument
	# 新 UUID v4；9 个固定节点按注册表默认值创建；返回前冻结全部节点

func node(id: String) -> SceneNode       # 不存在返回 null
func has(id: String) -> bool
func ids() -> PackedStringArray          # 固定节点按注册顺序，其后对象按插入顺序
func children(id: String) -> PackedStringArray
func is_visible(id: String) -> bool      # 沿父链继承；没有 visible 属性的节点视为可见
func supports_visibility(id: String) -> bool
func display_name() -> String            # map 节点的 name
func grid_size() -> Vector2i
func meters_per_pixel() -> float         # real_length_m / |measure_end - measure_start|
func cell_px() -> float                  # cell_m / meters_per_pixel()
func next_revision() -> int

# 仅供 SceneEdit 与 NodeCodec.decode_scene 调用：
func put_node(node: SceneNode, index := -1) -> void
func remove_node(id: String) -> int      # 返回原子节点位置
func overlay(replaced: Dictionary, removed: PackedStringArray) -> SceneDocument
	# 浅层叠加视图：未修改的节点共享对象，用于事务校验
```

### 3.3 不变式

1. `props` 的键集合等于注册表中该类型的属性集合，值通过 `PropertySpec.check()`。
2. 文档满足 `SceneRules.check_scene()`：结构完整、id 唯一、引用有效、无同层占位重叠。
3. **已提交的 `SceneNode` 对象不可原地修改。** 每次编辑由事务克隆节点、修改克隆体，提交时整体替换。撤销即换回旧对象。这一条由运行时强制：`SceneDocument.create`、`NodeCodec.decode_scene` 和 `SceneTransaction.commit` 交出的节点都已 `freeze()`，误写会立即报错；只有 `clone()` 得到的副本可写。
4. 只有 `NodeCodec.decode_scene` 和 `SceneEdit.apply/revert` 会改变文档的节点集合。
5. terrain 的所有格子都在当前网格范围内（`CELLS_RANGE`）。

校准窗口持有的草稿文档（第 10.6 节）不登记到 `EditorContext`，也没有历史。它的修改同样通过 `SceneTransaction`（校验 → `commit` → `apply`），不直接改节点。

### 3.4 不放进模型的数据

- 纹理：`BasemapCache`，以资产路径为键。
- 几何缓存：`MapScene`，以节点 id 为键；节点的 `cells` 与缓存时相等就复用。
- 相机、缩放、坐标显示：`MapView`，切换文档时快照到 `DocumentSession.view`。
- 文件路径、磁盘原文、草稿、诊断：`DocumentSession` / `DiagnosticStore`。

## 4. 节点类型注册表（`core/scene/node_types.gd`、`property_spec.gd`）

### 4.1 PropertySpec

| 字段 | 含义 |
| --- | --- |
| `name` | 属性名，也是 JSON 键 |
| `kind` | 见下表 |
| `default` | 新建节点的默认值（运行时类型） |
| `min_value` / `max_value` / `exclusive_min` | 数值范围；vec2 作用于每个分量 |
| `options` | enum 取值 |
| `targets` | node_ref 允许的目标类型 |
| `requires` | 同一节点上另一个属性的名称。那个属性为 `""` 时，本属性在 Inspector 中禁用，并且不写入导出文件（terrain 的种类属性为 `"kind"`） |
| `sim` | 是否属于模拟数据并写入导出文件，默认 `true`。只影响编辑器显示的属性设为 `false` |
| `label` / `group` | Inspector 显示名与分组 |
| `suffix` / `option_labels` | 数值单位后缀 / enum 取值的显示名覆盖；未覆盖的枚举项使用原取值 |
| `editor` | 可选控件提示：`&"hidden"`、`&"percent"`、`&"readonly"`。`readonly` 的属性在创建后不能通过节点文本修改，Inspector 显示为只读标签 |

方法：

- `decode(json_value) -> Variant`：JSON 值 → 运行时值。失败时返回带 code、message、子字段路径的错误对象。
- `encode(value) -> Variant`：运行时值 → JSON 值。
- `check(value) -> String`：校验运行时值（来自 UI 或工具），合法返回空字符串。类型必须严格匹配，不做隐式转换和夹取。

节点文本中未登记的属性报 `UNKNOWN_PROPERTY`，JSON `null` 报 `PROPERTY_TYPE`。缺失的登记属性分两种情况：在 Script 中编辑正常文档时报 `MISSING_PROPERTY`；从磁盘读取整个场景时补默认值并报 warning（第 6.5 节）。

| kind | JSON | 运行时 | 约束 |
| --- | --- | --- | --- |
| `bool` | 布尔 | `bool` | |
| `int` | 无小数部分的数 | `int` | 范围 |
| `float` | 有限数，绝对值 ≤ 1e15 | `float` | 范围 |
| `string` | 字符串 | `String` | 单行、1–256 字符、非空白（用于名称） |
| `enum` | 字符串 | `String` | 属于 `options` |
| `vec2` | `[x, y]` | `Vector2` | 分量有限，可设下限 |
| `size` | `[w, h]` 正整数 | `Vector2i` | 分量 ≥ 1 |
| `color` | `[r, g, b]`，0–1 | `Color`（a = 1） | |
| `bitmask32` | 整数 0–4294967295 | `int` | |
| `cells` | `[[x, y], …]` | `Dictionary[Vector2i, bool]` | 分量 0–2147483647，不重复，≤ 10,000 个；编码按 y、x 排序 |
| `node_ref` | 字符串 | `String` | `""` 或节点 id；目标类型由场景规则检查 |
| `asset_path` | 字符串 | `String` | 形如 `assets/<64 位小写 sha256>.<png/jpg/webp/bmp/avif/heif>` |

### 4.2 固定节点

固定节点的 id 是保留字，对象不能使用（不区分大小写）。

| id | type | parent | 属性（顺序即文本顺序） |
| --- | --- | --- | --- |
| `map` | `Map` | `""` | `name: string`、`visible: bool = true` |
| `image` | `Basemap` | `map` | `visible`、`path: asset_path（readonly）`、`size: size（readonly）`、`offset: vec2`、`measure_start: vec2 ≥ 0`、`measure_end: vec2 ≥ 0`、`real_length_m: float > 0` |
| `grid` | `Grid` | `map` | `visible`、`columns: int 1–10000`、`rows: int 1–10000`、`cell_m: float > 0` |
| `entity` | `Layer` | `map` | `visible` |
| `staticEntity` | `Layer` | `entity` | `visible` |
| `dynamicEntity` | `Layer` | `entity` | `visible` |
| `semantic` | `Layer` | `map` | `visible` |
| `trigger` | `LogicLayer` | `map` | 无属性 |
| `signal` | `LogicLayer` | `map` | 无属性 |

`sim`（第 4.1 节）：所有 `visible` 与 Basemap 的全部属性为 `false`，其余属性为 `true`。对象类型同理；terrain 的种类属性见 4.3 的表。

### 4.3 对象类型

| type | 允许的 parent | 属性 |
| --- | --- | --- |
| `terrain` | `staticEntity` | `name`、`visible`（group Visibility）、`kind: enum("", ground_preset, floor_preset, wall_preset)`、`cells: cells`，以及下表的种类属性 |
| `entrance`、`object` | `staticEntity` | `name`、`visible` |
| `character`、`camera`、`laser` | `dynamicEntity` | `name`、`visible` |
| `area`、`jump` | `semantic` | `name`、`visible` |
| `timer`、`detection`、`eventTrigger` | `trigger` | `name` |
| `noticeCli` | `signal` | `name` |

terrain 的种类属性直接是节点的顶层属性，都设 `requires = "kind"`：

| 属性 | kind | 范围 | group | sim |
| --- | --- | --- | --- | --- |
| `opacity` | float，editor `percent` | 0–1 | Visibility | 否 |
| `color` | color | | Visibility | 否 |
| `collision_layer` | bitmask32 | | Collision | 是 |
| `collision_mask` | bitmask32 | | Collision | 是 |
| `priority` | float | ≥ 0 | Collision | 是 |
| `can_be_destroyed` | bool | | destory | 是 |
| `destroy_timecost` | int | 0–2147483647 | destory | 是 |
| `destroy_event_trigger` | node_ref，targets `eventTrigger` | | destory | 是 |

- 新建 terrain 时，这些属性取注册表默认值。
- `TerrainPresets.kind_attributes(kind)` 返回该种类的预设值（属性名 → 值），取值同现有预设（去掉 `visible`）。加载或切换种类时，`SceneOps.set_terrain_kind` 把它们写入节点。
- `kind == ""` 时这些属性保留原值但不起作用：不绘制、不占位、不导出。

### 4.4 注册表查询

```gdscript
NodeTypes.FIXED_NODES                      # [{id, type, parent}]，有序
NodeTypes.types() -> PackedStringArray     # 全部类型（固定节点类型在前），按登记顺序；schema 用
NodeTypes.props(type) -> Array[PropertySpec]
NodeTypes.spec(type, name) -> PropertySpec # 只按顶层属性名查找；不存在返回 null
NodeTypes.has_prop(type, name) -> bool
NodeTypes.item_types_for(parent_id) -> PackedStringArray   # 树右键菜单
NodeTypes.item_parent(type) -> String                      # 对象类型唯一允许的 parent
NodeTypes.is_item_type(type) -> bool
NodeTypes.is_reserved_id(id) -> bool
NodeTypes.is_valid_id(id) -> bool                          # 节点 id 规则的唯一实现；规则、存储、属性检查都调用它
NodeTypes.new_node(type, id, parent) -> SceneNode          # 使用默认值
```

对象类型登记在一张表里：每个类型一条，写明 parent 和完整的属性列表，共用的 `name` / `visible` 由辅助函数生成。构建注册表的代码中不出现按类型名的分支，其他模块只通过上面的查询函数读取，不直接访问登记表。

新增对象类型或给类型加属性 = 改这张表中的一条登记，并决定每个新属性的 `sim`。只有需要专用编辑体验时，才额外编写 Inspector 分组或画布工具。

### 4.5 规则（`core/scene/scene_rules.gd`）

节点规则 `check_node(node) -> Array[Diagnostic]`（属性逐一通过 spec 之后执行）：

| code | 规则 |
| --- | --- |
| `GRID_LIMIT` | Grid：`columns × rows ≤ 10000` |
| `CALIBRATION` | Basemap：测量两端点不重合，且都在 `[0, size]` 内 |

场景规则 `check_scene(doc) -> Array[Diagnostic]`：

| code | 规则 |
| --- | --- |
| `MISSING_NODE`、`NODE_PARENT`、`NODE_TYPE` | 固定节点齐全；对象的 parent 合法；类型已注册 |
| `DUPLICATE_ID`、`RESERVED_ID`、`NODE_IDENTITY` | id 匹配 `[A-Za-z0-9_.-]{1,128}` 且不是 `.` / `..`；不区分大小写唯一；对象不用保留 id |
| `DUPLICATE_NAME` | 对象名称唯一，涉及的每个节点各生成一条 |
| `NODE_REFERENCE` | 所有 node_ref（包括 `kind == ""` 的 terrain 上的引用）指向存在且类型属于 `targets` 的节点 |
| `CELLS_RANGE` | terrain 的所有格子都在当前网格范围内。每个违反的节点一条诊断，消息含范围外的格子数 |
| `TERRAIN_OVERLAP` | 已加载种类的 terrain 之间，同一格子上 `collision_layer` 有共同位。每对节点各一条诊断，消息含坐标、首个共同 Layer 和对方名称 |

`TERRAIN_OVERLAP` 用「格子 → 已占用的 (节点, 位)」表一次遍历完成，复杂度与格子总数成正比。

`TerrainRules.occupancy_conflict(doc, node_id, cells, kind, layer_bits) -> Dictionary` 给画布预览提供增量冲突查询，返回值与该诊断使用同一组信息（cell、layer、other_id、other_name）。

## 5. 事务与编辑

### 5.1 SceneTransaction

```gdscript
class_name SceneTransaction extends RefCounted
func _init(doc: SceneDocument, label: String) -> void
func node(id: String) -> SceneNode                 # 只读：事务中该节点的当前状态（首次访问时克隆）
func set_value(id: String, name: String, value: Variant) -> bool   # 用 PropertySpec.check 校验；失败记录错误并返回 false
func add_node(parent: String, type: StringName) -> SceneNode       # 生成 id 与名称
func replace_node(node: SceneNode) -> void          # 文本应用：用解析出的节点整体替换；入口处检查 id / type / parent 不变（IMMUTABLE_IDENTITY）、readonly 属性不变（READONLY_PROPERTY）
func remove_node(id: String) -> void
func grid_size() -> Vector2i                         # 事务中的当前网格尺寸
func preview() -> SceneDocument                     # 叠加视图
func validate() -> Array[Diagnostic]                # 已记录的错误 + 被触及节点的节点规则 + 叠加视图的场景规则
func commit() -> SceneEdit                          # 仅在 validate() 为空时调用；冻结进入编辑的节点；没有实际变化时返回 null
```

- **写入契约**：只能通过 `set_value`、`add_node`、`replace_node`、`remove_node` 写入事务。`node(id)` 的返回值只用于读取，不得直接修改其 `props` / `type` / `parent`。因此 `validate()` 不再重复检查属性键集合或节点身份。
- 新 id：先用类型名，冲突时用 `type_2`、`type_3`…，跳过保留 id 和不区分大小写的冲突。新名称：类型名，冲突时为 `type (2)`…
- 被触及节点的 props 与原节点深度相等（Godot 4 的 Dictionary `==` 为深比较）时视为没有变化。全部无变化时 `commit()` 返回 null，不进历史，也不改变修改标记。
- 原文档在整个事务期间不被修改，所以「失败不修改模型」由结构保证。

### 5.2 SceneEdit

```gdscript
class_name SceneEdit extends RefCounted
var label: String
var before: Dictionary    # id → SceneNode；null 表示事务前不存在
var after: Dictionary     # id → SceneNode；null 表示事务后被删除
var structural: bool      # 节点集合发生变化
func apply(doc: SceneDocument) -> void
func revert(doc: SceneDocument) -> void
func changed_ids() -> PackedStringArray
func merge(next: SceneEdit) -> void   # 并入紧随其后的编辑：每个节点的 before 保留较早的，after 取 next 的
```

删除节点时记录原子节点位置，撤销时放回原位。

### 5.3 SceneOps

在事务上组合常用操作的静态函数，供面板和工具使用：

| 函数 | 作用 |
| --- | --- |
| `set_visible(tx, id, value)` | 修改 `visible` |
| `rename(tx, id, name)` | 修改 `name`；名称两端空白先去掉 |
| `add_node(tx, parent, type)` | 新建对象，返回 id |
| `set_terrain_kind(tx, id, kind)` | 修改 `kind`。`kind` 非空时，把 `TerrainPresets.kind_attributes(kind)` 的每个值写入节点，覆盖原值；卸载（`""`）时只改 `kind`，格子与属性值保留 |
| `edit_cells(tx, id, add, remove)` | 增删格子。调用方只传网格内的格子；范围外的格子由 `CELLS_RANGE` 拒绝，这里不过滤 |
| `resize_grid(tx, columns, rows)` | 修改行列，并在同一事务中删除所有 terrain 在新范围外的格子 |

种类属性没有专用函数，直接调用 `tx.set_value(id, name, value)`。

## 6. 节点文本格式 v2 与 NodeCodec

### 6.1 节点文本

```json
{
	"format": "sim-node",
	"version": 2,
	"id": "terrain",
	"type": "terrain",
	"parent": "staticEntity",
	"properties": {
		"name": "terrain",
		"visible": true,
		"kind": "wall_preset",
		"cells": [
			[1, 1],
			[2, 1]
		],
		"opacity": 1.0,
		"color": [0.5, 0.5, 0.5],
		"collision_layer": 2,
		"collision_mask": 0,
		"priority": 1.0,
		"can_be_destroyed": true,
		"destroy_timecost": 5,
		"destroy_event_trigger": ""
	}
}
```

- 外层六个字段都必需，不允许其他字段。`format` 必须为 `sim-node`；`version` 必须为整数 `2`，否则报 `VERSION`（v1 文件同样报此错误）。
- `id`、`type`、`parent` 在文本编辑中不可修改（`IMMUTABLE_IDENTITY`）。
- `readonly` 属性（Basemap 的 `path`、`size`）同样不能在文本中修改（`READONLY_PROPERTY`）。它们只在创建地图、读取项目和修复损坏场景时确定，这三处都对照实际资产：创建时取自导入的图片，读取与修复时经过 `BasemapCache.load`。
- `properties` 按 spec 顺序输出。
- 规范文本由 `NodeCodec.write` 生成，导出文件共用同一个输出器。规则：
  - tab 缩进，末尾一个换行。对象每个键一行，写成 `"键": 值`。
  - 元素全是数字的数组写在一行，元素之间用 `, ` 分隔，例如 `[1, 1]`、`[0.5, 0.5, 0.5]`。其他数组每个元素一行，所以 `cells` 每个坐标占一行。
  - 空数组写 `[]`，空对象写 `{}`。
  - 标量用 `JSON.stringify(value, "", false, true)` 输出：浮点数始终带小数点或指数，整数不带。
  - `vec2` 与 `color` 的分量在运行时是 32 位浮点。`PropertySpec.encode` 为每个分量写出能读回同一分量的最短十进制数：从 6 位有效数字试到 9 位，取第一个读回后相等的。这样输入 `[0.1, -12.25]` 写回的仍是 `[0.1, -12.25]`，而不是 32 位值展开成 double 的 `[0.10000000149011612, -12.25]`。
- 磁盘文件名为 `<id>.simnode.json`。

### 6.2 StrictJson

`StrictJson.parse(source) -> StrictJsonResult`，结果包含 `ok`、`value`、`message`、`line`，以及 `lines: Dictionary`（JSON 路径 → 行号，例如上面的文本中 `properties.cells[1]` → 13）。

- 拒绝注释、尾随逗号、重复键（含 Unicode 转义后重复）、非标准数值、字符串中的控制字符、嵌套超过 64 层、值后多余内容。
- 不含小数点和指数的数字解析为 `int`，否则为 `float`；超出 int64 的整数报错。
- 字符串 token 可以借用 Godot `JSON.parse_string` 解码转义。不再先扫描再调用 `JSON.parse` 整体解析第二遍。
- 项目清单与节点文本共用。

### 6.3 NodeCodec API

```gdscript
class_name NodeCodec
const FORMAT := "sim-node"
const VERSION := 2
static func encode(node: SceneNode) -> Dictionary
static func text(node: SceneNode) -> String                                  # 规范文本：write(encode(node))
static func write(value: Variant) -> String                                  # 第 6.1 节的输出器
static func parse_node(source: String, file := "", fill_missing := false) -> NodeParseResult
	# 结果含 node（失败为 null）、diagnostics（错误）、warnings、lines
	# fill_missing 为假：缺失的登记属性报 MISSING_PROPERTY
	# fill_missing 为真：缺失的登记属性取注册表默认值，每处一条 PROPERTY_DEFAULTED warning
static func decode_scene(uid: String, sources: Dictionary, files: Dictionary) -> SceneDecodeResult
	# sources / files 的键是清单中的节点 id；解析出的 id 必须等于键（NODE_ID）
	# 依次：逐节点 parse_node(fill_missing = true) → 结构与场景规则 → put_node（固定节点按注册顺序，对象按清单顺序）→ 冻结节点
	# 结果含 document、diagnostics（错误）、warnings；有错误时 document 为 null，warnings 为空
static func outline(sources: Dictionary) -> Array[Dictionary]
	# 损坏场景树用：[{id, type, parent, ok}]，只做严格 JSON 解析与外层字段读取，不推测类型
	# id 始终是清单键（文件身份）；文本中声明的 id 与键不一致时 ok = false
static func field_line(lines: Dictionary, path: String) -> int   # 最近父路径的行号；找不到时为 1
```

诊断的 `line` 来自 `StrictJson.lines` 中对应字段路径的行号；找不到时取最近的父路径行号。不再使用全文 `find` 匹配字段名。

### 6.4 Diagnostic

```gdscript
class_name Diagnostic extends RefCounted
var severity: StringName = &"error"     # &"error" 或 &"warning"
var code: String
var message: String
var scene_uid: String
var node_id: String
var file: String
var line: int = 1
var field: String                        # "properties.cells[3]"
```

只保留这八个字段，删除 `node_key`、`path` 兼容别名。信息级消息是日志，不是诊断。

`message` 面向用户，使用中文，与界面和旧诊断保持一致；`code` 使用英文大写常量，供测试和程序判断。

### 6.5 格式演进

- **新增属性不升版本。** 旧文件缺少新属性时，`decode_scene` 补注册表默认值，并为每处生成 warning `PROPERTY_DEFAULTED`（带节点、字段和文件）。这样的文档打开后就是「已修改」；保存后磁盘文件成为完整的规范文本，warning 随之消失。
- 上一条只适用于从磁盘读取整个场景（打开项目、修复损坏场景）。在 Script 中编辑正常文档时，草稿缺少属性仍报 `MISSING_PROPERTY`，不自动补全。
- 未知属性始终是错误。因此**改名、删除属性、改变取值含义或收紧范围**必须把 `NodeCodec.VERSION` 加一，并在解析之后、属性解码之前增加一步迁移（旧版本的外层对象 → 当前版本的外层对象）。目前没有这样的变更，不预先建迁移框架。
- 新增对象类型不影响旧文件。新增固定节点属于不兼容变更。
- 导出文件有独立的版本号（第 15 节），规则相同：只增加字段或属性时版本不变，外部读取方应忽略不认识的字段。

## 7. 项目存储 v2（`core/project`）

项目目录是编辑器私有格式（D6）。外部程序读取第 15 节的导出文件，不依赖这里的清单与路径规则。

### 7.1 清单 `project.sim.json`

```json
{
	"format": "sim-project",
	"version": 2,
	"revision": "1791723551-22549-252968300",
	"current_scene": "a13fa4e4-e7d3-4cab-9845-84fb12b186d1",
	"scenes": [
		{
			"uid": "a13fa4e4-e7d3-4cab-9845-84fb12b186d1",
			"name": "example",
			"nodes": {
				"map": "scenes/a13fa4e4-…/1791723551-…/map.simnode.json",
				"terrain": "scenes/a13fa4e4-…/1791723551-…/terrain.simnode.json"
			}
		}
	]
}
```

- 键集合固定，未知或缺失报 `PROJECT_SCHEMA`；格式或版本不符报 `PROJECT_VERSION`。
- `uid` 为小写 UUID v4，项目内唯一。
- `nodes` 的顺序就是文档节点顺序。每个路径必须匹配 `scenes/<uid>/<revision 段>/<id>.simnode.json`，文件名与键一致。
- `name` 只用于损坏场景的页签显示。
- 资产列表由各场景 Basemap 节点的 `path` 推导，不单独保存。

### 7.2 ProjectPaths

`ProjectPaths.resolve(root, relative) -> String`：合法时返回绝对路径，否则返回 `""`。规则：

- 非空，不是绝对路径，不含 `\` 或 `:`。
- 每段非空、不是 `.` / `..`，且是合法文件名。
- 已存在的各段都不是符号链接，中间段不是文件。

每次 IO 只解析一次。`ProjectStorage`、`BasemapCache` 和资产导入都使用它。

### 7.3 ProjectStorage API

```gdscript
class_name ProjectStorage
const MANIFEST := "project.sim.json"
static func load_project(root: String) -> ProjectSnapshot
static func save_project(root: String, scenes: Array[SceneSnapshot], current_scene: String,
	expected_fingerprint: String) -> ProjectSaveResult
static func import_asset(root: String, source_path: String) -> AssetImportResult   # 返回相对路径与已解码 Image
static func fingerprint(root: String) -> String
```

结果使用小型 RefCounted 类，不使用带大量可选键的 Dictionary：

- `ProjectSnapshot`：`manifest_ok`、`fingerprint`、`current_scene`、`scenes: Array[SceneSnapshot]`、`diagnostics`（只含项目目录与清单级诊断）。
- `SceneSnapshot`：`uid`、`name`、`document`（损坏时为 null）、`files`（id → 相对路径）、`texts`（id → 原文）、`diagnostics`（该场景的读取与解码诊断，不复制到项目级列表）、`warnings`（读取时补默认值的 warning，第 6.5 节）。
- `ProjectSaveResult`：`ok`、`fingerprint`、`scenes`（新的 files / texts）、`diagnostics`。

### 7.4 读取

1. `ProjectFolders.open(root)`。
2. 没有清单：返回空项目，`manifest_ok = true`。
3. 用 `StrictJson` 解析清单并做结构检查。失败时 `manifest_ok = false`、没有场景、只有项目级诊断。之后禁止保存，直到重新读取成功。
4. 逐个场景：路径经 `ProjectPaths` 解析后读取文本。文件缺失时诊断 `READ_NODE`，文本记为 `""`。然后调用 `NodeCodec.decode_scene`：成功得到 `document`；失败时 `document = null`，全部原文保留在 `texts`。
5. 计算指纹。

纹理不在存储层加载，由 `BasemapCache` 负责（第 8.6 节）。

### 7.5 保存

前提：没有损坏文档、`manifest_ok`、所有草稿已应用（由 `ProjectController` 保证）。

1. `fingerprint(root) == expected_fingerprint`，否则报 `EXTERNAL_CHANGE`。
2. `revision = "<unix 秒>-<pid>-<usec>"`。
3. 逐个场景、逐个节点：`text = NodeCodec.text(node)`。若与 `SceneSnapshot.texts[id]` 相同且旧文件仍存在，复用旧路径；否则写入 `scenes/<uid>/<revision>/<id>.simnode.json`。检查 Basemap 的资产文件存在，否则报 `ASSET_MISSING`。
4. 任何失败：返回诊断，清单保持原样。已写出的暂存文件保留，不自动删除。
5. 把清单写入临时文件 `.project.sim.<revision>.tmp`；再次比较指纹，变化则删除临时文件并报 `EXTERNAL_CHANGE`；最后重命名覆盖清单（失败报 `COMMIT_MANIFEST`）。
6. 返回新指纹，以及每个场景的 files / texts。

写文件：解析一次路径 → 创建父目录 → 写入 → 检查 `get_error()`。不回读比对。

### 7.6 资产导入

- 创建地图时（校准确认后）立即调用 `import_asset`。源文件只读；内容复制为 `assets/<sha256>.<实际格式扩展名>`，同名同内容直接复用。模型中的 Basemap `path` 始终是项目相对路径。
- 删除不再需要的绝对路径 / 相对路径转换、保存时复制资产、保存后回写路径等逻辑。
- 未保存就放弃的地图留下的资产文件保持现状，属于将来垃圾回收的范围。

### 7.7 指纹

`sha256` 覆盖两部分：清单字节，以及清单引用的每个节点文件（按路径排序，取路径加内容 sha256，缺失文件记为 `missing`）。清单不存在时为固定常量。

资产不计入指纹：资产按内容寻址，读取时由 `BasemapCache` 校验文件名中的哈希；保存时检查资产存在。窗口获得焦点时因此不再反复对大图片做哈希。

## 8. 编辑器状态层（`state/`）

### 8.1 EditorContext（Node，位于 workspace 场景中）

```gdscript
signal project_changed                      # 打开、关闭、重新读取：面板整体重建
signal documents_changed                    # 列表、顺序、名称、修改标记
signal active_document_changed
signal document_replaced(session)           # 损坏文档修复成功等整体替换
signal document_edited(session, edit: SceneEdit, reverted: bool)
signal edit_rejected(diagnostics: Array[Diagnostic])
signal selection_changed(id: String)
signal tool_changed(tool: StringName)
signal commit_pending_requested             # 保存 / 退出前请面板提交正在输入的字段（同步）
signal notice(message: String)              # 状态栏短提示
signal log_message(message: String, severity: StringName)
signal project_saved                        # 保存成功之后
signal source_requested(line: int)          # 请显示当前节点的文本（切到 Script）；line > 0 时把光标移到该行
signal output_requested                     # 用户命令失败并留下了诊断：请显示 Output 页

var project_root: String
var documents: Array[DocumentSession]
var active: DocumentSession                 # 没有文档时为 null
var tool: StringName = &"select"
var diagnostics: DiagnosticStore
var basemaps: BasemapCache
var actions: EditorActions

func open_project(root, sessions, current_uid) -> void
func close_project() -> void
func add_document(session) -> void
func remove_document(session) -> void
func move_document(session, index: int) -> void
func activate(session) -> void
func select(id: String) -> void
func selected_id() -> String
func selected_node() -> SceneNode
func reveal(uid: String, node_id: String, line := 0) -> void
func set_tool(tool: StringName) -> void
func edit(label: String, build: Callable, merge_key := "") -> Array[Diagnostic]   # 作用于 active
func edit_in(session, label: String, build: Callable, merge_key := "") -> Array[Diagnostic]
func validate_drafts(session) -> Array[Diagnostic]   # 演练；正常文档写入 draft:<uid>，损坏文档写入 scene:<uid>
func apply_drafts(session) -> Array[Diagnostic]      # 正常文档：一个可撤销编辑；损坏文档：整体修复
func undo() -> void
func redo() -> void
func is_project_dirty() -> bool
func mark_saved(result: ProjectSaveResult) -> void
```

- `edit()`：新建事务 → 执行 `build(tx)` → `validate()`。失败时发出 `edit_rejected` 和 `notice(第一条消息)`，返回诊断；成功且有变化时 `history.push`、`edit.apply`，依次发出 `document_edited` 和 `documents_changed`。若被修改的节点有草稿，随后对该文档执行一次 `validate_drafts`，以产生或清除 `SOURCE_CONFLICT`。
- `validate_drafts(session)`：在事务上对每个草稿执行 `NodeCodec.parse_node` → 检查 id / type / parent 不变（`IMMUTABLE_IDENTITY`）→ `replace_node` → `validate()`，再加上冲突检查。只演练不提交，结果写入 `draft:<uid>`。损坏文档没有事务可用：用 `disk_texts` 叠加草稿演练 `NodeCodec.decode_scene`，结果写入 `scene:<uid>`，与修复失败时使用同一通道，避免同一错误显示两次。
- `apply_drafts(session)`：
  - 正常文档：与 `validate_drafts` 相同的事务，通过后作为一个编辑「应用文本」提交，并清空草稿与 `draft:<uid>`；失败时什么都不应用。
  - 损坏文档：用 `disk_texts` 叠加草稿，作为整套原文调用 `NodeCodec.decode_scene`。成功后整体替换文档：清空历史，`saved_state = -1`（内容已不同于磁盘），清空草稿与 `scene:<uid>`，把解码的 warnings 写入 `load:<uid>`，加载底图，发出 `document_replaced`；失败时把诊断写入 `scene:<uid>`。
- 编辑让当前选择的节点不再存在时（撤销新建等）：先把该会话的选择改回 `map`，再发出 `document_edited`，最后发出 `selection_changed`。这样处理 `document_edited` 时，正常文档的 `selected_node()` 总是有效，面板不需要为「选择暂时不存在」写分支。
- 项目修改标记：任一文档 `is_dirty()`，或文档 uid 顺序不等于上次保存的顺序（新建、删除、重排）。
- **带草稿的节点不能被移除。** 提交编辑、撤销或重做如果会让某个带草稿的节点从文档中消失，整个操作被拒绝：文档、历史和草稿都不变，发出 `edit_rejected` 与 `notice`，诊断 code 为 `DRAFT_PENDING`。用户先应用或放弃草稿再操作。因此草稿对应的节点始终存在，不会出现选不中、也放弃不了的草稿。
- `open_project` 不改写各会话的 `saved_state`，它由 `ProjectController` 在建立会话时设置（第 9.1 节）。
- `mark_saved` 清除所有 `load:<uid>` 通道，并在最后发出 `project_saved`；`remove_document` 清除该文档的 `scene:`、`draft:`、`load:` 通道。
- **连续编辑合并为一个撤销步骤。** `edit` 的 `merge_key` 非空，并且等于该文档历史栈顶记录的 key 时，新编辑并入栈顶记录（`SceneEdit.merge`），不新增撤销步骤；`document_edited` 仍然每次都发。`select`、`activate`、`set_tool`、`undo`、`redo`、`apply_drafts`、`mark_saved` 之后栈顶记录封口（`history.seal()`），此后的编辑另起一步。滑条、数值框这类连续控件用「节点 id + 属性名」作 key，并在一次操作结束时（拖动结束、提交输入、失去焦点、弹窗关闭）自行封口。没有这一条，拖一次颜色滑条会产生上百条记录，把 200 步历史和保存点全部挤掉。
- `reveal(uid, node_id, line)`：激活该文档 → 选择节点 → 发出 `source_requested(line)`。树的文本图标、Inspector 的「文本」按钮、Output / Validation 的诊断点击、FileSystem 的节点文件选择都调用它，面板之间不需要互相引用。
  - 调用方手里的节点 id 可能已经过期：撤销新建之后，`files` 里还登记着那个节点的文件；`EXTERNAL_CHANGE` 诊断可能指向只存在于磁盘上的节点。所以 `reveal` 先检查目标有文本可显示：正常文档要求 `document.has(node_id)`，损坏文档要求 `disk_texts.has(node_id)`。不满足时什么都不做。
  - `select` 不做这个检查。它的调用方（树的行、画布、刚创建的节点）给出的 id 总是有效的。
- `output_requested` 由执行用户命令的一方在命令失败时发出：保存中止或失败、应用文本失败、发现外部修改且项目有未保存内容。输入过程中的防抖校验不发出它。

### 8.2 DocumentSession（RefCounted）

```gdscript
var uid: String
var document: SceneDocument            # null 表示损坏，只有文本
var manifest_name: String              # 损坏时的显示名称
var history := CommandHistory.new()
var drafts := SourceDrafts.new()
var files: Dictionary                  # id → 上次读取 / 保存的相对路径
var disk_texts: Dictionary             # id → 上次读取 / 保存的磁盘原文
var saved_state := -1                  # -1：内存内容与磁盘不同，且撤销无法回到磁盘状态（新建、修复、读取时补过默认值）
var selection := "map"
var view: Dictionary                   # MapView 视图快照，只有 UI 使用

func is_broken() -> bool
func display_name() -> String
func is_dirty() -> bool
	# drafts 非空，或（正常文档）history.state_id() != saved_state
	# 损坏文档的草稿以 disk_texts 为规范文本，等于原文时不存在草稿
func source_text(id) -> String
	# 草稿 > 正常文档的规范文本 > 损坏文档的 disk_texts
```

### 8.3 CommandHistory

```gdscript
const LIMIT := 200
func push(edit: SceneEdit, merge_key := "") -> void
	# 清空 redo。merge_key 非空且等于栈顶记录的 key：并入栈顶记录并换一个新序号；否则入栈并分配递增序号
func seal() -> void                    # 栈顶记录不再接受合并
func undo(doc: SceneDocument) -> SceneEdit
func redo(doc: SceneDocument) -> SceneEdit
func can_undo() -> bool
func can_redo() -> bool
func next_undo() -> SceneEdit          # 下一次 undo 将撤销的编辑；没有时为 null
func next_redo() -> SceneEdit          # 下一次 redo 将重做的编辑；没有时为 null
func state_id() -> int                 # 栈顶 edit 的序号；栈空时为 0，历史被截断过则为最早仍可达状态的序号
func clear() -> void
```

用自增序号而不是 Godot `UndoRedo.get_version()`：撤销后再提交新编辑时，版本号可能与保存点重合，序号不会。超过上限时丢弃最旧的记录；保存点如果被丢弃，修改标记会保持为真，直到下次保存，这是正确结果。`clear()` 不重置已分配的序号，后续编辑不会复用旧序号。

### 8.4 SourceDrafts

```gdscript
func set_text(id, text, canonical) -> void   # 等于 canonical 时删除草稿；首次建立时 base = canonical
func text(id) -> String
func base(id) -> String
func has(id) -> bool
func ids() -> PackedStringArray
func is_empty() -> bool
func remove(id) -> void
func clear() -> void
```

冲突判定：草稿存在，且 `base` 不等于该节点当前的规范文本，即为 `SOURCE_CONFLICT`。只在含草稿的节点被编辑后，以及对草稿做校验时计算。

### 8.5 DiagnosticStore

```gdscript
signal changed
func set_channel(channel: String, items: Array[Diagnostic]) -> void   # 空数组删除该通道
func clear_prefix(prefix: String) -> void
func all() -> Array[Diagnostic]
func for_scene(uid: String) -> Array[Diagnostic]
func for_node(uid: String, id: String) -> Array[Diagnostic]
```

| 通道 | 内容 | 何时清除 |
| --- | --- | --- |
| `project` | 清单、保存 IO、外部修改 | 成功读取或保存 |
| `scene:<uid>` | 损坏场景的解码诊断、底图加载问题 | 修复成功、重新读取、文档删除 |
| `draft:<uid>` | 该文档当前草稿集合的校验结果（含冲突） | 草稿为空、应用成功、文档删除 |
| `load:<uid>` | 读取时补默认值的 warning（第 6.5 节） | 保存成功、重新读取、文档删除 |

清空 Output 活动日志不影响 DiagnosticStore。

### 8.6 BasemapCache

```gdscript
func texture(doc: SceneDocument) -> Texture2D   # 该文档 Basemap 的纹理；资产不可用，或纹理尺寸不等于 image.size 时返回 null
func load(root: String, doc: SceneDocument) -> Diagnostic   # 成功返回 null
	# ProjectPaths.resolve → 读字节 → 校验 sha256 与文件名一致（ASSET_HASH）
	# → BasemapLoader 解码（IMAGE_DECODE）→ 尺寸等于 image.size（IMAGE_SIZE）
	# 资产本身的问题（UNSAFE_PATH / ASSET_MISSING / ASSET_HASH / IMAGE_DECODE）：移除该路径的纹理
	# IMAGE_SIZE 是这篇文档的问题：纹理照常缓存，只返回诊断，不影响引用同一资产的其他文档
func put(path: String, image: Image) -> void # 导入后直接放入
func clear() -> void
```

底图加载失败时，文档仍正常打开，诊断写入 `scene:<uid>`，画布显示无底图状态。

### 8.7 EditorActions（Node）

```gdscript
signal state_changed
signal triggered(id: StringName)    # 每执行一次动作发出一次；测试据此核对一次按键只执行一次
func add(id: StringName, callable: Callable, shortcut: Shortcut = null, scope := &"global",
	enabled := Callable(), checked := Callable(), text_safe := false, title := "") -> void
func has(id) -> bool                # 菜单绑定时区分还没有注册的动作（Application 后注册的、阶段 8 的导出）
func trigger(id: StringName) -> bool
func is_enabled(id) -> bool
func is_checked(id) -> bool
func title(id) -> String            # 菜单文字
func shortcut_for(id) -> Shortcut   # 菜单项上显示的快捷键
func shortcut_text(id) -> String
func refresh() -> void
static func key_shortcut(key: Key, primary := false, shift := false) -> Shortcut   # primary：macOS 为 Command，其他为 Ctrl
var scope_active: Callable     # (scope) -> bool，由 workspace 提供
var blocked: Callable          # () -> bool，任一模态窗口打开时为 true
```

- 菜单项与动作的对应关系写在 PopupMenu 节点的 `metadata/actions` 里（菜单项 id → 动作 id）。菜单文字、可用、勾选和快捷键显示都取自动作。
- `EditorActions` 节点的 `process_mode` 为 ALWAYS。项目管理页显示时工作区被禁用，退出和窗口模式的快捷键仍要可用。

- 全部快捷键都由 `EditorActions._input` 一处处理。顺序：`blocked()` 为真则忽略 → 找到匹配的动作 → 焦点在 `LineEdit` / `TextEdit` 且动作 `text_safe == false` 时忽略 → `scope_active(scope)` 为假时忽略 → `enabled` 为假时忽略 → 触发并标记事件已处理。
- 作用域：`global`；`canvas` 仅在中心为 2D 时；`script` 仅在中心为 Script 时。作用域只影响快捷键；菜单项是否可用只由 `enabled` 决定。
- `MenuBar` 调用 `set_process_shortcut_input(false)`，菜单项上的 accelerator 只用于显示，避免一次按键触发两次。

| 动作 id | 快捷键（macOS 用 Command，其他用 Ctrl） | 作用域 | text_safe | 可用条件；勾选状态 |
| --- | --- | --- | --- | --- |
| `project.save` | Mod+S | global | 是 | 项目已打开 |
| `project.revert` | | global | | 项目已打开 |
| `project.close` | | global | | 项目已打开 |
| `app.quit` | Mod+Q | global | 是 | 始终 |
| `map.new` | Mod+N | global | | 项目已打开 |
| `map.delete` | | global | | 有当前文档 |
| `grid.resize` | | global | | 当前文档正常 |
| `scene.export` | Mod+E | global | 是 | 当前文档正常 |
| `edit.undo` | Mod+Z | global | 否（文本框保留自己的撤销） | 当前文档正常且可撤销 |
| `edit.redo` | Mod+Shift+Z | global | 否 | 当前文档正常且可重做 |
| `view.toggle_grid` | G | canvas | 否 | 当前文档正常；勾选 = `grid.visible` |
| `view.toggle_coords` | C | canvas | 否 | 当前文档正常；勾选 = MapView 的坐标显示 |
| `view.fit` | Home | canvas | 否 | 当前文档正常 |
| `view.zoom_in` / `view.zoom_out` | | canvas | | 当前文档正常 |
| `view.focus_mode` | Tab | global | 否 | 项目已打开 |
| `view.fullscreen` | F11 | global | 是 | 始终；勾选 = 全屏 |
| `view.maximize` | F10 | global | 是 | 始终 |
| `mode.canvas` | | global | | 始终；勾选 = 中心为 2D |
| `mode.script` | | global | | 有当前文档；勾选 = 中心为 Script |
| `script.apply` | Mod+Enter | script | 是 | 当前文档有草稿 |
| `script.discard` | | script | | 选中节点有草稿 |
| `help.canvas` | | global | | 始终 |
| `tool.<tool id>` | | canvas | | 该工具对当前选择可用；勾选 = 当前工具 |

- 「项目已打开」指 `project_root` 非空；「当前文档正常」指 `active` 非空且不是损坏文档。要求当前文档正常的动作在其他情况下不可用，因此它们的回调不需要再判断。
- `project.close`、`app.quit` 由 Application 注册（它持有未保存确认），其余由 Workspace 注册。保存按钮、Script 面板的保存与重新读取按钮都通过触发动作完成。
- 没有对应动作的菜单项（Open、Save As、Delete Selected、Test Run）和运行 / 暂停 / 停止按钮保持禁用。View 菜单的窗口模式与窗口尺寸子菜单不进动作表，仍由 MenuBarPanel 的信号连到 WindowController。

## 9. Controllers

### 9.1 ProjectController（Node）

`setup(context: EditorContext)`。不引用任何面板；日志通过 `context.log_message`，提示通过 `context.notice`。

| 方法 | 流程 |
| --- | --- |
| `open(root)` | 清空全部诊断通道与底图缓存 → `ProjectStorage.load_project` → 为每个场景建 `DocumentSession`（正常 / 损坏），并设置 `saved_state`：没有 warnings 的场景为 `history.state_id()`，有 warnings 的为 -1 → `basemaps.load` → 写诊断通道（warnings 写入 `load:<uid>`）→ `context.open_project` |
| `save() -> bool` | 发出 `commit_pending_requested` → `manifest_ok == false` 时中止 → 每个有草稿的文档调用 `context.apply_drafts`（损坏文档在这一步尝试整体修复），任一失败则中止 → 仍有损坏文档时中止 → `ProjectStorage.save_project` → 成功后 `context.mark_saved`。中止或失败时给出 `notice` 并发出 `output_requested` |
| `revert()` | 重新 `open(root)`；确认对话框仍由 Application 负责 |
| `check_external_changes()` | 窗口 `focus_entered` 时调用。指纹没变则返回；项目干净则 `open(root)`；否则重新读取磁盘文本，与 `disk_texts` 比较，为每个变化的节点生成 `EXTERNAL_CHANGE`，找不到具体节点时生成一条项目级诊断，然后发出 `output_requested`。同一份外部修改只报告一次：记住已报告的指纹，指纹再次变化才重新报告 |
| `create_map(draft, source_path)` | `import_asset`（失败只写日志与 `notice`，不写入诊断通道）→ 在草稿上用一个事务写入 Basemap `path` 与去重后的名称（名称冲突时自动编号）→ `basemaps.put` → `context.add_document` → 激活 |
| `delete_map(session)` | `context.remove_document`，清除该文档的诊断通道 |
| `export_scene(session, path) -> bool` | 发出 `commit_pending_requested` → 有草稿时 `context.apply_drafts(session)`，失败则中止 → `SceneExport.save(session.document, path)` → 结果写入日志，失败时同时发出 `notice`。不改变修改标记 |

`save` 把损坏文档的检查放在应用草稿之后。用户在 Script 里改好了损坏的节点、还没点应用就保存，这时应当直接修复并保存。先检查的话保存会被拒绝，而草稿已经通过校验，Output 里没有任何诊断可看。

### 9.2 ScriptController（Node）

`setup(context, script_panel: NodeScriptPanel)`。只负责 Script 面板与状态层之间的绑定，草稿的校验与应用逻辑都在 `EditorContext`。

- **绑定**：监听 `selection_changed`、`active_document_changed`、`document_edited`、`document_replaced`、`diagnostics.changed`，把当前节点的 `source_text`、文件路径、修改状态和诊断推给 NodeScriptPanel。程序写入文本时不触发编辑信号，这个保证由 NodeScriptPanel 内部的标记负责，controller 不再设第二个标记。Script 面板不可见时不生成文本，只记下需要刷新，显示时再绑定；否则每次画布编辑都会为选中的节点重新生成并替换整份文本。收到 `source_requested(line)` 且 `line > 0` 时把光标移到该行。
- **编辑**：`text_edited` → `drafts.set_text(id, text, canonical)`（损坏文档的 canonical 为 `disk_texts[id]`）→ `documents_changed` → 0.35 秒防抖后 `context.validate_drafts(session)`。
- **应用**（`script.apply`）：`context.apply_drafts(session)`；失败时发出 `context.output_requested`。
- **放弃**（`script.discard`）：删除当前节点的草稿。正常文档回到当前规范文本，损坏文档回到 `disk_texts` 中的磁盘原文。

## 10. UI 层

### 10.1 Workspace（组装根）

- 在场景中静态放置 `EditorContext`、`EditorActions`、`ProjectController`、`ScriptController`。
- `_ready()`：依次 `setup` 各 controller，对每个面板调用 `bind(context)`，注册动作，提供 `scope_active` / `blocked`。
- 持有对话框（新建地图、校准窗口、网格行列、删除地图、导出文件、信息）和专注模式。
- 选择变化时用 `CanvasTools.default_for(selected_node, context.tool)` 决定当前工具。
- 转接视图信号：`MapView` 的悬停格与缩放变化交给状态栏和工具栏。面板之间不直接引用，这类转接只在这里做。
- 当前文档变化时关闭网格行列与删除地图对话框，所以对话框的回调不需要判断目标是否过期。打开项目时把各停靠区页签恢复到默认页，并退出专注模式。
- 不保存任何文档状态。目标在 250 行以内。

### 10.2 面板职责

| 面板 | 读取 | 写入 |
| --- | --- | --- |
| `SceneTreePanel` | 当前文档节点树（损坏时用 `NodeCodec.outline`）、显隐、当前场景的诊断；选择变化时展开并滚动到选中行 | `select`；文本图标 → `reveal`；眼睛按钮 → `SceneOps.set_visible`；右键：`NodeTypes.item_types_for` → `SceneOps.add_node`；删除地图、修改行列 → 触发动作 |
| `InspectorPanel` | 选中节点 + 注册表；map / image / grid 显示推导信息（m/px、每格像素、格子总数）；节点文件路径、草稿与诊断状态；损坏文档显示空状态 | 属性行 → `edit`（连续控件带 `merge_key`）；「文本」按钮 → `reveal`；被拒绝后从模型重新绑定 |
| `TerrainPanel` | 选中 terrain 的 `kind` | `SceneOps.set_terrain_kind`；被拒绝后重新绑定 |
| `ToolbarPanel` | `CanvasTools.available_for(selected)`、当前工具、动作状态 | `set_tool`、触发动作 |
| `MapView` | 当前文档、纹理、当前工具；`edit_rejected` 中的占位冲突（显示在提示栏）；损坏文档显示「场景已损坏，请在 Script 中修复」 | 只通过工具写入 |
| `ViewportWorkspace` | 文档列表与名称、修改标记、当前文档；选择（选中 terrain 时启用并切到 Terrain 页，离开时恢复之前的页与折叠状态）；`source_requested`（切到 Script）；`output_requested`（切到 Output 页）；没有文档时回到 2D | `activate`；`map.new` |
| `StatusBarPanel` | 工具、修改标记、`notice`；hover 格子与缩放由 Workspace 从 MapView 转接 | — |
| `OutputPanel` | `log_message`、`diagnostics.all()` | 点击带场景与节点的诊断 → `reveal(scene_uid, node_id, line)` |
| `ValidationPanel` | `diagnostics.for_scene(active.uid)` 与项目级诊断，按节点分组的问题列表 | 点击同 Output；已经选中的那一行再次点击也要定位（Tree 默认不为已选中的行再发信号，需要 `allow_reselect`） |
| `MapOverviewPanel` | 当前文档摘要 | — |
| `MenuBarPanel` | `EditorActions`（文字、可用、勾选、快捷键文本） | `trigger` |
| `NodeScriptPanel` | 由 ScriptController 推送 | 发出 `text_edited` |
| `FileSystemPanel` | 项目目录；`project_changed` 与 `project_saved` 时重新扫描 | 选中的文件是某个文档 `files` 中登记的节点文件时 → `reveal` |

面板只在必要时刷新：`document_edited` 带来 `changed_ids()` 和 `structural`；场景树只在结构或名称变化时重建，其余情况原地更新行。

severity 为 warning 的诊断显示在 Output 与 Validation 中，不让树节点标红，也不阻止保存。

Output 与 Validation 的汇总数字统计各自范围内的全部诊断（Output 是所有场景，Validation 是当前场景加项目级），不随 severity 筛选变化。筛选只决定列表里显示哪些。

### 10.3 Inspector

- **通用属性行**：按 `NodeTypes.props(type)` 生成，按 `group` 分成可折叠区段（区段骨架与行模板放在 `.tscn`，行由注册表实例化）。
- **控件映射**：bool → CheckBox；int / float → SpinBox；enum → OptionButton；color → `RGBColorEditor`；bitmask32 → `CollisionMaskEditor`；vec2 → 两个 SpinBox；node_ref → 菜单按钮，从文档中列出 `targets` 类型的节点，并提供清除（取代 terrain 专用的事件菜单）；cells → 格子数量加可折叠坐标列表；asset_path / readonly → 只读标签；`percent` 以 0–100% 显示。
- **`requires`**：属性的 `requires` 所指属性为 `""` 时，该行禁用。terrain 中 `kind == ""` 时种类属性全部禁用，并提示「未加载地形」。
- **名称输入**：回车或失去焦点时提交；收到 `commit_pending_requested` 时立即提交。
- **提交正在输入的字段**：收到 `commit_pending_requested` 时，只提交正在编辑的那个输入框，不对所有数值框调用 `apply()`。SpinBox 的文本只在重绘时刷新：Inspector 隐藏（专注模式、切到别的页签）或同一帧内刚重新绑定时，文本还是旧值，`apply()` 会把旧值写回模型。数值框用 `get_line_edit().is_editing()` 判断，不用 `has_focus()`：回车之后焦点还留在框里，但已经不在编辑。
- **数值精度**：
  - 数值框不能改变用户没有编辑的值。vec2 的两个分量各自提交，没有编辑的那个分量取模型中的值，不取另一个数值框显示的值。
  - 浮点数值框按固定小数位显示：步长取 0.0001，箭头的增量另设。步长不能设为 0：SpinBox 会按 16 位小数显示，2.3 显示成 `2.2999999999999998`。
  - 模型中的值位数更多时，显示四舍五入后的值；用户不编辑这个字段，模型中的值就不变。
  - 提交的值是框里显示的那个十进制数：`round(v × 10000) / 10000`。直接取 SpinBox 的值会带上二进制尾数（输入 0.0001 得到 `9.999999999999999e-05`），并原样写进节点文本。
  - 百分比按整数百分点显示和提交：步长 1，提交 `round(v) / 100`。只做这一次除法；先得到带小数的百分数再除以 100 会带出尾数（0.07% 得到 `0.0007000000000000001`）。
- **显示名称**：属性的显示名称与单位来自注册表（`label` 等），属性行组件里不放按属性名写的名称表或分支。
- **terrain**：不再有单独的 TerrainInspector 脚本逻辑，现有分组（Name、Cells、Visibility、Collision、destory）全部由注册表分组生成。可以保留 `terrain_inspector.tscn` 作为该类型的分组布局模板。

### 10.4 MapView 与 MapScene

**MapView**负责：

- 相机：平移、缩放、适配，以及窗口尺寸变化时的规则（与现在一致）。
- 导航修饰键、坐标换算、悬停格。
- 提示栏：工具提示、notice、选区格数。
- 托管当前工具：不在导航时，把左键手势转发给当前工具。左键松开在 `_input` 里转发，画布内外都只走这一条路径，一次手势只结束一次。
- `cancel_gestures()`、`capture_view()` / `restore_view()`。
- 隐藏时用 `is_visible_in_tree()` 阻断输入。
- 当前文档被编辑（包括撤销 / 重做）时取消未完成的手势；网格行列变化时重新适配视图。
- 两个显示开关 `grid_enabled`、`measurement_enabled`，默认为真，只有校准窗口会关闭它们（第 10.6 节）。

**MapScene**负责渲染：底图、网格（`grid_enabled` 为真时）、所有可见且已加载种类的 terrain 的填充、选中 terrain 的选区轮廓、Basemap 测量线（`measurement_enabled` 为真时），以及 `tool.draw(scene)` 的叠加层。几何缓存以节点 id 为键，节点的 `cells` 与缓存时相等就复用，不因改名或改颜色而重建。

`hover_changed` 只携带格子坐标，删除一直传空字符串的 `terrain_name` / `entity_text` 参数。

### 10.5 画布工具

```gdscript
class_name CanvasTool extends RefCounted
var id: StringName                    # 由 CanvasTools.create 填入
var view: MapView
var context: EditorContext            # 校准窗口中为 null
var active := false                   # 手势进行中；MapView 据此转发拖动、松开和 Esc
var preview_active := false           # 有选区预览。擦掉全部格子时预览是空集合，但仍然有效
func hint() -> String
func cursor() -> Control.CursorShape
func press(cell: Vector2i, image_point: Vector2) -> void
func drag(cell: Vector2i, image_point: Vector2) -> void
func release(cell: Vector2i, image_point: Vector2) -> void
func cancel() -> void
func leave_canvas() -> void           # 鼠标离开画布；刷子据此不把离开点和重新进入的点连起来
func draw(scene: MapScene) -> void
func preview_cells() -> Dictionary    # preview_active 为真时的选区预览
func selection_count() -> int         # 提示栏右侧的「已选 N 格」；不适用时为 -1
```

`CanvasTools` 是一张登记表，每个工具一条：工厂、适用的节点类型、是否为该类型的默认工具、是否出现在工具栏、名称、图标、提示文字。

- `available_for(node) -> Array[StringName]`：terrain → `select` 加 6 个 terrain 工具；其他 → `select`。
- `default_for(node, current)`：当前工具不可用时，terrain 回到 `terrain_brush`，其他回到 `select`。
- `create(id) -> CanvasTool`、`toolbar_ids()`、`title(id)`、`button_info(id)`。
- 工具栏按钮由登记表生成（按钮模板是 `canvas_tool_button.tscn`），状态栏的工具名称也取自登记表。新增一个工具只需要一个子类加一条登记。
- 面板里不按工具 id 写判断。「选中的节点隐藏时，哪些工具禁用」这类规则也放进登记表。

| 工具 | 行为 |
| --- | --- |
| `select` | 点击画布选中 `grid`（与现在一致） |
| `terrain_brush` / `line` / `rect` / `rect_outline` / `erase` / `erase_rect` | 一个 `TerrainPaintTool` 类，按模式区分。拖动期间只更新预览：添加用 `TerrainRules.occupancy_conflict` 增量检查，冲突则取消整次手势并显示提示。松开时一次 `edit("绘制地形", SceneOps.edit_cells)`，对应一个撤销步骤 |
| `measure` | 校准窗口：画测量线，结束时把两个端点回调给窗口 |
| `offset` | 校准窗口：拖动时把新的底图偏移回调给窗口 |

`measure` 与 `offset` 不持有也不修改文档，由校准窗口通过草稿事务写入（第 10.6 节）。

取消时机与现在一致：Esc、切换节点或工具、窗口失焦、进入 Script、开始相机导航、切换文档。当前文档被编辑（包括撤销 / 重做）时也取消。Esc 由 MapView 自己处理，不进动作表。

### 10.6 校准窗口

- 持有私有草稿 `SceneDocument`。开始时用 `SceneDocument.create` 创建，占位值必须满足第 3.3 节的不变式：测量线取底图上边缘（`(0, 0)` 到 `(宽, 0)`），`real_length_m = 1`，`cell_m = 1`，行列各为 1，Basemap `path` 用注册表默认值。
- 以 `MapView.set_document(draft, texture)` 显示，开始时 `grid_enabled` 与 `measurement_enabled` 都为假，占位值不会被画出来。
- 窗口对草稿的每次修改都是一个事务：新建 `SceneTransaction` → `set_value` → `validate()` → `commit()` → 有变化时 `apply(draft)`，不进历史。`MeasureTool` / `OffsetTool` 只把结果回调给窗口。
- 显示开关跟随表单状态：
  - 测量完成（线段不短于 1 个图片像素）并把两个端点写入草稿后，`measurement_enabled = true`；开始重新测量时置假，进行中的线由 `MeasureTool` 绘制。
  - 测量被取消（Esc、窗口失焦、开始相机导航）时，`MeasureTool` 通知窗口，窗口回到「尚未测量」的提示文字。之前的测量在开始重新测量时已经清空，不恢复。
  - 点击预览，把行列、`cell_m`、`real_length_m` 写入草稿后，`grid_enabled = true`；重新测量或修改长度时置假。
- 草稿始终满足第 3.3 节的不变式，确认时不再校验一遍，直接 `map_created(draft, source_path, image)` 交给 `ProjectController.create_map`。
- 表单、按钮状态与计算规则不变，计算仍由 `GridCalibration.calculate` 完成。

### 10.7 中心模式与底部停靠区

要求不变：`CanvasWorkspace` 与 `NodeScriptPanel` 常驻、互斥显示；后台画布继续 process 和处理 resize；进入 Script 前调用 `cancel_gestures`；BottomDock 独立于中心模式；删除最后一张地图或关闭项目时回到 2D。

快捷键改由动作作用域控制，不再在 Script 模式下增删 G / C 菜单 accelerator。

## 11. 关键流程

1. **选择**：树 / 画布 / 诊断点击 → `context.select(id)` → `selection_changed` → 树高亮、Inspector 绑定、TerrainPanel 与 Terrain 页签显隐、工具栏、MapView 提示、Script 绑定；workspace 用 `CanvasTools.default_for` 设置工具。
2. **Inspector 修改**：属性控件 → `context.edit` → 成功则发出 `document_edited`，相关面板刷新，`documents_changed` 更新修改标记；失败则发出 `edit_rejected`，Inspector 重新绑定，状态栏提示，占位冲突同时显示在 MapView 提示栏。
3. **涂选**：工具预览 → 松开 → 一次编辑 → 一个撤销步骤。拖动过程中不产生 `document_edited`。
4. **文本输入**：草稿 → 修改标记立即更新 → 防抖校验 → `draft:<uid>` 诊断 → Output / 树 / Script 错误行。
5. **应用文本**：当前文档全部草稿作为一个事务；成功则一个撤销步骤并清空草稿，失败则不应用任何内容。
6. **保存**：提交正在输入的字段 → 应用所有文档的草稿 → 检查损坏文档与清单 → 存储 → `mark_saved` → `project_saved`（FileSystem 重新扫描）、日志。任何一步中止或失败都发出 `output_requested`。
7. **打开损坏项目**：损坏场景作为文本文档；树来自 outline，画布显示损坏提示；修复后 Apply 整体解码 → `document_replaced`。
8. **外部修改**：窗口获得焦点 → 比较指纹 → 项目干净则重新读取；有修改则生成 `EXTERNAL_CHANGE` 并保留内存内容。
9. **撤销 / 重做**：`history.undo/redo` → `document_edited(reverted)` → 与正常编辑相同的刷新路径 → 选择回退。撤销到保存点时修改标记自动消失。
10. **切换地图**：`capture_view` 存入当前 session → `activate` → `restore_view`，恢复该文档的选择；工具由 `CanvasTools.default_for` 按新的选择重新确定。
11. **导出**：`scene.export` → 文件对话框 → `ProjectController.export_scene` → 写出导出文件。项目文件与修改标记不变。

## 12. 行为变化清单

| 编号 | 变化 |
| --- | --- |
| B1 | terrain 显隐只在节点上，不再按种类分别记忆 |
| B2 | Script 的「应用」一次应用当前文档的全部草稿 |
| B3 | 刷子擦除在拖动中预览，松开时提交（一个撤销步骤），不再逐次移动直接修改 |
| B4 | 损坏场景以纯文本打开，画布显示损坏提示 |
| B5 | 底图在创建地图时即复制到 `assets/`，而不是首次保存时 |
| B6 | 保存时复用内容未变的节点文件，只为变化的节点写新 revision 文件 |
| B7 | v1 项目无法打开，报不支持的版本 |
| B8 | Validation 页显示当前场景的诊断问题列表，取代 `MapValidation` 的固定检查 |
| B9 | 新增撤销 / 重做（Mod+Z、Mod+Shift+Z），覆盖所有场景编辑；文本框内保留自己的撤销 |
| B10 | 地形不透明度在 Inspector 中以「不透明度 0–100%」显示，不再显示为透明度 |
| B11 | G 切换网格显示属于场景编辑（可撤销、计入修改标记），与现在计入修改标记的行为一致；C（坐标显示）仍是视图状态 |
| B12 | terrain 的种类属性直接保存在节点上，不再按种类各存一份。加载或切换种类时写入该种类的预设值，之前的修改不会自动恢复，用撤销找回。`AGENTS.md` 中「未加载种类的属性副本必须完整往返」随之失效 |
| B13 | 缩小网格时，范围外的 terrain 格子在同一步中删除；重新放大不会恢复，用撤销找回。所有格子始终在网格内 |
| B14 | 规范文本中纯数字数组写在一行，`cells` 每个坐标一行 |
| B15 | 打开缺少属性的旧文件时补默认值并报 warning，文档显示为已修改；在 Script 中编辑时缺少属性仍是错误 |
| B16 | 新增场景导出（Scene → Export），以及 headless 的导出与 schema 工具 |
| B17 | Basemap 的 `path` 与 `size` 不能在 Script 中修改。原先在新图片可加载且尺寸一致时允许修改 |
| B18 | 带未应用草稿的节点不能被移除：撤销新建该节点的操作会被拒绝，并提示先应用或放弃草稿 |
| B19 | Tab 只要焦点不在文本框里就切换专注模式。原先有控件获得焦点时 Tab 被用于焦点遍历，专注模式不会触发 |

## 13. 测试策略

- **公共夹具** `tests/helpers/verify_suite.gd`（`class_name VerifySuite extends SceneTree`）：`check()`、`frames()`、`temp_dir()`（结束时清理）、`finish(title)`，输出格式保持 `<标题> verification: N checks, M failures`，以兼容 `verify.sh`。
- **纯模型测试**（headless，不实例化 UI）：
  - `verify_strict_json`：拒绝规则、行号表。
  - `verify_scene_model`：注册表、PropertySpec 每种 kind 的解码 / 编码 / 检查、规则、事务、SceneEdit 的应用与撤销。
  - `verify_node_codec`：每种节点类型往返、外层与属性拒绝、字段行号、`outline`。
  - `verify_project_storage`：读写往返、节点文件复用、指纹、外部修改、路径与符号链接、资产导入与哈希校验、损坏场景保留原文、损坏清单。
  - `verify_editor_state`：EditorContext、历史、修改标记、草稿冲突、诊断通道、选择回退。
  - `verify_scene_export`：导出结构、`sim` / `requires` 过滤、字节稳定、headless 工具、schema。
- **必须覆盖的性质**：
  - **往返**：包含所有节点类型和所有属性 kind 的文档，经「文本 → 解析」与「保存 → 读取」后深度相等，第二次保存的文本逐字节一致。
  - **失败不修改**：每种被拒绝的编辑之后，文档节点对象与 `history.state_id()` 都不变。
  - **撤销 / 重做**：每个 `SceneOps` 操作做、撤销、重做后深度相等；撤销到保存点时修改标记为假。
  - **拒绝表**：每种 kind 的类型错误、范围外、缺失、未知、`null`。
  - **冻结**：文档中每个节点的 `props` 及其 `cells` 都是只读（`is_read_only()`）；`clone()` 的副本和事务中的节点可写；撤销 / 重做换回的是原来的冻结对象。
  - **连续编辑合并**：同一 `merge_key` 的连续编辑只占一个撤销步骤，一次撤销回到最初的值；封口之后的编辑另起一步。
  - **补默认值**：缺少属性的磁盘文本能读成正常文档，每处一条 warning，保存后再读没有 warning；同样的文本作为草稿时被拒绝。
- **UI 测试**：保留现有覆盖（中心模式、输入隔离、页签、地形交互、原生布局），改写为只通过公共 API 和真实输入事件驱动，不访问 `_` 开头的成员。
- **临时项目**：自动测试使用临时项目目录，不写入 `tests/fixtures/`。
- **出错即停**：测试脚本出错后协程中断，到不了 `finish()`。`VerifySuite` 在断言失败时立即结束，通过日志钩子发现运行 / 脚本错误时也结束并报告位置；20 秒内没有任何检查或帧等待也结束。`verify.sh` 的单套件时间上限只作最后的保险。

## 14. 文档与开发约定

最后阶段改写 `AGENTS.md`、`README.md`、`docs/architecture.md`、`docs/development.md`、`docs/scene_format.md`、`docs/roadmap.md`：

- `AGENTS.md` 只保留原则与扩展流程：新增节点类型 / 属性 = 注册表 + 规则 + 测试；所有修改走事务；边界校验原则（第 1.1 节）；状态唯一持有者；模块依赖方向；保存与损坏恢复要求；中心模式与底部停靠区要求；验证命令。
- `docs/scene_format.md` 改写为 v2 规格，内容来自第 4、6、7 节；其中导出文件格式（第 15 节）单独成章，写给外部读取方。
- `docs/roadmap.md` 写入第 16 节的仿真方向。
- `docs/architecture.md` 按本文第 2、8–11 节改写，删除像素级或计时级实现细节。
- 删除 `docs/refactor/` 中只用于过程的内容前，先与验收者确认。

## 15. 场景导出（对外契约）

外部程序（RL 环境、模拟器、分析脚本）只读取导出文件。导出文件是解析完毕的模拟数据，不含编辑器显示状态；读取方不需要了解清单、节点文件或注册表默认值。

### 15.1 导出文件

每个场景一个文件，建议扩展名 `.simscene.json`，文本由 `NodeCodec.write` 生成：

```json
{
	"format": "sim-scene",
	"version": 1,
	"uid": "a13fa4e4-e7d3-4cab-9845-84fb12b186d1",
	"name": "example",
	"grid": {
		"columns": 45,
		"rows": 45,
		"cell_m": 20.0
	},
	"nodes": [
		{
			"id": "terrain",
			"type": "terrain",
			"parent": "staticEntity",
			"properties": {
				"name": "terrain",
				"kind": "wall_preset",
				"cells": [
					[1, 1],
					[2, 1]
				],
				"collision_layer": 2,
				"collision_mask": 0,
				"priority": 1.0,
				"can_be_destroyed": true,
				"destroy_timecost": 5,
				"destroy_event_trigger": ""
			}
		}
	]
}
```

- `name` 是 Map 节点的名称。`grid` 是 Grid 节点中 `sim == true` 的属性。
- `nodes` 只含对象节点，按文档顺序。固定节点不导出；对象的 `parent` 已说明它属于哪个分类。
- `properties` 只含 `sim == true` 的属性，按 spec 顺序，用 `PropertySpec.encode` 编码。属性的 `requires` 所指属性为 `""` 时，该属性不输出。因此未加载种类的 terrain 只有 `name`、`kind: ""` 和 `cells`，读取方不会误用它的碰撞属性。
- `id` 是对象在场景内的稳定身份。引用（`node_ref`）的值就是目标的 `id`，运行期消息（第 16 节）也用它指代对象。
- 隐藏（`visible == false`）不影响导出，隐藏的对象照常输出。
- 坐标：格子 `[x, y]` 从 0 开始，`x` 向右对应列，`y` 向下对应行，满足 `0 ≤ x < columns`、`0 ≤ y < rows`（由 `CELLS_RANGE` 保证）。`cell_m` 是格子边长的米数。
- 版本规则见第 6.5 节。

### 15.2 SceneExport

```gdscript
class_name SceneExport
const FORMAT := "sim-scene"
const VERSION := 1
static func encode(doc: SceneDocument) -> Dictionary
static func text(doc: SceneDocument) -> String                 # NodeCodec.write(encode(doc))
static func save(doc: SceneDocument, path: String) -> String   # 写入同目录临时文件后重命名；成功返回 ""，失败返回消息
static func schema() -> Dictionary                             # 第 15.4 节
```

位于 `core/scene`，不访问 UI 和 `state/`。`encode` 对所有类型使用同一条规则，不出现按类型名的分支。只接受正常文档，损坏场景不能导出。

### 15.3 入口

- **编辑器**：动作 `scene.export`（Scene → Export），当前文档正常时可用。打开文件对话框，默认文件名为 `<场景名>.simscene.json`，然后调用 `ProjectController.export_scene`。导出的是内存中的当前有效模型，包括尚未保存的修改；有草稿时先应用。
  - 对话框第一次打开时定位到项目目录的上一级，之后沿用上次选择的目录。不使用进程的工作目录：从终端启动时它是编辑器仓库，从 Finder 启动的应用通常是 `/`。
- **命令行**：`tools/export_scene.gd` 读取磁盘上已保存的项目（`ProjectStorage.load_project`）。

  ```sh
  godot --headless --no-header --path <编辑器目录> -s res://tools/export_scene.gd -- <项目目录>                        # 列出场景：uid、名称、是否可导出
  godot --headless --no-header --path <编辑器目录> -s res://tools/export_scene.gd -- <项目目录> <uid 或名称> <输出文件>  # 导出一个场景
  ```

  - 名称匹配到多个场景、找不到场景、场景损坏或写入失败时，打印原因并以非零退出码结束。读取时的 warning 打印到标准错误，不阻止导出。
  - 项目目录与输出文件必须是绝对路径，相对路径直接报错。Godot 的 `--path` 会把进程的工作目录切到编辑器目录，相对路径会被解析到那里，而不是调用者所在的目录。导出成功时打印输出文件的绝对路径。
  - `--no-header` 去掉 Godot 打印在标准输出第一行的版本横幅。用脚本读取输出时必须加。

### 15.4 Schema

`SceneExport.schema()` 把注册表输出为数据，`tools/dump_schema.gd` 把它按 `NodeCodec.write` 的格式打印到标准输出（调用时加 `--no-header`）。外部读取方用它生成校验或类型定义，不必手抄类型与范围。

```json
{
	"format": "sim-schema",
	"node_version": 2,
	"export_version": 1,
	"fixed_nodes": [
		{"id": "map", "type": "Map", "parent": ""}
	],
	"types": {
		"terrain": {
			"parent": "staticEntity",
			"properties": [
				{"name": "kind", "kind": "enum", "default": "", "sim": true, "options": ["", "ground_preset", "floor_preset", "wall_preset"]}
			]
		}
	}
}
```

（示例为说明结构而压缩了换行，实际输出遵循 `NodeCodec.write` 的规则。）`types` 包含固定节点类型和对象类型；固定节点类型的 `parent` 为 `""`。每个属性输出 `name`、`kind`、`default`（已编码）、`sim`，以及有值的 `min`、`max`、`exclusive_min`、`options`、`targets`、`requires`。`int` 属性的 `min` / `max` 写成整数（`1`，不是 `1.0`）。

schema 只携带按属性登记的约束。各 kind 自身的规则（`bitmask32` 的取值范围、`color` 分量在 0–1、`cells` 坐标不重复且在网格内、名称长度等）写在面向外部读取方的格式文档里（第 14 节的 `docs/scene_format.md`）。

## 16. 后续方向：编辑器内仿真与外部控制（本次不实现）

计划中的下一步是在编辑器内运行仿真：运行过程中把环境状态发给外部程序，并等待外部程序返回 agent 的动作。训练、评估和决策都在外部，外部程序是不是强化学习无关紧要。协议、传输方式和仿真规则需要单独设计。这里只记录本次重构必须为它保留的条件：

1. **仿真不修改 `SceneDocument`。** 开始运行时用 `SceneExport.encode` 得到初始场景，仿真状态是另一份独立数据，停止运行即丢弃。编辑模型的不可变性（第 3.3 节）保证它在运行中不会被改写。
2. **导出数据就是仿真的输入。** 编辑器内仿真与外部读取方使用同一份导出结构，不存在第二条从模型到模拟数据的路径。新的模拟属性只要登记为 `sim == true`，两边同时可见。
3. **运行期消息用导出文件中的 `id` 指代对象。** 初始场景在开始时发送，之后每一步随动作请求发送当前环境状态。
4. **`core/` 保持不依赖 UI。** 将来的仿真逻辑同样放在不依赖 UI 的模块中，以便用 `--headless` 批量运行。
5. **时间以整数 tick 计。** 现有的 `destroy_timecost` 已经如此。

本次重构不为仿真建立任何类或接口。
