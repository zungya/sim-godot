# 场景文本格式与验证规则

[返回 README](../README.md) · [架构与目录](architecture.md) · [开发与验证](development.md)

场景中的每个节点都对应一个可保存、可直接编辑的 `.simnode.json` 文件。Inspector 与文本编辑器读写同一个节点模型。文本先经过 JSON 语法、节点结构和整个场景的语义检查；通过后才生成新的运行时模型。失败的草稿保留在编辑器中，不能部分覆盖已通过验证的画布数据。

这一层借鉴 [Godot TSCN 的节点身份、类型、父节点和属性分离](https://docs.godotengine.org/en/stable/engine_details/file_formats/tscn.html)。项目使用严格 JSON 与自己的节点类型集合，不执行脚本。文本结构由 [SceneCodec](../editor/core/scene/scene_codec.gd) 定义，项目文件与资源提交由 [ProjectStore](../editor/core/project/project_store.gd) 管理。

## 项目目录

```text
项目目录/
├── project.sim.json
├── assets/
│   └── <图片内容哈希>.<图片实际格式>
└── scenes/
    └── <场景 UUID>/
        └── <保存版本>/
            └── nodes/
                ├── map.simnode.json
                ├── image.simnode.json
                ├── grid.simnode.json
                ├── entity.simnode.json
                ├── staticEntity.simnode.json
                ├── dynamicEntity.simnode.json
                ├── semantic.simnode.json
                ├── trigger.simnode.json
                ├── signal.simnode.json
                └── item-<节点 ID>-<键哈希>.simnode.json
```

项目清单记录格式版本、当前场景、保存版本、每个场景的 UUID 和节点文件映射。每次保存先写入新版本的完整节点文件，再替换项目清单作为提交点。保存中断不会修改上一次清单引用的节点版本。旧版本不会自动删除；外部底图复制到项目内，原图保持原样。

UUID 在创建场景时生成，名称修改后保持不变。文本节点的稳定键为 `map`、`image`、`grid`、`entity`、`staticEntity`、`dynamicEntity`、`semantic`、`trigger`、`signal` 或 `item:<节点 ID>`。运行时的空根选择键统一转换为 `map`。场景内对象 ID 唯一，允许 1～128 个英文字母、数字、点、下划线或短横线，不能单独为 `.` 或 `..`。对象显示名称也应唯一。

## 节点外层结构

```json
{
  "format": "sim-node",
  "version": 1,
  "id": "item:terrain",
  "type": "terrain",
  "parent": "staticEntity",
  "properties": {
    "visible": true,
    "name": "terrain",
    "terrain_preset": "",
    "terrain_cells": [],
    "terrain_attributes": {}
  }
}
```

所有六个外层字段都必需。`format` 必须为 `sim-node`，`version` 必须为整数 `1`。`id`、`type`、`parent` 在文本编辑中不可修改；添加或调整场景结构通过场景树完成。未知字段、遗漏字段、`null` 和类型错误都会产生诊断，不能静默丢弃或转成默认值。

JSON 只允许标准双引号字符串、有限数值、布尔值、对象、数组以及语法上的 `null`；实际属性不允许 `null`。拒绝注释、尾随逗号、重复对象键（包括 Unicode 转义后的重复键）、非标准数值以及超过 64 层的嵌套。保存输出 UTF-8、制表符缩进和末尾换行。

## 节点类型和属性

| 节点键 | `type` | `parent` | 必需属性 |
| --- | --- | --- | --- |
| `map` | `Map` | `""` | `name`、`visible` |
| `image` | `Basemap` | `map` | `visible`、`image_path`、`image_size`、`image_offset` |
| `grid` | `Grid` | `map` | `visible`、`w`、`h`、`cell`、`cell_m`、`meters_per_pixel`、`grid_visible` |
| `entity` | `Layer` | `map` | `visible` |
| `staticEntity` / `dynamicEntity` | `Layer` | `entity` | `visible` |
| `semantic` | `Layer` | `map` | `visible` |
| `trigger` / `signal` | `Layer` | `map` | 空对象 `{}` |
| `item:<ID>`，可视对象 | 下表中的对象类型 | 所属分类键 | `name`、`visible`；terrain 还有地形字段 |
| `item:<ID>`，逻辑对象 | 下表中的对象类型 | 所属分类键 | `name` |

| 所属分类 | 允许的对象 `type` |
| --- | --- |
| `staticEntity` | `terrain`、`entrance`、`object` |
| `dynamicEntity` | `character`、`camera`、`laser` |
| `semantic` | `area`、`jump` |
| `trigger` | `timer`、`detection`、`eventTrigger` |
| `signal` | `noticeCli` |

`visible`、`grid_visible` 必须是 JSON 布尔值。节点 `visible` 表示本节点开关；父节点显隐通过场景关系继承。Grid 的 `grid_visible` 表示网格已初始化并可用，不能用来代替绘制开关；画布网格显示选项对应 Grid 节点的 `properties.visible`，通过眼睛、工具栏或 G 同步修改。`name` 为 1～256 字符的单行非空字符串；固定分类没有可编辑的名称字段。

底图 `image_size` 是 `[宽像素, 高像素]`，两个分量都大于 0；`image_offset` 是 `[x,y]`，允许负数。`image_path` 在已保存项目中指向 `assets/` 下的相对文件路径。载入时解析为运行时绝对路径并校验实际图片尺寸；图片数据、Texture2D 和导入缓存不放入节点 JSON。

底图还可以提供 `measure_start: [x,y]`、`measure_end: [x,y]`、`real_length_m: 米数`。三个属性必须全部提供或全部省略。端点必须位于原图范围内且不能重合，真实长度大于 0。

Grid 的 `w`、`h` 为 1～10,000 的整数，总单元格数量不能超过 10,000。`cell` 是每格原图像素长度，`cell_m` 是每格米数，`meters_per_pixel` 是每像素米数，三者都为有限正数且满足：

```text
cell = cell_m / meters_per_pixel
meters_per_pixel = real_length_m / distance(measure_start, measure_end)
```

第二个关系在存在测量线时检查。行列允许手动缩小或扩大，不要求等于原图尺寸除以格长后的向上取整值。修改测量长度和 Grid 比例时可同时编辑多个节点，在项目保存时一起验证并提交。

## Terrain 属性

`terrain_preset` 是 `ground_preset`、`floor_preset`、`wall_preset` 或空字符串。空字符串表示尚未加载地形种类，不删除选区和已编辑的属性副本。

`terrain_cells` 是 `[[x,y], …]`，每个分量为 0～2,147,483,647 的整数，同一节点不能重复保存坐标，每个节点最多 10,000 个坐标。保存按 y、x 排序。缩小网格时保留原有坐标，即使它们超出当前网格；扩张网格后仍可恢复。占位验证同样检查这些保留坐标。

涂选、直线、实心矩形和矩形边缘都保存最终的去重单元格集合。直线包含两端格子，矩形边缘仅包含四条一格宽的边；工具类型、拖动起点和预览属于临时交互状态。绘图结果沿用当前节点格式，文本编辑和重新打开项目会保留相同选区。

`terrain_attributes` 以种类 ID 为键，保存该节点曾使用的每一份独立属性副本。当前已加载种类必须有完整副本；切换种类不能丢失其他种类的属性。每份副本都使用以下完整结构：

```json
{
  "visible": true,
  "opacity": 1.0,
  "color": [0.78, 0.796, 0.824],
  "collision_layer": 1,
  "collision_mask": 0,
  "priority": 1.0,
  "can_be_destroyed": false,
  "destroy_timecost": 5,
  "destroy_event_trigger": ""
}
```

| 属性 | 类型和范围 |
| --- | --- |
| `visible`、`can_be_destroyed` | 布尔值 |
| `opacity` | 0～1 的数值 |
| `color` | 三个 0～1 分量组成的 RGB 数组；透明度由 `opacity` 控制 |
| `collision_layer`、`collision_mask` | 0～4,294,967,295 的整数，完整保存 32 位位掩码 |
| `priority` | 非负有限数值 |
| `destroy_timecost` | 0～2,147,483,647 的整数 |
| `destroy_event_trigger` | 空字符串，或同一场景中 `eventTrigger` 对象的原始 ID，例如 `eventTrigger`，不带 `item:` 前缀 |

数值上限为 `1e15`，更具体的字段使用表中的范围。当前种类副本的 `visible` 应与节点顶层 `properties.visible` 保持一致；Inspector 自动同步二者。手动编辑时应同时调整。

所有种类副本中的事件引用都要检查，包括当前未加载的种类。两个已加载 terrain 在某个坐标重叠且 `collision_layer` 存在共同的置位位时，整个候选场景被拒绝，并对两个节点分别生成错误。隐藏、透明度、Mask 和 Priority 不会免除占位约束。未加载的种类保留数据，但不占用地形碰撞层。

## 编译和诊断接口

| `SceneCodec` 方法 | 用途 |
| --- | --- |
| `ensure_identity(m) -> String` | 为没有 UUID 的运行时场景创建稳定身份 |
| `node_keys(m) -> Array[String]` | 获得全部固定节点和对象节点键 |
| `encode_node(m, key) -> Dictionary` | 从当前模型生成规范节点对象，不修改模型 |
| `node_text(m, key) -> String` | 生成规范 UTF-8 JSON 文本 |
| `parse_document(source, key, file, uid) -> Dictionary` | 严格 JSON 解析，返回 `ok`、`document`、`diagnostics` |
| `json_syntax_error(source) -> Dictionary` | 项目清单和节点文件共用的 JSON 语法检查 |
| `compile_node(source, m, key, file) -> Dictionary` | 单节点草稿编译并检查整个候选场景 |
| `compile_scene(sources, m, file_paths, root) -> Dictionary` | 同时编译多个节点草稿，检查它们合并后的候选场景 |
| `decode_scene(documents, uid, root) -> Dictionary` | 从已保存节点对象重建运行时场景；不加载图片纹理 |
| `validate_map(m) -> Array[Dictionary]` | 保存前检查完整运行时模型 |

编译与解码结果包含 `ok`、`map`、`diagnostics`。只有 `ok: true` 才提供可提交的 `map`；失败结果 `map` 为空，不修改原始模型。`compile_scene` 中的 `sources` 和 `file_paths` 均以节点键为键，未提供草稿的节点保留当前数据。`decode_scene` 支持调用者附加 `_file` / `_text` 元数据以定位错误，这两个键不能出现在实际节点文本中。

每条诊断包含 `severity`、`code`、`message`、`scene_uid`、`node_id`、`file`、`line`、`field`。兼容界面字段 `node_key` / `path` 与 `node_id` / `file` 同值。行号从 1 开始；语法错误定位到实际出错行，语义错误尽量定位到对应属性。跨节点冲突为每个受影响节点保留独立诊断，Output 可以据此定位文本，场景树可以据此标红。

## 后续功能的接入规范

1. 先为新增节点或属性确定稳定类型、所有权、文本表示、默认值、类型范围和引用约束。
2. 同时更新 `SceneCodec` 的运行时字段集合（未登记字段会报 `UNREGISTERED_PROPERTY`）、编码、字段检查、模型应用及场景语义规则。运行时计算缓存不能冒充持久化属性。
3. Inspector 对同一模型读写，修改后经文档会话同步文本与未保存状态；不可另建仅属于控件的持久化副本。
4. 引用使用稳定节点身份，不能使用显示名称或数组位置。删除引用目标时必须能识别引用错误并拒绝有损保存。
5. 添加能覆盖真实数据风险的往返和拒绝测试，特别是跨节点关系、失败后原模型不变、未加载副本和范围边界。

纯模型验证使用 [verify_scene_codec.gd](../tests/verify_scene_codec.gd)：

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s res://tests/verify_scene_codec.gd
```
