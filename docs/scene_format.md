# 场景格式、导出与校验

[返回 README](../README.md) · [架构](architecture.md) · [开发与验证](development.md)

节点与清单是编辑器私有格式：sim-node / 7、sim-project / 7。外部程序读取 sim-scene / 6 导出文件；它包含已经解析、补齐并通过场景校验的模拟数据，不依赖项目目录或编辑器状态。sim-schema 描述当前登记的类型与属性，携带节点和导出版本号。

## 通用 JSON 与属性 kind

节点文本、导出、清单及协议使用 StrictJson.stringify 写出：U+0000–U+001F 中，`\b \f \n \r \t` 使用标准短转义，其余使用小写 `\u00xx`，字符串不得含这些原样控制字符或非标准 `\v`。其余字典顺序、数字格式与版本不变。

文件使用 UTF-8 JSON。拒绝注释、尾随逗号、重复键（含 Unicode 转义后重复）、非法字符串控制字符、非标准数字、超过 64 层嵌套及值后的多余内容；属性不接受 null。整数记号不含小数点或指数，不能以布尔值代替数值。浮点 kind 可接收整数或浮点记号。数值必须有限，绝对值不超过 1e15；下表与 schema 可给出更严格的范围。

| kind | JSON 表示与规则 |
| --- | --- |
| bool | true / false |
| int | 整数；满足登记的 min / max，exclusive_min=true 时必须大于 min |
| float | 有限数值；满足 min / max / exclusive_min |
| string | 单行名称，长度为 1–256 个 Unicode 码位，不含 U+000A（换行）或 U+000D（回车）；裁剪首尾码位不大于 U+0020 的字符后不能为空 |
| enum | 字符串，严格属于 options，空字符串只有登记允许时才合法 |
| vec2 | 恰好两个数值组成的 [x, y]，每个分量满足有限数值及登记范围；运行时为 32 位浮点 |
| size | 恰好两个整数组成的 [w, h]，每个分量为 1–2147483647 |
| color | 恰好三个数值组成的 [r, g, b]，每个分量在 0–1；无 Alpha 分量，运行时为 32 位浮点 RGB |
| bitmask32 | 整数 0–4294967295，保存完整无符号 32 位掩码，不能解释成有符号 int32 |
| cell | 恰好两个整数组成的 [x, y]；分量 0–2147483647，必须在当前网格内；运行时为 Vector2i |
| cells | 坐标数组 [[x, y], …]；每项恰好两个整数，分量在 0–2147483647；同一集合内不重复，最多 10000 项，且必须在该场景当前网格内 |
| cell_frames | 帧数组 [{"ticks": 1, "cells": [[x, y], …]}, …]；1–100 帧，每帧恰好包含 ticks 和 cells；ticks 为 1–2147483647 的整数，cells 遵循上行规则。运行时数组、每帧字典与每帧 cells 均被冻结为只读 |
| node_ref | 空字符串表示无引用，否则为稳定节点 id；目标必须存在且类型属于 targets，按 id 精确匹配 |
| node_refs | 有序稳定节点 id 数组，0–100 项，不重复、不允许空 id；每项的目标必须存在且类型属于 targets；诊断定位到 properties.<name>[i] |
| action_list | 动作数组；每项 name 只能是 up、down、left、right、wait、pick、destroy、jump，各最多一次且必须有 wait。destroy 和 jump 只含 name，其他动作恰含 name / quota，quota 为 1–100 的整数。读取接受任意顺序，运行时与保存按上述固定顺序，数组及行冻结；诊断到 properties.<name>[i].name / .quota |
| key_values | 有序数组 [{"key":"type","value":"medkit"}]；0–100 项，每项恰含 key、value。key 为单行 1–64 码位，首尾无 Godot PCRE2 UCP 判定的空白（含 U+180E，完整字符集见 [Python 仿真](python_sim.md#严格加载编码与错误)），且区分大小写不重复；value 为单行 0–256 码位，可以为空，原样保留空格。诊断到 properties.<name>[i].key / .value |
| signal_list | 有序数组 [{"target":"noticeCli","payload":{"message":"测试信号"}}]；0–100 项，每项恰含 target、payload。target 为非空合法 id，存在且类型属于 targets，允许重复；payload 恰含目标类型 signal_payload 登记的字段，并逐项按其 PropertySpec 校验。诊断到 [i].target / .payload / .payload.<字段> |
| route | 有序路线点数组，每点恰含 cell（两个整数）与 wait（0–10000 tick）；0–100 点，坐标必须在网格内，缩小网格越界整次拒绝；路径到 [i].cell / .wait |
| behavior_tree | 严格嵌套节点对象，最多 200 节点、16 层；字段顺序为 type、参数、children；完整格式见 [行为树](behavior_tree.md) |
| asset_path | 项目相对路径 assets/<64 位小写 SHA-256>.<扩展名>；扩展名为 png / jpg / webp / bmp / avif / heif |

整数按整数类型读取；浮点数组的 1.0 仍是合法数值。cell / cells / cell_frames 的网格边界，引用的存在 / 类型，以及 signal_list 按目标类型的 payload 检查属于场景约束，不能只检查属性自身。color 的透明程度由独立 opacity 表达。

名称长度按 Unicode 码位计算，不按 UTF-16 代码单元或显示字形计算，例如一个 emoji 码位计为 1。首尾裁剪范围是 U+0000–U+0020，包含 ASCII 控制字符、制表符与空格；仅用于判断名称是否为空，不是各语言通用的 Unicode 空白集合。只含 U+0001 的名称被拒绝，只含 U+00A0 或 U+3000 的名称合法；不要直接用 Python str.strip() 或 JavaScript String.length 代替这两项规则。U+000A / U+000D 无论位于名称何处都拒绝。

规范文本由 NodeCodec.write 输出：tab 缩进、末尾一个换行，键按登记顺序；纯数字数组一行，其他数组每项一行，空数组 / 对象为 [] / {}。cells（包括各帧）按 y、x 排序，帧顺序保留。vec2 / color 使用能读回同一 float32 分量的十进制表示，例如 [0.1, -12.25]；整数不带小数部分，标量浮点带小数点或指数。key_values / signal_list 保留行顺序，行字段按 key、value 或 target、payload 输出，payload 键排序。两个 kind 的运行时数组、行字典和 payload 均冻结，不与输入或登记默认值共享可变容器。JSON 键顺序用于稳定保存，读取方不应把它当作身份。

## 编辑器节点文本

```json
{
	"format": "sim-node",
	"version": 7,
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
		"independent_occupy": true,
		"pass_event": "",
		"can_be_destroyed": true,
		"destroy_quota_cost": 5,
		"destroy_event_trigger": ""
	}
}
```

外层六个字段全部必需，不接受未知字段。format 为 sim-node，version 为整数 7；id / type / parent 为字符串，在正常文本编辑中不可修改。properties 含该类型全部登记属性，未知属性报 UNKNOWN_PROPERTY；正常 Script 草稿缺失属性报 MISSING_PROPERTY，磁盘缺失属性按[格式演进](#格式演进)补默认值。

id 匹配 `[A-Za-z0-9_.-]{1,128}`，不能为 `.` 或 `..`；场景内不区分大小写唯一。对象不能使用下表任何保留 id，包括大小写变体。对象名称在同一场景内按原字符串唯一，改名不改变 id 或引用。

### 固定结构

| id | type | parent | 属性 |
| --- | --- | --- | --- |
| map | Map | 空字符串 | name: string、visible: bool、interaction_rule 与各规则设置（见下节） |
| image | Basemap | map | visible: bool、path: asset_path、size: size、offset: vec2、measure_start: vec2、measure_end: vec2、real_length_m: float |
| grid | Grid | map | visible: bool、columns: int、rows: int、cell_m: float |
| entity | Layer | map | visible: bool |
| staticEntity | Layer | entity | visible: bool |
| dynamicEntity | Layer | entity | visible: bool |
| semantic | Layer | map | visible: bool |
| trigger | LogicLayer | map | 无属性，properties 为 {} |
| event | LogicLayer | map | 无属性，properties 为 {} |
| signal | LogicLayer | map | 无属性，properties 为 {} |
| behavior | LogicLayer | map | 无属性，properties 为 {} |

固定节点齐全且身份 / 类型 / parent 必须匹配。visible 是本地显示开关，父层隐藏不改写子节点属性。

Basemap.path / size 在创建地图、磁盘读取或损坏场景修复时确定，正常 Script 编辑只读。纹理单独加载，按文件哈希及实际图片尺寸校验。offset 允许负数；测量端点的每个分量非负且位于 [0, size] 内，两端不能重合；real_length_m 大于 0。

Grid 的 columns / rows 各为 1–10000，总数 columns × rows 不超过 10000；cell_m 为大于 0 的有限数，单位米。底图比例与格距从测量值推导：

```text
meters_per_pixel = real_length_m / distance(measure_start, measure_end)
cell_px = cell_m / meters_per_pixel
```

推导值不保存。手动调整行列不要求继续覆盖整张底图；缩小时通过事务删除所有 cells 属性和 cell_frames 各帧的范围外格子，撤销可恢复；单格 cell 属性不裁剪，位置或端点越界时拒绝整个缩小事务。

### 地图交互规则

Map 在 name、visible 后依次登记 interaction_rule（enum none / capture / fps，默认 none）、capture_catcher（enum red / blue，默认 red）、fps_health（int 1–100，默认 4）、fps_attack_quota（int 1–100，默认 1）、fps_attack_damage（int 1–100，默认 1）。五项 sim=true，后三项所属规则 fps，capture_catcher 所属规则 capture，选择器为公共设置。完整标签与规则见[交互规则](interaction_rules.md#设置保存与导出)。

PropertySpec.rule / schema 的 rule 标记专属设置，Inspector 只显示所选规则的分组；未选规则的设置仍在节点文本中保留，切回恢复。v7 磁盘缺失时补默认值并逐项报 PROPERTY_DEFAULTED，文档标记已修改；普通 Script 必须包含全部字段。运行 health 不写入节点；角色 actions 不保存 attack，只有行为树 act 可引用规则动作。

### 对象属性

| type | 唯一允许的 parent | 节点文本属性 |
| --- | --- | --- |
| terrain | staticEntity | name、visible、kind、cells 及下表种类属性 |
| object | staticEntity | name、position、visible、显示 / 碰撞 / 摧毁属性、can_be_picked、pickup_event_trigger、custom_properties |
| character | dynamicEntity | name、position、faction、显示 / 碰撞、vision 与 controller 属性（见下表） |
| camera | dynamicEntity | name、visible、position、faction、显示 / 碰撞 / 摧毁属性、detection_action、enemy_enter_event_trigger、enemy_exit_event_trigger |
| area | semantic | name、visible、cells、opacity、color、collision_mask |
| jump | semantic | name、visible、start、end、quota_cost |
| behaviorTree | behavior | name、root（behavior_tree） |
| timer | trigger | name、interval、events |
| eventTrigger | trigger | name、events |
| passEvent | event | name |
| signalEvent | event | name、signals |
| detection | semantic | name、visible、cells、faction、opacity、color、collision_mask、enemy_enter_event_trigger、enemy_exit_event_trigger |
| noticeCli | signal | name |

对象节点无其他子层级。terrain、object、camera、area、detection、jump 以及事件链的专用属性见下文。noticeCli 只保存名称，每个场景最多一个。

terrain 的 kind 属于空字符串、ground_preset、floor_preset、wall_preset、entrance_preset。空字符串表示未加载种类；cells 始终保留且在当前网格内。以下属性直接属于该节点，不按种类保存多份；全部设置 requires=kind。pass_event 在 independent_occupy 之后，Inspector 标签为 Collision / PassEvent。

| 属性 | kind / 范围 | 新节点默认值 | sim |
| --- | --- | --- | --- |
| opacity | float，0–1 | 1.0 | false |
| color | color | [1.0, 1.0, 1.0] | false |
| collision_layer | bitmask32 | 1 | true |
| collision_mask | bitmask32 | 0 | true |
| independent_occupy | bool | true | true |
| pass_event | node_ref，targets=[passEvent] | 空字符串 | true |
| can_be_destroyed | bool | false | true |
| destroy_quota_cost | int，1–100，单位 quota | 5 | true |
| destroy_event_trigger | node_ref，targets=[eventTrigger] | 空字符串 | true |

新节点 kind 为空、cells 为空。entrance_preset 是门预设：除棕色 [0.55, 0.38, 0.22] 外与 wall_preset 数值一致；所有种类的 pass_event 默认空，切换种类重置为空。加载 / 切换种类会写入 TerrainPresets 的完整预设覆盖值；卸载只清空 kind，保留当前属性和格子。kind 为空时不绘制、不占位，种类属性在 Inspector 禁用并从导出省略，节点文本仍保留它们。节点文本中的引用即使暂未加载也必须有效。

同一格子上，两个具备 collision_layer、independent_occupy 且 requires 成立的对象（已加载 terrain、camera、character），都为 independent_occupy=true 且 Layer 按位与不为 0 时拒绝场景；任意一方未勾选或 Layer=0 时不占位。四种地形预设都写入 independent_occupy=true。隐藏、opacity、Mask 不影响该判断。加载 / 切换种类、修改 Layer、绘制或文本应用都不能产生这种冲突。

### camera

| 属性（节点文本顺序） | kind / 范围 | 默认值 | sim | Inspector 分组 / 标签 |
| --- | --- | --- | --- | --- |
| name | string | camera | true | 名称 |
| visible | bool | true | false | Visibility / Visible |
| position | cell | [0, 0] | true | 位置 |
| faction | enum red / blue | blue | true | 阵营（红方 / 蓝方） |
| opacity | float，0–1 | 1.0 | false | Visibility / 不透明度 |
| color | color | [0.3, 0.75, 1.0] | false | Visibility / 颜色 |
| collision_layer | bitmask32 | 4（Layer 3） | true | Collision / Layer |
| collision_mask | bitmask32 | 0 | true | Collision / Mask |
| independent_occupy | bool | true | true | Collision / IndependentOccupy |
| can_be_destroyed | bool | false | true | destory / canBeDestoryed |
| destroy_quota_cost | int，1–100 | 5 | true | destory / QuotaCost（quota） |
| destroy_event_trigger | node_ref → eventTrigger | 空字符串 | true | destory / 被摧毁 eventTrigger |
| detection_action | cell_frames | [{"ticks": 1, "cells": []}] | true | detectionAction / 动画帧 |
| enemy_enter_event_trigger | node_ref → eventTrigger | 空字符串 | true | detectionAction / 敌人进入时 eventTrigger |
| enemy_exit_event_trigger | node_ref → eventTrigger | 空字符串 | true | detectionAction / 敌人离开时 eventTrigger |

camera 无 requires 属性。camera、character 的 position 参与实体占位；检测帧中的格子绝不参与占位，保存地图绝对坐标，移动 camera 不平移它们。缩小网格在同一事务中裁剪所有帧，position 越界则整次拒绝。帧校验定位到具体嵌套路径与行号，例如 properties.detection_action[2].cells[3]。帧选择、移动预览与待创建状态不进入 JSON；编辑时只显示选中 camera 的选中帧，仿真时循环显示所有未被摧毁 camera 的当前帧。

### 行为树分类与数据

固定 behavior 是 map 下、signal 之后的 LogicLayer，id 保留。behaviorTree 只能位于 behavior 下，只有 name、root：默认名称 behaviorTree、默认 root 为巡逻守卫模板，无显隐或画布标记。name 与 root 均导出，被角色引用时不能删除。root 的树结构、参数和模板以及路线契约见[行为树格式](behavior_tree.md)。root / route 的全部嵌套容器冻结，保存规范键顺序与路线顺序，第二次保存字节稳定；二者的 cell 均受网格约束。

### 角色与行动模型

| character 属性（按登记顺序） | kind / 范围 | 默认值 | sim / 分组 / 标签 |
| --- | --- | --- | --- |
| name | string | character | true / 名称 |
| position | cell | [0, 0]，放置时写入点击格 | true / 位置 |
| faction | enum red / blue | red | true / 阵营（红方 / 蓝方） |
| visible | bool | true | false / Visibility / Visible |
| opacity | float 0–1 | 1.0 | false / Visibility / 不透明度 |
| color | color | [0.9, 0.3, 0.3] | false / Visibility / 颜色 |
| collision_layer | bitmask32 | 2 | true / Collision / Layer |
| collision_mask | bitmask32 | 0 | true / Collision / Mask |
| independent_occupy | bool | true | true / Collision / IndependentOccupy |
| facing | enum up / down / left / right | up | true / vision / 初始朝向（上 / 下 / 左 / 右） |
| vision_range | int 1–30 | 5 | true / vision / 视野范围（格） |
| vision_angle | int 1–360 | 90 | true / vision / 视野角度（°） |
| awareness_range | int 0–5 | 1 | true / vision / 贴身感知（圈） |
| observation_level | enum local / map / global | local | true / vision / 观测 |
| action_priority | int 1–10，unique=true | 1，新建取最小空闲值 | true / controller / Priority |
| actions | action_list | up / down / left / right / wait，各 1 quota | true / controller / Action |
| quota | int 1–5 | 1 | true / controller / Quota（次 / tick） |
| controller | enum directInput / formatInput / behaviorTree | directInput | true / controller / Controller |
| behavior | node_ref → behaviorTree | 空 | true / controller / 行为树 |
| route | route | [] | true / patrol / 路线 |
| route_mode | enum loop / pingpong | loop | true / patrol / 路线模式 |

Controller 的显示文本依次为 directInput、FormatInput(resp)、行为树。behaviorTree 控制方式要求 behavior 非空，否则报 REQUIRED_REFERENCE（properties.behavior）；必须先选择树再切控制方式。其他控制方式也保留并导出 behavior。观测等级依次显示仅自身观测、开局地图 + 自身观测、全局（上帝视角），路线模式显示循环 / 往返。角色全部模拟属性导出，仅 visible / opacity / color 省略。无 requires；action_priority 只在同类型 character 之间唯一，每场景最多 10 个（含 NPC）。重复时在每个相关节点的 properties.action_priority 上报 UNIQUE_VALUE；Inspector 选占用值会同事务交换两个角色，文本 / 文件重复则整体拒绝。新建只按范围分配最小空闲值，不能分配时拒绝，不夹取到已有值。camera / detection 也有 faction，默认 blue；不同阵营为敌人，与 Layer / Mask 或显示颜色独立。

角色位置参与 Layer / IndependentOccupy 占位，默认不能与墙、门或另一个角色同格，可与 ground、object、camera 同格。编辑器的放置 / 移动只改 position，不执行方向动作，不改变 facing；修改 facing 会改变人形图标的方向指示。vision 参数决定下述可见格。选中且可见的 character 显示视野填充与轮廓，使用角色颜色，填充 Alpha=0.16、轮廓 Alpha=0.65，与角色 opacity 无关；隐藏或取消选择后不显示。高亮只属于画布派生数据，不是可编辑选区，不参与点选，不保存或导出。

#### 视野计算

外部程序可按以下规则得到与 CharacterVision 相同的结果：

1. 格子 (x, y) 的中心为 (x+0.5, y+0.5)，y 向下。角色所在格为 P，网格内目标格为 C，d=C−P。朝向向量 up=(0,−1)、down=(0,1)、left=(−1,0)、right=(1,0)。
2. 候选格是三者并集：P 本身；dx²+dy²≤vision_range² 且 d 与朝向夹角≤vision_angle/2 的格子（含边界，角度比较允许 1e-9 度误差，360° 为全向）；max(|dx|,|dy|)≤awareness_range 的格子。贴身感知包括斜角与身后，0 时关闭邻格感知，P 仍可见；它可超过扇形范围。结果只含当前网格内的格子。
3. 遮挡集合只含 kind 非空、independent_occupy=true、collision_layer 与角色 Layer 按位与非零的 terrain.cells。其他角色、camera、object、未加载地形、不同层地形都不遮挡；打开的门（independent_occupy=false）不遮挡。地形显隐、不透明度、Mask、阵营不改变此集合。
4. 候选 C 可见，当且仅当从 P 中心到 C 中心的线段不穿过 P、C 以外任一遮挡格的内部；线段若恰过整数格点，则格点四周不在线段上的两个格子不能同时属于遮挡集合。只擦过一个遮挡格的角允许通过，两个斜角相接的遮挡格阻断通路。P、C 本身即使属于遮挡集合也不阻断这条线段，所以墙格自身可见；贴身感知同样接受此检查。遮挡判断对 P / C 对称。

实现以整数交叉乘积比较下一个 x / y 格边的相交时刻；相等时同时跨两个轴并检查两个旁格，避免格点误差。扇形角度使用双精度标量比较，距离使用整数平方。计算只读取有效模型，与缩放、绘制、当前选择无关。

画布缓存依赖网格大小、角色 position / facing / vision_range / vision_angle / awareness_range / collision_layer 和实际遮挡格集合；相关输入变化才重新计算可见格与轮廓。颜色只更新绘制，opacity 不影响视野 Alpha；相机平移 / 缩放只变换缓存几何。地形修改、种类 / Layer / IndependentOccupy 变化和网格缩放以及撤销 / 重做均按相同输入重新求值。切地图 / 重新绑定释放视图缓存，缓存不进入节点文本、项目、导出或 session.view。

#### 行动约定

编辑器内仿真和外部读取方共用以下确定性规则。character 不能被摧毁。动作只可从该角色登记的 actions 中选择；方向与 wait 不因目标被挡住而禁用。pick、destroy、jump 只在存在下述目标时可选，没有目标时按钮禁用并说明原因。

- 时间以 tick 计，从 0 开始。Quota **固定为 1–5**，不再放宽；Quota 为 q 的角色在第 k tick 的 k、k+1/q…k+(q−1)/q 各有一次行动机会。每 tick 最多 10 个行动时刻：0、1/5、1/4、1/3、2/5、1/2、3/5、2/3、3/4、4/5；间隔不均匀。时间精确表示，不能按浮点近似比较；每 tick 60 个整数单位是完整表示这些时刻的最小单位，内核直接跳至下一个时刻，不逐单位推进。
- 决策时只记录动作意图，不改变位置或朝向。动作耗时 c 在决策后的第 c 次机会完成，即 t+c/q；执行期间不请求新动作，不能取消、替换或排队。完成时先结算，再请求下一动作。
- up、down、left、right 在完成时转向该方向并尝试移动一格。目标越出网格，或与同 Layer 且双方 IndependentOccupy=true 的已加载地形、camera、character 冲突，则原地转向，失败原因进入该角色自己的事件记录。失败照样消耗全部耗时。object 不占位；ground、camera 默认与角色无共同 Layer，可同格。打开的门不占位。wait 完成时不改变位置与朝向。
- 同一时刻先结算全部到期动作，按 action_priority 从小到大，每个动作读取前一个动作完成后的状态；全部结算后才提出这一时刻的请求，所有决策基于同一份世界状态，提交意图不改变它。两人抢同一格时 Priority 小的先进入；两人互换位置都失败；尾随是否成功取决于前后角色的 Priority。
- 同一时刻的完整顺序是：整数时刻先切换全部 camera 帧并更新检测，再执行到期 timer，之后按 Priority 逐个结算动作并在每次结算后更新检测，最后请求全部到期角色的动作。分数时刻同样在每次动作结算后更新检测，不能等到整数 tick 才判断。动作触发的事件当下执行，随后才更新检测。
- 方向、wait、pick 的 c 来自动作行 quota；destroy 来自决策时目标的 destroy_quota_cost，jump 来自决策时所站 jump 的 quota_cost。destroy / jump 的动作行不能有本地 quota。
- directInput 在编辑器中按 Priority 逐个请求一个动作；formatInput 在编辑器与命令行中均由外部协议托管，同一时刻合成一条请求，按 Priority 排列。编辑器中两种输入同时等待，全部提交后才恢复时间。behaviorTree 在所有宿主的请求阶段自动评估并提交动作，各角色基于同一份已结算世界；评估、复位、记忆与寻路规则见[行为树](behavior_tree.md#执行与复位)。命令行中的 directInput 原地 wait 并提示。观测、稳定的事件 / 原因代码、精确 time / elapsed 与回合控制见[仿真外部协议 v3](sim_protocol.md)。
- 运行视野使用上面的纯数值几何规则，位置和朝向取运行状态。编辑器显隐只控制显示，隐藏角色、地形照常参与调度、占位与视线判断。Mask 和 area 暂无运行语义。

运行前提交当前表单、只应用当前地图的草稿，要求当前地图未损坏且无 error 诊断。其他地图的草稿、冲突诊断与修改标记保持原样，其错误不阻止当前地图运行。运行输入是当前内存文档经 SceneExport.encode 得到的独立数据，包含未保存修改。运行期间 Inspector / 树显示只读初始值，Script 只读，拒绝编辑、历史、增删节点、网格与地图变更；保存 / 导出仍写编辑文档，不保存运行状态。切地图、关闭项目先停止；结束丢弃运行数据并恢复编辑画布，模型、历史和磁盘不会因动作改变。

没有待输入时以每秒 4 tick 推进；等待输入冻结时间，暂停冻结时间并禁用动作输入，运行按钮继续，结束恢复编辑。右侧「运行」页签显示精确 tick（整数加约分分数）、状态、所选角色（未选角色时为当前待输入角色）、阵营、Quota、携带物品、上个动作结果和动作耗时；fps 再显示实时 health，出局者显示原因、对方与出局 tick。只有当前 directInput 角色的按钮可提交；开始与新输入时切到前台并选中待输入角色，结束恢复之前的页签。运行按钮 / Run 菜单使用同一组动作，无运行输入快捷键。

有 formatInput 时开始运行就监听 127.0.0.1，端口在 Run 菜单设置并保存在本机；运行页签显示端口与连接状态。断线暂停并保留世界与意图，重连 start 后继续；外部 reset 重建初始世界，end / close 结束编辑器运行。编辑器结束、切地图或关闭项目时发送 ended 再断开。端口、连接与待回复请求都不属于场景数据。

画布同格的角色、camera、物品、jump 标记按类型及同类型文档顺序缩小分角，依次左上、右下、右上、左下；角色在最上层。超过四个只画前三个与余数（五个为 +2），单个仍居中且尺寸不变。点击与高亮使用小图标自身区域，jump 的同格 S / E 可分别拖动；未显示的对象仍从树中选择。编辑、运行和预览共用派生布局，中心偏移、尺寸与余数不保存或导出。

#### 检测、事件与 timer

camera 从 tick 0 的第 0 帧开始循环，每帧持续 detection_action 中的 ticks 个整数 tick；总周期为所有帧持续时间之和，用 64 位整数累加。在整数交界先切到新帧，再检测角色的当前位置，避免用已经结束的帧误报。所有未被摧毁的 camera 都参与检测；detection 的范围始终为自身 cells。角色视野、碰撞、Mask 和编辑器显隐均不改变检测范围。

每个检测源为每个敌方角色分别记录是否在范围内；阵营不同即为敌方。同一次检测更新按检测源的文档顺序、再按角色的 action_priority 升序处理。范围外变为范围内时执行 enemy_enter_event_trigger，范围内变为范围外时执行 enemy_exit_event_trigger；停留不重复触发，离开后重入再次触发。空引用不执行事件，但仍记录进入 / 离开。运行初始化在首次请求动作之前更新一次检测，tick 0 已在范围内的敌人触发一次进入。被摧毁的 camera 立即退出检测，不因消失发出离开事件，也不再切帧。

eventTrigger 立即按 events 列表顺序执行事件；没有延迟队列。passEvent 将所有已加载、pass_event 指向该事件的 terrain 的 independent_occupy 设为 false，整个地形群一直保持打开，立即停止占位和遮挡视线；重复打开没有额外状态变化。signalEvent 按 signals 行顺序输出 noticeCli 的 payload.message。timer 在 interval、2×interval… 的整数 tick 按 events 顺序执行，不在 tick 0 执行；同时到期的多个 timer 按文档顺序执行。

#### pick、destroy 与 jump

- pick 在脚下存在 can_be_picked=true 且未移除的 object 时可选，按文档顺序取第一个，耗时取动作行 quota。决策时锁定该物品的稳定 id；完成时仍存在，则从地图移除、将 id 记入角色携带列表，并立即执行 pickup_event_trigger。物品已被其他角色拾取或摧毁时失败，不改取脚下另一个物品。
- destroy 在按决策时朝向的面前一格有可摧毁目标时可选，不区分阵营。先按 camera、object、已加载 terrain 格子的类型顺序，再按同类型文档顺序取第一个 can_be_destroyed=true 的目标。决策时锁定对象 id、地形格坐标与目标的 destroy_quota_cost。完成时对象 / 格子仍在，则移除并执行 destroy_event_trigger；terrain 只移除该格，群中其他格子保留。目标已消失时失败，不重新选目标。未加载地形和 character 不参与目标选择。
- jump 在角色位于某个 jump 的 start（S）时可选，同一 S 有多个 jump 时取文档顺序第一个。决策时锁定该 jump 的 id、end（E）与 quota_cost，E 当时被占也不禁用。完成时按移动相同的占位规则判断 E；可通行则直接移入，朝向不变，否则失败。S 与 E 相同时不与角色自身冲突。

以上动作在完成前不改变世界；失败也消耗全部锁定耗时并保留失败原因。被拾取 / 摧毁的对象不再参与显示、交互、占位和检测；内部可保留 id / 名称元数据以说明已锁定目标的失败和携带物品，不重新使用这些 id。角色各自保存动作结果与相关检测 / 事件记录；「上一个动作」独立保存，后续 notice 或检测不会覆盖动作结果。

运行画布按编辑器显隐显示所有未移除 camera 的当前帧，与选中状态无关；移除的对象 / 格子不显示。打开的地形群使用较淡填充和绿色轮廓，区别于关闭状态。颜色、opacity、visible 仍只来自编辑文档，不进入运行输入。Output 按实际执行顺序记录进入 / 离开、eventTrigger、事件、timer、开门、拾取、摧毁、jump 和 noticeCli，带精确 tick；例如 `[tick 1/5] 警报 → noticeCli：发现敌人`，整数与约分分数格式与运行页签一致。

destroy_quota_cost 和 jump.quota_cost 为 1–100 quota，默认 5 / 1，Inspector 标签为 QuotaCost。整数输入拒绝非法文本、小数及越界，恢复原值并提示属性标签。

规则动作 attack 追加到 fps 场景的可用动作末尾，不写入角色 actions。角色 Inspector 的 Action 栏末尾以只读行显示共享耗时和伤害，随 Map 设置、规则切换与撤销 / 重做同步，非 fps 隐藏。抓捕、同刻攻击、出局、检测退出、掉落和自动结束的完整结算契约见[地图交互规则](interaction_rules.md)。出局者不再行动、占格、提供视野或出现在 seen / global 中，world.state 保留身份与最后位置；其未完成动作作废。

### object 与 area

| object 属性 | kind / 范围 | 默认值 | sim / 分组 |
| --- | --- | --- | --- |
| name | string | object | true / 名称 |
| position | cell | [0, 0]（放置时写入点击格） | true / 位置 |
| visible | bool | true | false / Visibility |
| opacity | float，0–1 | 1.0 | false / Visibility |
| color | color | [0.95, 0.75, 0.25] | false / Visibility |
| collision_layer | bitmask32 | 2 | true / Collision |
| collision_mask | bitmask32 | 0 | true / Collision |
| can_be_destroyed | bool | false | true / destory |
| destroy_quota_cost | int，1–100 quota | 5 | true / destory |
| destroy_event_trigger | node_ref → eventTrigger | 空字符串 | true / destory |
| can_be_picked | bool | true | true / pickup |
| pickup_event_trigger | node_ref → eventTrigger | 空字符串 | true / pickup |
| custom_properties | key_values | [] | true / property |

object 无 requires 和 independent_occupy，不参与占位，可与墙、camera 或其他 object 同格。画布单格物品图标使用自身颜色与不透明度；放置完成才创建节点。can_be_picked=false 不禁用或省略 pickup_event_trigger；编辑器不执行拾取或摧毁。custom_properties 的所有文本值原样导出，空列表表示没有自定义属性。

area 的属性为 name、visible、cells、opacity、color、collision_mask；与 detection 相比，没有 faction 和进入 / 离开检测引用，name 默认 area、color 默认 [0.35, 0.8, 0.45]。其余为 visible=true、cells=[]、opacity=0.5、collision_mask=0；仅 name、cells、collision_mask 参与模拟。Visibility / Collision 分组、六种选区工具与 detection 相同，不参与占位；缩小网格同事务裁剪 area.cells。

### detection 与 jump

| detection 属性 | kind / 范围 | 默认值 | sim |
| --- | --- | --- | --- |
| name | string | detection | true |
| visible | bool | true | false |
| cells | cells | [] | true |
| faction | enum red / blue | blue | true |
| opacity | float，0–1 | 0.5 | false |
| color | color | [1.0, 0.55, 0.2] | false |
| collision_mask | bitmask32 | 0 | true |
| enemy_enter_event_trigger | node_ref，targets=[eventTrigger] | 空字符串 | true（敌人进入时 eventTrigger） |
| enemy_exit_event_trigger | node_ref，targets=[eventTrigger] | 空字符串 | true（敌人离开时 eventTrigger） |

detection 无 Layer 和 IndependentOccupy，选区不参与占位；Mask 和事件引用仅携带数据。faction 在 cells 之后，默认 blue，选项 red / blue，标签为红方 / 蓝方，sim=true。camera 的 faction 在 position 之后，定义与 detection 相同。Visibility 分组显示 visible、opacity、color；Collision 显示 Mask。

| jump 属性 | kind / 范围 | 默认值 | sim |
| --- | --- | --- | --- |
| name | string | jump | true |
| visible | bool | true | false |
| start | cell | [0, 0] | true |
| end | cell | [0, 0] | true |
| quota_cost | int，1–100，quota | 1 | true |

jump 不含实体或碰撞属性，起终点可同格，必须在当前网格内。放置操作将创建与两个端点设置合成一个事务；待创建状态和移动预览不保存。缩小网格时 terrain、area、detection 与 camera 各帧的格子被裁剪，character / object / camera 位置或 jump 的端点越界则整次拒绝，诊断定位到 position / start / end。

删除对象通过事务检查未应用草稿及引用；失败不改变模型、历史或草稿。layer / mask 按完整 32 位保存；第 N 层对应 2^(N-1)。

### Event、Trigger 与 Signal

Event 固定分类位于 trigger 与 signal 之间，不在画布绘制且无 visible 属性。passEvent 与 signalEvent 只能在 event 下创建；它们也无 visible。event 是保留 id（不区分大小写）。detection 位于 semantic 并继承其显隐；trigger 下只有 timer、eventTrigger。

| 类型 | 属性 | kind / targets | 默认值 | sim / 标签 |
| --- | --- | --- | --- | --- |
| eventTrigger | name | string | eventTrigger | true / 名称 |
| eventTrigger | events | node_refs → passEvent、signalEvent | [] | true / 事件列表 |
| passEvent | name | string | passEvent | true / 名称 |
| signalEvent | name | string | signalEvent | true / 名称 |
| signalEvent | signals | signal_list → noticeCli | [] | true / 信号列表 |
| timer | name | string | timer | true / 名称 |
| timer | interval | int，1–2147483647 tick | 1 | true / 间隔（位于 events 上方） |
| timer | events | node_refs → passEvent、signalEvent | [] | true / 事件列表 |
| noticeCli | name | string | noticeCli | true / 名称 |

noticeCli 在类型登记中声明 max_count=1 和 signal_payload=[message:string，默认「测试信号」]，message 标签为「文字」，遵循 string 的单行 1–256 码位且不能裁剪后为空的规则。它没有自己的 message 属性，节点存在就表示启用终端输出。signalEvent 只有 name、signals；列表可为空，也可多次发给同一个目标。输出格式字段目前只允许 JSON 值与运行时值相同的 string kind；PropertySpec 只校验结构，SceneRules 根据目标类型检查 payload 字段集合与内容。

以下是供外部 RL 程序实现的执行约定，编辑器不执行：

- 对象通过 destroy_event_trigger、enemy_enter_event_trigger、enemy_exit_event_trigger 触发 eventTrigger；eventTrigger 按 events 列表顺序调用事件。
- passEvent 执行时，所有 pass_event 指向它的 terrain 的 independent_occupy 变为 false，同层占位者即可通过。为空的 pass_event 表示普通地形，没有关门语义。
- timer 运行后在第 interval、2×interval… 个 tick 按顺序执行 events；列表遵循 eventTrigger 同样的 0–100 项、不重复规则。
- signalEvent 按 signals 顺序把每行 payload 发送到 target 指向的节点，noticeCli 将 payload.message 输出到终端。空列表不输出；当前没有其他输出目标或文字模板。

删除仍被 pass_event、eventTrigger.events 或 timer.events 引用的事件，以及仍被 signals 引用的 noticeCli 都拒绝；诊断指出引用者，事件列表保留具体 [i] 路径，信号列表引用保留 [i].target 路径，提示为 `不能删除「X」：对象「Y」仍引用它。`。事件引用数组保存顺序，冻结后只读，重命名只改显示名称、不改引用 id。

## 私有项目格式

```text
项目目录/
├── project.sim.json
├── assets/<sha256>.<扩展名>
└── scenes/<uid>/<revision>/<id>.simnode.json
```

清单示例只列出一项路径；实际场景须含全部固定节点及对象节点：

```json
{
	"format": "sim-project",
	"version": 7,
	"revision": "saved-revision",
	"current_scene": "a13fa4e4-e7d3-4cab-9845-84fb12b186d1",
	"scenes": [
		{
			"uid": "a13fa4e4-e7d3-4cab-9845-84fb12b186d1",
			"name": "example",
			"nodes": {
				"map": "scenes/a13fa4e4-e7d3-4cab-9845-84fb12b186d1/saved-revision/map.simnode.json"
			}
		}
	]
}
```

清单外层及场景条目字段集合固定。uid 为小写 UUID v4，项目内唯一；scenes 顺序是地图顺序，nodes 顺序决定对象顺序。current_scene 指向列出的 uid，空项目为空字符串。name 是损坏场景的显示名称，正常场景读取 Map.name。revision 是合法的非空目录名，不为 `.` / `..`；节点路径的 revision 可以各不相同，以复用未变文件。

nodes 的键为节点 id，路径严格匹配 scenes/<uid>/<revision>/<id>.simnode.json，文本声明的 id 与键相同。路径不允许绝对路径、反斜杠、冒号、空段、`.` / `..`、非法文件名、符号链接或中间文件。资产由 Basemap.path 推导，没有单独资产列表。

创建地图时导入底图副本；保存复用未变节点，其余写新版本后原子替换清单。指纹覆盖清单字节和所引用节点内容，资产通过内容哈希另行校验。失败保留旧清单，旧版本、失败暂存文件及未使用资产不自动删除。损坏场景保留整场景磁盘原文，以草稿叠加原文整体解码修复；损坏清单需要修复后重新读取。

## 场景导出（对外契约）

外部模拟器、分析脚本和编辑器内仿真都使用此文件，不读取私有节点文件。每场景一个 `.simscene.json`，当前 format=sim-scene、version=整数 6。

```json
{
	"format": "sim-scene",
	"version": 6,
	"uid": "a13fa4e4-e7d3-4cab-9845-84fb12b186d1",
	"name": "example",
	"grid": {
		"columns": 8,
		"rows": 6,
		"cell_m": 2.0
	},
	"rule": {"type": "none"},
	"nodes": [
		{
			"id": "terrain",
			"type": "terrain",
			"parent": "staticEntity",
			"properties": {
				"name": "wall",
				"kind": "wall_preset",
				"cells": [
					[1, 1],
					[2, 1]
				],
				"collision_layer": 2,
				"collision_mask": 0,
				"independent_occupy": true,
				"pass_event": "",
				"can_be_destroyed": true,
				"destroy_quota_cost": 5,
				"destroy_event_trigger": ""
			}
		}
	]
}
```

### 外部读取与校验

七个顶层字段必需，顺序为 format、version、uid、name、grid、rule、nodes。rule 先 type（none / capture / fps），再按登记顺序仅含所选规则设置并去掉规则前缀：capture 的 catcher，fps 的 health / attack_quota / attack_damage；类型、范围与 Map 设置相同。无规则为 {"type":"none"}，不允许缺失所选规则的必需设置。只增 rule 字段，sim-scene 仍为 6，读取方应忽略未知字段。uid 是小写 UUID v4；name 遵守 string 名称规则。grid 是 Grid 的 sim=true 属性，当前为 columns / rows / cell_m，类型与限制见固定结构。nodes 是对象数组，顺序与文档一致，不含固定节点或 Basemap；每项必需 id、type、parent、properties。没有纹理、文件路径、视图相机、visible、opacity 或 color。

每个对象 type / parent 按对象表或 schema 校验；id 遵守稳定 id / 保留字 / 不区分大小写唯一规则，所有对象名称按原字符串唯一。properties 只包含 sim=true 且 requires 条件成立的登记属性，按[属性 kind](#通用-json-与属性-kind)与 schema 范围校验，不能把缺失的必要模拟属性当成默认值。

当前所有对象至少导出 name；terrain 额外导出 kind / cells。kind 非空时还必须含 collision_layer、collision_mask、independent_occupy、pass_event、can_be_destroyed、destroy_quota_cost、destroy_event_trigger；kind 为空时只有 name、kind、cells。detection 导出 name、cells、faction、collision_mask、enemy_enter_event_trigger、enemy_exit_event_trigger；jump 导出 name、start、end、quota_cost。camera 导出 name、position、faction、collision_layer、collision_mask、independent_occupy、can_be_destroyed、destroy_quota_cost、destroy_event_trigger、detection_action、enemy_enter_event_trigger、enemy_exit_event_trigger。eventTrigger 导出 name、events；passEvent 导出 name；signalEvent 导出 name、signals；timer 导出 name、interval、events；noticeCli 仅导出 name。object 导出 name、position、collision_layer、collision_mask、can_be_destroyed、destroy_quota_cost、destroy_event_trigger、can_be_picked、pickup_event_trigger、custom_properties；area 导出 name、cells、collision_mask。visible、opacity、color 始终不导出。隐藏对象仍导出；编辑器显隐不能用于判断模拟对象是否存在。

behaviorTree 导出 name、root；root 必须按[行为树格式](behavior_tree.md#树节点)校验节点结构、参数、节点数与深度限制。

坐标 [x, y] 从 0 开始，x 向右对应列，y 向下对应行；每个格子满足 0 ≤ x < columns、0 ≤ y < rows。cell_m 是格子边长的米数；格子 (x, y) 覆盖以 (x × cell_m, y × cell_m) 为左上角的正方形。cells 不重复、最多 10000 项，并按 y、x 排序；读取与校验不依赖数组下标作为身份。character.route 的每个点与 behaviorTree.root 中 target=cell 的每个 cell 参数也必须在当前网格内，越界时拒绝，不裁剪或替换。

先建立所有 id → 对象的索引，再验证引用：node_ref 的空字符串通常合法，但 character.controller 为 behaviorTree 时 behavior 必须非空，否则报 REQUIRED_REFERENCE（properties.behavior）；behavior 的非空引用必须指向 behaviorTree。node_refs 的每一项必须为非空 id；signal_list 每行 target 非空，目标也必须满足 targets，payload 恰好符合其信号类型格式；每场景 noticeCli 不超过一个、character 不超过 10 个，并检查同类型 unique 属性唯一。非空引用必须精确指向当前导出文件内存在且 type 属于 targets 的对象。destroy_event_trigger、enemy_enter_event_trigger 和 enemy_exit_event_trigger 的目标 type 必须是 eventTrigger，不使用显示名称。最后对已加载 terrain、camera 与 character 中 independent_occupy=true 的对象检查同格子的 collision_layer 位交集（只计 cells / position，不计检测帧）；不能因隐藏或颜色状态豁免占位。检测、事件与交互按上面的运行规则执行，Mask 和 area 尚无运行语义。

同版本新增字段允许读取方忽略未知字段；已认识的字段仍严格校验，未支持的版本明确拒绝。新增类型需要读取方明确决定支持、跳过或报不支持，不能按另一已知类型解释。版本演进规则见下节。

仓库内 [pysim](python_sim.md) 实现完整导出校验，并采用严格更新策略：不认识的版本、类型或字段均拒绝并提示「pysim 需要更新」，防止静默遗漏模拟语义。与 Godot 的导出、schema 和协议由默认验证逐字节对拍。

### Schema 与工具

```sh
godot --headless --no-header --path /absolute/editor -s res://tools/dump_schema.gd > schema.json
godot --headless --no-header --path /absolute/editor -s res://tools/export_scene.gd -- /absolute/project
godot --headless --no-header --path /absolute/editor -s res://tools/export_scene.gd -- /absolute/project scene-uid /absolute/output.simscene.json
```

export_scene 的项目目录和输出文件必须是绝对路径；相对路径报错，防止 Godot --path 切换工作目录后误写编辑器仓库。列表逐行输出 uid、名称、exportable / broken，用 tab 分隔。导出可用 uid 或唯一名称；重复名称、找不到场景、损坏场景、清单或写入错误均打印原因并非零退出。warning 在标准错误，不阻止正常场景导出；成功打印输出文件的绝对路径。--no-header 去掉引擎横幅，不能用会抑制脚本输出的 --quiet 替代。

编辑器菜单 / Mod+E 导出内存中的有效场景，包括尚未保存的修改；先提交字段和应用当前场景草稿，草稿失败不写文件。CLI 只读取磁盘项目。编辑器导出首次定位项目上一级，之后记住所选目录。导出使用同目录临时文件后重命名，失败不替换旧目标，不标记项目已保存。

schema 的 format 为 sim-schema，含 node_version=7、export_version=6、fixed_nodes 数组与 types 对象。PropertySpec 的 rule 字段同步到对应 schema 属性（公共属性省略），用于识别规则专属设置；fixed_nodes 给出固定节点 id / type / parent；types 包含全部固定节点类型与对象类型，固定类型的 parent 为空字符串，对象类型的 parent 是唯一分类。

有数量上限的类型额外给出 max_count（noticeCli 为 1、character 为 10）；信号目标类型给出 signal_payload 有序字段数组，使用与 properties 相同的描述结构。signal_list.targets 自动收集这些类型，当前为 [noticeCli]。

每个类型的 properties 是有序数组，每项含 name、kind、default（JSON 编码值）、sim，以及有值的 min、max、exclusive_min、options、targets、requires、unique。unique=true 表示同一类型的节点间该属性值唯一，当前为 character.action_priority；读取 / Script 不自动交换或修正。int 的 min / max 是整数；exclusive_min 缺省为 false，缺省 min / max 仍受 kind 固有规则约束。requires 是同节点属性名，指向属性为非空时才启用 / 导出。default 是新建节点默认值，导出为完整模拟数据，读取方不能依靠它补齐损坏的导出；加载 terrain 种类还会覆盖预设值。

使用 schema 校验 grid 时取 types.Grid 的 sim=true 属性；校验对象时取对应类型的 sim=true 属性，再按 requires 过滤。schema 不是通用 JSON Schema，不含 kind 固有规则或全部跨节点约束；需要同时实现本文的 kind 范围、名称 / id 唯一、保留字、引用、格子边界 / 重复和占位规则。Basemap、visible 等非模拟属性虽出现在 schema 中，不出现在导出文件中。

## 格式演进

新增登记属性不增加节点版本。读取磁盘缺失属性时使用登记默认值，每项生成 PROPERTY_DEFAULTED warning（含节点、字段、文件和行），文档标记已修改；保存补齐后 warning 清除。正常 Script 草稿缺失属性报 MISSING_PROPERTY，未知属性始终报 UNKNOWN_PROPERTY。

当前是开发阶段，没有必须保留的项目或导出文件。不兼容变更包括改名、删除、改变含义、收紧范围、改变 parent、新增固定节点：增加对应的节点 / 项目 / 导出版本，旧版本明确拒绝，旧项目重建，不写迁移或兼容代码，不保留过时格式测试。结构变化会使旧清单失效时同步增加项目版本，项目管理页在进入项目之前显示「仅支持 sim-project 格式版本 7」，不将旧项目打开成一组损坏场景。v6 及其他旧版节点文本报 VERSION；当前仅支持 sim-node 7、sim-project 7、sim-scene 6。

导出版本独立：只增加字段 / 属性时版本不变，外部读取方忽略未知字段；不兼容变化增加导出版本并拒绝旧版本。schema 的两种版本号标明它描述哪套节点与导出契约。新增同版本属性的磁盘默认值规则保留，新增类型不改变已有同版本节点。编辑器不会自动删除旧项目，F5 开发预览改用 user://workspace_preview_v7。

## 诊断与事务

StrictJson 提供字段路径到行号，NodeCodec 生成节点并调用 SceneRules；EditorContext 在 SceneTransaction 候选副本上应用全部草稿，成功一个撤销步骤，失败不修改有效模型。损坏场景则联合解码全部原文与草稿。

Diagnostic 只有 severity、code、message、scene_uid、node_id、file、line、field；line 从 1 开始，field 形如 properties.cells[3]。重复名称、引用和占位错误可分别定位到受影响节点；消息面向用户，code 为程序使用的稳定标识。warning 不阻止保存，Output 的活动日志清空不影响当前诊断。

验证入口：`./tools/verify.sh strict_json scene_model node_codec project_storage editor_state scene_export`；涉及真实编辑器流程时加 scene_documents、document_edgecases、scene_export_ui 等相应 UI 套件。
