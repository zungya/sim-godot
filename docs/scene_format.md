# 场景格式、导出与校验

[返回 README](../README.md) · [架构](architecture.md) · [开发与验证](development.md)

节点与清单是编辑器私有格式：sim-node / 9、sim-project / 9。外部程序读取 sim-scene / 8 导出文件；它包含已经解析、补齐并通过场景校验的模拟数据，不依赖项目目录或编辑器状态。sim-schema 的 logic 段按类别描述每个规则类型的 type、中文 label 与参数 PropertySpec；参数含 required / loaded 等引用约束。sim-schema 描述当前登记的类型与属性，携带节点和导出版本号。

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
| action_list | 动作数组；每项 name 只能是 up、down、left、right、wait、pick、destroy、jump，各最多一次且必须有 wait。destroy 和 jump 只含 name，其他动作恰含 name / quota，quota 为 1–100 的整数。读取接受任意顺序，运行时与保存按上述固定顺序，数组及行冻结；诊断到 properties.<name>[i].name / .quota |
| key_values | 有序数组 [{"key":"type","value":"medkit"}]；0–100 项，每项恰含 key、value。key 为单行 1–64 码位，首尾无 Godot PCRE2 UCP 判定的空白（含 U+180E，完整字符集见 [Python 仿真](python_sim.md#严格加载编码与错误)），且区分大小写不重复；value 为单行 0–256 码位，可以为空，原样保留空格。诊断到 properties.<name>[i].key / .value |
| logic_rows | 规则行数组，0–100 项；category 为 when / conditions / actions；每行恰含 type 和登记参数，按登记顺序输出，详见[规则与通道](#规则与通道) |
| signal_payload | 对象，恰含 fields:key_values；作为 signal 动作的 payload 参数使用，key 序列由目标通道实例的 fields 声明 |
| route | 有序路线点数组，每点恰含 cell（两个整数）与 wait（0–10000 tick）；0–100 点，坐标必须在网格内，缩小网格越界整次拒绝；路径到 [i].cell / .wait |
| behavior_tree | 严格嵌套节点对象，最多 200 节点、16 层；字段顺序为 type、参数、children；完整格式见 [行为树](behavior_tree.md) |
| asset_path | 项目相对路径 assets/<64 位小写 SHA-256>.<扩展名>；扩展名为 png / jpg / webp / bmp / avif / heif |

整数按整数类型读取；浮点数组的 1.0 仍是合法数值。cell / cells / cell_frames 的网格边界，引用的存在 / 类型，以及 signal 动作按目标通道类型的 payload 检查属于场景约束，不能只检查属性自身。color 的透明程度由独立 opacity 表达。

名称长度按 Unicode 码位计算，不按 UTF-16 代码单元或显示字形计算，例如一个 emoji 码位计为 1。首尾裁剪范围是 U+0000–U+0020，包含 ASCII 控制字符、制表符与空格；仅用于判断名称是否为空，不是各语言通用的 Unicode 空白集合。只含 U+0001 的名称被拒绝，只含 U+00A0 或 U+3000 的名称合法；不要直接用 Python str.strip() 或 JavaScript String.length 代替这两项规则。U+000A / U+000D 无论位于名称何处都拒绝。

规范文本由 NodeCodec.write 输出：tab 缩进、末尾一个换行，键按登记顺序；纯数字数组一行，其他数组每项一行，空数组 / 对象为 [] / {}。cells（包括各帧）按 y、x 排序，帧顺序保留。vec2 / color 使用能读回同一 float32 分量的十进制表示，例如 [0.1, -12.25]；整数不带小数部分，标量浮点带小数点或指数。key_values 与 logic_rows 保留行顺序；规则行先 type，再按登记顺序输出参数，payload 对象键按字典序、字段列表每行按 key、value 输出。嵌套数组、行字典和 payload 均冻结，不与输入或登记默认值共享可变容器。JSON 键顺序用于稳定保存，读取方不应把它当作身份。

## 编辑器节点文本

```json
{
	"format": "sim-node",
	"version": 9,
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
		"can_be_destroyed": true,
		"destroy_quota_cost": 5
	}
}
```

外层六个字段全部必需，不接受未知字段。format 为 sim-node，version 为整数 9；id / type / parent 为字符串，在正常文本编辑中不可修改。properties 含该类型全部登记属性，未知属性报 UNKNOWN_PROPERTY；正常 Script 草稿缺失属性报 MISSING_PROPERTY，磁盘缺失属性按[格式演进](#格式演进)补默认值。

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
| rule | LogicLayer | map | 无属性，properties 为 {}；标题 Rule |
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

PropertySpec.rule / schema 的 rule 标记专属设置，Inspector 只显示所选规则的分组；未选规则的设置仍在节点文本中保留，切回恢复。当前版本 v9 的磁盘节点缺失时补默认值并逐项报 PROPERTY_DEFAULTED，文档标记已修改；普通 Script 必须包含全部字段。运行 health 不写入节点；角色 actions 不保存 attack，只有行为树 act 可引用规则动作。

### 对象属性

| type | 唯一允许的 parent | 节点文本属性 |
| --- | --- | --- |
| terrain | staticEntity | name、visible、kind、cells 及下表种类属性 |
| object | staticEntity | name、position、visible、显示 / 碰撞 / 摧毁属性、can_be_picked、custom_properties |
| character | dynamicEntity | name、position、faction、显示 / 碰撞、vision 与 controller 属性（见下表） |
| camera | dynamicEntity | name、visible、position、faction、显示 / 碰撞 / 摧毁属性、detection_action |
| area | semantic | name、visible、cells、opacity、color、collision_mask |
| jump | semantic | name、visible、start、end、quota_cost |
| behaviorTree | behavior | name、root（behavior_tree） |
| detection | semantic | name、visible、cells、faction、opacity、color、collision_mask |
| rule | rule | name、max_runs、when、conditions、actions |
| signalFormatOut | signal | name、fields |

对象节点无其他子层级。terrain、object、camera、area、detection、jump 以及事件链的专用属性见下文。signalFormatOut 保存名称和字段声明，数量不限。

terrain 的 kind 属于空字符串、ground_preset、floor_preset、wall_preset、entrance_preset。空字符串表示未加载种类；cells 始终保留且在当前网格内。以下属性直接属于该节点，不按种类保存多份；全部设置 requires=kind。开门 / 关门由规则动作直接引用地形。

| 属性 | kind / 范围 | 新节点默认值 | sim |
| --- | --- | --- | --- |
| opacity | float，0–1 | 1.0 | false |
| color | color | [1.0, 1.0, 1.0] | false |
| collision_layer | bitmask32 | 1 | true |
| collision_mask | bitmask32 | 0 | true |
| independent_occupy | bool | true | true |
| can_be_destroyed | bool | false | true |
| destroy_quota_cost | int，1–100，单位 quota | 5 | true |

新节点 kind 为空、cells 为空。entrance_preset 是门预设：除棕色 [0.55, 0.38, 0.22] 外与 wall_preset 数值一致；加载 / 切换种类会写入 TerrainPresets 的完整预设覆盖值；卸载只清空 kind，保留当前属性和格子。kind 为空时不绘制、不占位，种类属性在 Inspector 禁用并从导出省略，节点文本仍保留它们。规则动作只能引用已加载地形；卸载仍被开 / 关动作引用的地形时拒绝。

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
| detection_action | cell_frames | [{"ticks": 1, "cells": []}] | true | detectionAction / 动画帧 |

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
- 同一时刻的完整顺序是：整数时刻先切换全部 camera 帧并更新检测，再执行到期 every 规则，之后按 Priority 逐个结算动作并在每次结算后更新检测，最后请求全部到期角色的动作。分数时刻同样在每次动作结算后更新检测，不能等到整数 tick 才判断。动作触发的事件当下执行，随后才更新检测。
- 方向、wait、pick 的 c 来自动作行 quota；destroy 来自决策时目标的 destroy_quota_cost，jump 来自决策时所站 jump 的 quota_cost。destroy / jump 的动作行不能有本地 quota。
- directInput 在编辑器中按 Priority 逐个请求一个动作；formatInput 在编辑器与命令行中均由外部协议托管，同一时刻合成一条请求，按 Priority 排列。编辑器中两种输入同时等待，全部提交后才恢复时间。behaviorTree 在所有宿主的请求阶段自动评估并提交动作，各角色基于同一份已结算世界；评估、复位、记忆与寻路规则见[行为树](behavior_tree.md#执行与复位)。命令行中的 directInput 原地 wait 并提示。观测、稳定的事件 / 原因代码、精确 time / elapsed 与回合控制见[仿真外部协议 v5](sim_protocol.md)。
- 运行视野使用上面的纯数值几何规则，位置和朝向取运行状态。编辑器显隐只控制显示，隐藏角色、地形照常参与调度、占位与视线判断。Mask 和 area 暂无运行语义。

运行前提交当前表单、只应用当前地图的草稿，要求当前地图未损坏且无 error 诊断。其他地图的草稿、冲突诊断与修改标记保持原样，其错误不阻止当前地图运行。运行输入是当前内存文档经 SceneExport.encode 得到的独立数据，包含未保存修改。运行期间 Inspector / 树显示只读初始值，Script 只读，拒绝编辑、历史、增删节点、网格与地图变更；保存 / 导出仍写编辑文档，不保存运行状态。切地图、关闭项目先停止；结束丢弃运行数据并恢复编辑画布，模型、历史和磁盘不会因动作改变。

没有待输入时以每秒 4 tick 推进；等待输入冻结时间，暂停冻结时间并禁用动作输入，运行按钮继续，结束恢复编辑。右侧「运行」页签显示精确 tick（整数加约分分数）、状态、所选角色（未选角色时为当前待输入角色）、阵营、Quota、携带物品、上个动作结果和动作耗时；fps 再显示实时 health，出局者显示原因、对方与出局 tick。只有当前 directInput 角色的按钮可提交；开始与新输入时切到前台并选中待输入角色，结束恢复之前的页签。运行按钮 / Run 菜单使用同一组动作，无运行输入快捷键。

有 formatInput 时开始运行就监听 127.0.0.1，端口在 Run 菜单设置并保存在本机；运行页签显示端口与连接状态。断线暂停并保留世界与意图，重连 start 后继续；外部 reset 重建初始世界，end / close 结束编辑器运行。编辑器结束、切地图或关闭项目时发送 ended 再断开。端口、连接与待回复请求都不属于场景数据。

画布同格的角色、camera、物品、jump 标记按类型及同类型文档顺序缩小分角，依次左上、右下、右上、左下；角色在最上层。超过四个只画前三个与余数（五个为 +2），单个仍居中且尺寸不变。点击与高亮使用小图标自身区域，jump 的同格 S / E 可分别拖动；未显示的对象仍从树中选择。编辑、运行和预览共用派生布局，中心偏移、尺寸与余数不保存或导出。

#### 检测与规则

camera 循环读取 detection_action 的绝对格子；detection 使用 cells。敌方角色的进入 / 离开分别分派 enemy_enter / enemy_exit，停留不重复。area 使用 cells，检测所有在场角色，不按阵营或 Layer / Mask 过滤。三类检测源共用更新：来源按文档顺序，角色按 action_priority 升序；初始化也更新一次，开局在范围内记进入，出局记离开。camera 被摧毁时移除检测源，不产生离开事件。完整时机、条件、动作与执行顺序见[规则与通道](#规则与通道)。

#### pick、destroy 与 jump

- pick 在脚下存在 can_be_picked=true 且未移除的 object 时可选，按文档顺序取第一个，耗时取动作行 quota。决策时锁定该物品的稳定 id；完成时仍存在，则从地图移除、将 id 记入角色携带列表，并立即分派 picked_up 时机。物品已被其他角色拾取或摧毁时失败，不改取脚下另一个物品。
- destroy 在按决策时朝向的面前一格有可摧毁目标时可选，不区分阵营。先按 camera、object、已加载 terrain 格子的类型顺序，再按同类型文档顺序取第一个 can_be_destroyed=true 的目标。决策时锁定对象 id、地形格坐标与目标的 destroy_quota_cost。完成时对象 / 格子仍在，则移除并分派 destroyed 时机；terrain 只移除该格，群中其他格子保留。目标已消失时失败，不重新选目标。未加载地形和 character 不参与目标选择。
- jump 在角色位于某个 jump 的 start（S）时可选，同一 S 有多个 jump 时取文档顺序第一个。决策时锁定该 jump 的 id、end（E）与 quota_cost，E 当时被占也不禁用。完成时按移动相同的占位规则判断 E；可通行则直接移入，朝向不变，否则失败。S 与 E 相同时不与角色自身冲突。

以上动作在完成前不改变世界；失败也消耗全部锁定耗时并保留失败原因。被拾取 / 摧毁的对象不再参与显示、交互、占位和检测；内部可保留 id / 名称元数据以说明已锁定目标的失败和携带物品，不重新使用这些 id。角色各自保存动作结果与相关检测 / 事件记录；「上一个动作」独立保存，后续 signal 或检测不会覆盖动作结果。

运行画布按编辑器显隐显示所有未移除 camera 的当前帧，与选中状态无关；移除的对象 / 格子不显示。打开的地形群使用较淡填充和绿色轮廓，区别于关闭状态。颜色、opacity、visible 仍只来自编辑文档，不进入运行输入。Output 按实际执行顺序记录检测 / 区域进出、规则执行、开 / 关门及失败原因、拾取、摧毁、jump、对外信号，带精确 tick；例如 `[tick 1/5] 规则「警报」→「目标」：text=发现敌人`，整数与约分分数格式与运行页签一致。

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
| can_be_picked | bool | true | true / pickup |
| custom_properties | key_values | [] | true / property |

object 无 requires 和 independent_occupy，不参与占位，可与墙、camera 或其他 object 同格。画布单格物品图标使用自身颜色与不透明度；放置完成才创建节点。can_be_picked=false 禁止运行时拾取；规则是否被引用不影响此开关。custom_properties 的所有文本值原样导出，空列表表示没有自定义属性。

area 的属性为 name、visible、cells、opacity、color、collision_mask；与 detection 相比，没有 faction，name 默认 area、color 默认 [0.35, 0.8, 0.45]。其余为 visible=true、cells=[]、opacity=0.5、collision_mask=0；仅 name、cells、collision_mask 参与模拟。Visibility / Collision 分组、六种选区工具与 detection 相同，不参与占位；角色的进出会分派 area_enter / area_exit，缩小网格同事务裁剪 area.cells。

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

detection 无 Layer 和 IndependentOccupy，选区不参与占位；Mask 仅携带数据，没有运行语义。faction 在 cells 之后，默认 blue，选项 red / blue，标签为红方 / 蓝方，sim=true。camera 的 faction 在 position 之后，定义与 detection 相同。Visibility 分组显示 visible、opacity、color；Collision 显示 Mask。

| jump 属性 | kind / 范围 | 默认值 | sim |
| --- | --- | --- | --- |
| name | string | jump | true |
| visible | bool | true | false |
| start | cell | [0, 0] | true |
| end | cell | [0, 0] | true |
| quota_cost | int，1–100，quota | 1 | true |

jump 不含实体或碰撞属性，起终点可同格，必须在当前网格内。放置操作将创建与两个端点设置合成一个事务；待创建状态和移动预览不保存。缩小网格时 terrain、area、detection 与 camera 各帧的格子被裁剪，character / object / camera 位置或 jump 的端点越界则整次拒绝，诊断定位到 position / start / end。

删除对象通过事务检查未应用草稿及引用；失败不改变模型、历史或草稿。layer / mask 按完整 32 位保存；第 N 层对应 2^(N-1)。

### 规则与通道

固定分类 rule 位于 semantic 与 signal 之间，标题 Rule。rule 是保留 id，规则只能建在该分类，自动 id 为 rule_1、rule_2……；类型名为保留 id 时通用编号从 _1 起。signal 下只提供 signalFormatOut（对外信号）。规则及通道没有 visible，也不在画布绘制。

| 类型 | 属性（按顺序） | 默认值 / 范围 |
| --- | --- | --- |
| rule | name、max_runs、when、conditions、actions | rule、0、[]、[]、[]；全部 sim=true |
| signalFormatOut | name、fields | 名称默认 signalFormatOut；字段为 key_values，默认 []；两项 sim=true，数量不限 |

max_runs 是 0–2147483647 的整数，0 不限、1 只执行一次；start / reset 重新计数。when、conditions、actions 均为各 0–100 行的 logic_rows，可以为空。when 为空时永不执行，Inspector 显示提示但可保存。行字段恰为 type 加该类别登记参数，未知类型、缺失 / 未知字段、错误参数全部拒绝。引用用稳定 id；除了 eliminated.character 可以为空，其余引用必填、存在且类型符合。三个列表的类别由 PropertySpec.category 与 schema.logic 决定。

| when.type | 参数 | 时点 / 触发者 |
| --- | --- | --- |
| picked_up | object → object | pick 成功后；拾取者 |
| destroyed | target → object / camera / terrain | destroy 成功后；摧毁者，地形每格分别发生 |
| enemy_enter / enemy_exit | detector → camera / detection | 检测进入 / 离开；该敌方角色 |
| area_enter / area_exit | area → area | 区域进入 / 离开；该角色，含开局进入与出局离开 |
| eliminated | character → character，空表示任意角色 | 出局事件之后、掉落之前；出局者 |
| every | ticks：1–2147483647 整数 | 第 N、2N… 个整数 tick，切帧 / 检测后、动作前；无触发者 |

| conditions.type | 参数 / 含义 |
| --- | --- |
| actor_faction | faction：red / blue，触发者阵营相等 |
| actor_is | character → character，触发者是该角色 |
| actor_carries | object → object，触发者携带该物品；出局规则仍可见掉落前的携带物 |

条件全部成立才执行；没有触发者时上述条件全部不成立。发生一次时机时按规则文档顺序检查；同一规则即使有多行匹配也只执行一次。先检查 max_runs 与条件，通过后计数加一，记录 rule 世界事件，再依 actions 顺序执行。多个 every 行同 tick 到期也只执行一次。本版动作不会分派新时机，不形成连锁。

| actions.type | 参数 | 效果 |
| --- | --- | --- |
| open | terrain → 已加载 terrain | 仅当前 IndependentOccupy=true 时打开；否则无变化、无事件 |
| close | terrain → 已加载 terrain | 仅关闭曾由规则打开且当前仍打开的地形；恢复占位前检查剩余 cells 上共享 Layer 的在场占位 character / camera，有冲突则保持打开，记录 success=false 和文档顺序第一个 by；成功记录 success=true。没有打开则无变化、无事件 |
| signal | target → signalFormatOut、payload | payload 恰为 fields；字段 key 序列与目标通道实例一致，记录 signal |

signalFormatOut 的 fields 是有序声明：每行 key 为字段名，value 为新动作的默认值，沿用 key_values 的完整限制（0–100 行、key 为 1–64 码位的非重复单行文本且首尾无空白、value 为 0–256 码位单行文本）。规则的 payload 恰为 {"fields": [...]}，key 序列必须与目标通道的 fields 完全相同，包含顺序；值由每个动作分别填写。信号事件的 name 取通道名称，动作没有单独的信号名。

Inspector 的通道字段编辑在一个事务内同步所有引用动作：新增按位置补默认值、删除移除值、改名与排序保留相应行的已填值，只改默认值不改已有动作。Script 编辑必须同时提供一致的规则；未同步时整体拒绝，SIGNAL_FIELDS 定位到第一个缺少、多出、错误名称或错误顺序的 key（如 properties.actions[1].payload.fields[0].key），消息带通道名称。发送行的字段名固定，只能改值；切换目标按同名字段保留值，其他取新默认值，并按新通道排序，一个撤销步骤。

例如目标通道声明为 {"name":"目标","fields":[{"key":"team","value":"red"},{"key":"points","value":"0"}]}，规则可发送：

```json
{
  "name": "警报",
  "max_runs": 1,
  "when": [{"type": "enemy_enter", "detector": "camera"}],
  "conditions": [{"type": "actor_faction", "faction": "red"}],
  "actions": [
    {"type": "open", "terrain": "terrain"},
    {"type": "signal", "target": "signalFormatOut", "payload": {"fields": [{"key": "team", "value": "blue"}, {"key": "points", "value": "10"}]}}
  ]
}
```

运行只修改私有副本。terrain.open 表示当前打开的格子，成功关门后列表缩小，占位、视线、全局观测、行为树地图知识和画布同时恢复。日志顺序如 pick → rule → open / signal，eliminated → rule → 动作 → drop → 检测离开。对外信号与完整字段进入世界事件，不进入角色观测；[协议 v5](sim_protocol.md) 给出字段顺序。

删除被规则行引用的目标会拒绝，提示 `不能删除「X」：规则「Y」仍引用它。`，诊断定位到参数，例如 properties.actions[1].terrain；重命名不改变引用。名称 / max_runs 和三个列表均可在 Inspector 编辑，也可在 Script 编辑完整规则。登记菜单生成参数与通道格式字段，引用支持转到；实体末尾的「规则」组提供反向引用和预填模板。行排序、模板创建及通道快速新建均走事务，非法输入恢复原值；展开状态不保存。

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
	"version": 9,
	"revision": "saved-revision",
	"current_scene": "a13fa4e4-e7d3-4cab-9845-84fb12b186d1",
	"scenes": [
		{
			"uid": "a13fa4e4-e7d3-4cab-9845-84fb12b186d1",
			"name": "example",
			"nodes": {
				"map": "scenes/a13fa4e4-e7d3-4cab-9845-84fb12b186d1/saved-revision/map.simnode.json"
			},
			"analysis": {
				"intruder": "",
				"start": null,
				"goal": null,
				"waypoints": [],
				"use_pd": true,
				"use_ticks": true,
				"pd_weight": 1.0,
				"tick_weight": 0.1,
				"response_time": 0,
				"time_limit": null,
				"strength": "medium",
				"rules": []
			}
		}
	]
}
```

清单外层字段集合固定；场景条目含必填 uid、name、nodes 和可选 analysis，其他字段拒绝。uid 为小写 UUID v4，项目内唯一；scenes 顺序是地图顺序，nodes 顺序决定对象顺序。current_scene 指向列出的 uid，空项目为空字符串。name 是损坏场景的显示名称，正常场景读取 Map.name。revision 是合法的非空目录名，不为 `.` / `..`；节点路径的 revision 可以各不相同，以复用未变文件。

### 每张地图的分析设置

`analysis` 只保存分析输入，按示例顺序固定写出以下字段；对象存在时全部字段必填，不接受未知字段。

| 字段 | 类型、范围与默认值 |
| --- | --- |
| `intruder` | 字符串，默认空；保存稳定节点 ID，空值在分析时按现有规则选择唯一红方 |
| `start` / `goal` | `null` 或 `[x, y]`；坐标为有符号 32 位整数；默认 `null`，表示未显式指定（起点在分析时取角色位置） |
| `waypoints` | 格坐标数组，每项同上但不允许 `null`；默认 `[]` |
| `use_pd` / `use_ticks` | 布尔值，默认都为 `true` |
| `pd_weight` / `tick_weight` | 大于 0 且不超过 1000 的有限数值，默认 1.0 / 0.1 |
| `response_time` | 0–1000000 的整数 tick，默认 0 |
| `time_limit` | `null`（自动）或 1–100000 的整数 tick，默认 `null`；自动计算出的值不保存 |
| `strength` | `low` / `medium` / `high`，默认 `medium` |
| `rules` | PD 规则数组，默认 `[]`；每项固定按 `node_type`、`target`、`type`、`pd` 顺序写出，前三项为字符串，`pd` 为 0–1 的有限数值 |

例如一条规则为 `{"node_type":"area","target":"node:area_1","type":"enter","pd":0.4}`。这里的 PD 规则属于编辑器分析设置，与场景中的逻辑规则分开。

没有 `analysis` 的 v9 清单照常打开，每张地图使用默认空设置，不报警告、不标记修改，打开时不写盘；明确保存时为每张地图写出 `analysis`，所以 sim-project 仍为 **v9**。读取先经过 StrictJson；JSON 语法错误仍是整个清单的错误。有效 JSON 中的分析设置若字段、类型或范围非法，则仅该地图退回默认设置，Validation 以 `ANALYSIS_SETTINGS` 警告报告地图 uid、清单文件、行号和 `scenes[i].analysis...` 字段路径，不阻止其他地图和模型加载，也不使项目自动变脏。下次明确保存会写出回退后的设置。

读取不检查引用存在性、规则适用性或地图几何：已删除目标、未知规则标识、格子越界 / 被占据等留到开始分析时报诊断，规则行保留失效引用。只有输入保存；搜索结果、预演缓存、任务进度、自动时间上限、选中行和断点不写入清单、节点文件或导出。

当前设置与上次保存值不同时标记该地图已修改，但不进入撤销历史；恢复到已保存值会清除这部分修改标记。重新读取、外部干净重载和关闭后重开都从磁盘恢复设置并丢弃结果 / 缓存；未保存设置会阻止外部自动重载并报告冲突。保存失败保留旧清单及未保存输入。

### 节点与原子保存

nodes 的键为节点 id，路径严格匹配 scenes/<uid>/<revision>/<id>.simnode.json，文本声明的 id 与键相同。路径不允许绝对路径、反斜杠、冒号、空段、`.` / `..`、非法文件名、符号链接或中间文件。资产由 Basemap.path 推导，没有单独资产列表。

创建地图时导入底图副本；保存复用未变节点，其余写新版本后原子替换清单。只改分析设置不写节点文件；规范清单和输入都未变化时保存为空操作（含 revision 不变），第二次保存整个清单逐字节稳定。指纹覆盖清单字节和所引用节点内容，资产通过内容哈希另行校验。失败保留旧清单，旧版本、失败暂存文件及未使用资产不自动删除。损坏场景保留整场景磁盘原文，以草稿叠加原文整体解码修复；损坏清单需要修复后重新读取。

## 场景导出（对外契约）

外部模拟器、分析脚本和编辑器内仿真都使用此文件，不读取私有节点文件。每场景一个 `.simscene.json`，当前 format=sim-scene、version=整数 7。

```json
{
	"format": "sim-scene",
	"version": 8,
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
				"can_be_destroyed": true,
				"destroy_quota_cost": 5
			}
		}
	]
}
```

### 外部读取与校验

七个顶层字段必需，顺序为 format、version、uid、name、grid、rule、nodes。rule 先 type（none / capture / fps），再按登记顺序仅含所选规则设置并去掉规则前缀：capture 的 catcher，fps 的 health / attack_quota / attack_damage；类型、范围与 Map 设置相同。无规则为 {"type":"none"}，不允许缺失所选规则的必需设置。当前导出版本为 8；同版本只增字段时读取方可忽略未知字段。uid 是小写 UUID v4；name 遵守 string 名称规则。grid 是 Grid 的 sim=true 属性，当前为 columns / rows / cell_m，类型与限制见固定结构。nodes 是对象数组，顺序与文档一致，不含固定节点或 Basemap；每项必需 id、type、parent、properties。没有纹理、文件路径、视图相机、visible、opacity 或 color。

每个对象 type / parent 按对象表或 schema 校验；id 遵守稳定 id / 保留字 / 不区分大小写唯一规则，所有对象名称按原字符串唯一。properties 只包含 sim=true 且 requires 条件成立的登记属性，按[属性 kind](#通用-json-与属性-kind)与 schema 范围校验，不能把缺失的必要模拟属性当成默认值。

当前所有对象至少导出 name；terrain 额外导出 kind / cells。kind 非空时还必须含 collision_layer、collision_mask、independent_occupy、can_be_destroyed、destroy_quota_cost；kind 为空时只有 name、kind、cells。detection 导出 name、cells、faction、collision_mask；jump 导出 name、start、end、quota_cost。camera 导出 name、position、faction、collision_layer、collision_mask、independent_occupy、can_be_destroyed、destroy_quota_cost、detection_action。rule 导出 name、max_runs、when、conditions、actions；signalFormatOut 导出 name、fields。object 导出 name、position、collision_layer、collision_mask、can_be_destroyed、destroy_quota_cost、can_be_picked、custom_properties；area 导出 name、cells、collision_mask。visible、opacity、color 始终不导出。隐藏对象仍导出；编辑器显隐不能用于判断模拟对象是否存在。

behaviorTree 导出 name、root；root 必须按[行为树格式](behavior_tree.md#树节点)校验节点结构、参数、节点数与深度限制。

坐标 [x, y] 从 0 开始，x 向右对应列，y 向下对应行；每个格子满足 0 ≤ x < columns、0 ≤ y < rows。cell_m 是格子边长的米数；格子 (x, y) 覆盖以 (x × cell_m, y × cell_m) 为左上角的正方形。cells 不重复、最多 10000 项，并按 y、x 排序；读取与校验不依赖数组下标作为身份。character.route 的每个点与 behaviorTree.root 中 target=cell 的每个 cell 参数也必须在当前网格内，越界时拒绝，不裁剪或替换。

先建立所有 id → 对象的索引，再验证引用：node_ref 的空字符串通常合法，但 character.controller 为 behaviorTree 时 behavior 必须非空，否则报 REQUIRED_REFERENCE（properties.behavior）；behavior 的非空引用必须指向 behaviorTree。规则行引用按 schema.logic 参数验证 required / targets / loaded，signal 的 payload 恰好符合目标通道的 signal_payload，fields 的 key 序列与通道实例 fields 完全一致；character 不超过 10 个，并检查同类型 unique 属性唯一。非空引用必须精确指向当前导出文件内存在且 type 属于 targets 的对象。最后对已加载 terrain、camera 与 character 中 independent_occupy=true 的对象检查同格子的 collision_layer 位交集（只计 cells / position，不计检测帧）；不能因隐藏或颜色状态豁免占位。检测、事件与交互按上面的运行规则执行，Mask 尚无运行语义，area 已参与规则进出检测。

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

schema 的 format 为 sim-schema，含 node_version=9、export_version=8、fixed_nodes 数组与 types 对象。PropertySpec 的 rule 字段同步到对应 schema 属性（公共属性省略），用于识别规则专属设置；fixed_nodes 给出固定节点 id / type / parent；types 包含全部固定节点类型与对象类型，固定类型的 parent 为空字符串，对象类型的 parent 是唯一分类。

有数量上限的类型额外给出 max_count（character 为 10）；信号目标类型给出 signal_payload 有序字段数组，使用与 properties 相同的描述结构。signalFormatOut 的描述为一个 name=fields、kind=key_values、default=[]、keys_from=fields 的字段；keys_from 指向目标通道实例的同名属性，读取方必须比较 payload 对应数组的 key 序列与该属性，不能只验证类型。signal 动作的 target 参数自动收集这些类型，当前为 [signalFormatOut]。schema.logic 按 when / conditions / actions 列出 type、label、parameters；logic_rows 属性另含 category，参数引用含 required / loaded。

每个类型的 properties 是有序数组，每项含 name、kind、default（JSON 编码值）、sim，以及有值的 min、max、exclusive_min、options、targets、requires、unique。unique=true 表示同一类型的节点间该属性值唯一，当前为 character.action_priority；读取 / Script 不自动交换或修正。int 的 min / max 是整数；exclusive_min 缺省为 false，缺省 min / max 仍受 kind 固有规则约束。requires 是同节点属性名，指向属性为非空时才启用 / 导出。default 是新建节点默认值，导出为完整模拟数据，读取方不能依靠它补齐损坏的导出；加载 terrain 种类还会覆盖预设值。

使用 schema 校验 grid 时取 types.Grid 的 sim=true 属性；校验对象时取对应类型的 sim=true 属性，再按 requires 过滤。schema 不是通用 JSON Schema，不含 kind 固有规则或全部跨节点约束；需要同时实现本文的 kind 范围、名称 / id 唯一、保留字、引用、格子边界 / 重复和占位规则。Basemap、visible 等非模拟属性虽出现在 schema 中，不出现在导出文件中。

## 格式演进

新增登记属性不增加节点版本。读取磁盘缺失属性时使用登记默认值，每项生成 PROPERTY_DEFAULTED warning（含节点、字段、文件和行），文档标记已修改；保存补齐后 warning 清除。正常 Script 草稿缺失属性报 MISSING_PROPERTY，未知属性始终报 UNKNOWN_PROPERTY。

当前是开发阶段，没有必须保留的项目或导出文件。不兼容变更包括改名、删除、改变含义、收紧范围、改变 parent、新增固定节点：增加对应的节点 / 项目 / 导出版本，旧版本明确拒绝，旧项目重建，不写迁移或兼容代码，不保留过时格式测试。结构变化会使旧清单失效时同步增加项目版本，项目管理页在进入项目之前显示「仅支持 sim-project 格式版本 9」，不将旧项目打开成一组损坏场景。v8 及其他旧版节点文本报 VERSION；当前仅支持 sim-node 9、sim-project 9、sim-scene 8。

导出版本独立：只增加字段 / 属性时版本不变，外部读取方忽略未知字段；不兼容变化增加导出版本并拒绝旧版本。schema 的两种版本号标明它描述哪套节点与导出契约。新增同版本属性的磁盘默认值规则保留，新增类型不改变已有同版本节点。编辑器不会自动删除旧项目，F5 开发预览改用 user://workspace_preview_v9。

## 诊断与事务

StrictJson 提供字段路径到行号，NodeCodec 生成节点并调用 SceneRules；EditorContext 在 SceneTransaction 候选副本上应用全部草稿，成功一个撤销步骤，失败不修改有效模型。损坏场景则联合解码全部原文与草稿。

Diagnostic 只有 severity、code、message、scene_uid、node_id、file、line、field；line 从 1 开始，field 形如 properties.cells[3]。重复名称、引用和占位错误可分别定位到受影响节点；消息面向用户，code 为程序使用的稳定标识。warning 不阻止保存，Output 的活动日志清空不影响当前诊断。

验证入口：`./tools/verify.sh strict_json scene_model node_codec project_storage editor_state scene_export`；涉及真实编辑器流程时加 scene_documents、document_edgecases、scene_export_ui 等相应 UI 套件。
