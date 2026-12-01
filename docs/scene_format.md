# 场景格式、导出与校验

[返回项目首页](../README.md) · [架构](architecture.md) · [开发与验证](development.md)

这份文档定义场景数据的全部格式：编辑器保存的节点文本和项目清单、给外部程序读取的导出文件、schema，以及运行时的行动、视野和规则约定。它写给读取导出文件的外部程序作者、在其他程序里复现仿真的人和修改编辑器的人。

| 格式 | 版本 | 谁读写 |
| --- | --- | --- |
| 节点文本 sim-node | 9 | 编辑器私有 |
| 项目清单 sim-project | 10 | 编辑器私有 |
| 场景导出 sim-scene | 8 | 外部程序读取：已经解析、补齐并通过场景校验的模拟数据，不依赖项目目录或编辑器状态 |
| schema sim-schema | 带节点和导出的版本号 | 描述当前登记的类型与属性；其中 logic 段按类别列出每种规则类型的 type、固定英文 label 和参数 PropertySpec，参数含 required / loaded 等引用约束 |

## 通用 JSON 与属性 kind

**写出：** 节点文本、导出、清单和协议都用 StrictJson.stringify 写出。U+0000–U+001F 中，`\b \f \n \r \t` 使用标准的短转义，其余使用小写的 `\u00xx`；字符串里不能有这些原样的控制字符，也不用非标准的 `\v`。

**读取：** 文件为 UTF-8 JSON。

- 拒绝注释、尾随逗号、重复键（包括 Unicode 转义后才重复的键）、字符串中非法的控制字符、非标准数字、超过 64 层的嵌套，以及值后面的多余内容；属性不接受 null。
- 整数的写法不含小数点或指数，不能用布尔值代替数值。浮点 kind 可以接收整数或浮点的写法。
- 数值必须有限，绝对值不超过 1e15；下表与 schema 可能给出更严格的范围。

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

**补充：**

- 整数按整数类型读取；浮点数组里的 1.0 仍是合法数值。
- cell / cells / cell_frames 的网格边界、引用的存在与类型，以及 signal 动作按目标通道检查 payload，都属于场景级的约束，不能只检查属性本身。
- color 没有透明度，透明程度由独立的 opacity 表示。

**名称的长度与空白：**

- 长度按 Unicode 码位计算，不按 UTF-16 代码单元或显示的字形计算，例如一个 emoji 码位计为 1。
- 首尾裁剪的范围是 U+0000–U+0020，包括 ASCII 控制字符、制表符和空格；它只用来判断名称是否为空，不是各种语言通用的 Unicode 空白集合。所以只含 U+0001 的名称被拒绝，只含 U+00A0 或 U+3000 的名称合法。不要直接用 Python 的 str.strip() 或 JavaScript 的 String.length 代替这两条规则。
- U+000A / U+000D 无论出现在名称的什么位置都拒绝。

**规范文本：** 由 NodeCodec.write 输出。

- tab 缩进，末尾一个换行，键按登记顺序；纯数字数组写成一行，其他数组每项一行，空数组 / 对象写成 [] / {}。
- cells（包括各帧）按 y、x 排序，帧的顺序保持不变。
- vec2 / color 使用能读回同一个 float32 分量的十进制写法，例如 [0.1, -12.25]；整数不带小数部分，标量浮点带小数点或指数。
- key_values 与 logic_rows 保留行的顺序；规则行先写 type，再按登记顺序写参数；payload 对象的键按字典序，字段列表每行按 key、value 输出。
- 嵌套数组、行字典和 payload 都被冻结，不与输入或登记默认值共享可变容器。
- JSON 键的顺序用于稳定保存，读取方不应把它当作身份。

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

**外层字段：** 六个字段全部必需，不接受未知字段。

- format 为 sim-node，version 为整数 9。
- id / type / parent 为字符串，正常的文本编辑不能修改它们。
- properties 含该类型的全部登记属性。未知属性报 UNKNOWN_PROPERTY；正常 Script 草稿缺少属性报 MISSING_PROPERTY；磁盘文件缺少属性时按[格式演进](#格式演进)补默认值。

**id 与名称：**

- id 匹配 `[A-Za-z0-9_.-]{1,128}`，不能是 `.` 或 `..`，在场景内不区分大小写唯一。
- 对象不能使用下表中的任何保留 id，包括大小写变体。
- 对象名称在同一场景内按原字符串唯一；改名不改变 id，也不影响引用。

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

固定节点必须齐全，身份、类型和 parent 都要匹配。visible 是本地显示开关，父层隐藏时不改写子节点的属性。

**Basemap：**

- path / size 在创建地图、读取磁盘或修复损坏场景时确定，正常的 Script 编辑中只读。
- 纹理单独加载，按文件哈希和实际的图片尺寸校验。
- offset 允许负数；测量端点的每个分量非负，且在 [0, size] 内，两个端点不能重合；real_length_m 大于 0。

**Grid：** columns / rows 各为 1–10000，总数 columns × rows 不超过 10000；cell_m 为大于 0 的有限数，单位米。底图比例与格距从测量值推导：

```text
meters_per_pixel = real_length_m / distance(measure_start, measure_end)
cell_px = cell_m / meters_per_pixel
```

**调整行列：**

- 推导值不保存。手动调整行列后，网格不必继续覆盖整张底图。
- 缩小时，在同一事务中删除所有 cells 属性和 cell_frames 各帧中超出范围的格子，可以撤销。
- 单格的 cell 属性不裁剪：位置或端点会越界时，拒绝整个缩小事务。

### 地图交互规则

Map 在 name、visible 之后依次登记以下五项，全部 sim=true：

| 属性 | 类型与默认值 | 所属规则 |
| --- | --- | --- |
| interaction_rule | enum none / capture / fps，默认 none | 公共（选择器） |
| capture_catcher | enum red / blue，默认 red | capture |
| fps_health | int 1–100，默认 4 | fps |
| fps_attack_quota | int 1–100，默认 1 | fps |
| fps_attack_damage | int 1–100，默认 1 | fps |

完整的标签与规则见[交互规则](interaction_rules.md#设置保存与导出)。

- PropertySpec.rule 和 schema 中的 rule 标出规则专属的设置，Inspector 只显示所选规则的分组；未选规则的设置仍保留在节点文本里，切回来就恢复。
- 当前版本 v9 的磁盘节点缺少这些属性时补默认值，逐项报 PROPERTY_DEFAULTED，文档标记为已修改；普通的 Script 必须包含全部字段。
- 运行中的 health 不写入节点。角色的 actions 不保存 attack；只有行为树的 act 可以引用规则动作。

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

**种类：**

- 新节点的 kind 和 cells 都为空。
- entrance_preset 是门的预设：除了颜色为棕色 [0.55, 0.38, 0.22]，数值与 wall_preset 相同。
- 加载或切换种类时，写入 TerrainPresets 的整套预设值；卸载只清空 kind，保留当前的属性和格子。
- kind 为空时不绘制、不占位；种类属性在 Inspector 中禁用，导出时省略，但节点文本仍保留它们。
- 规则动作只能引用已加载的地形；卸载仍被开门 / 关门动作引用的地形时，操作被拒绝。

**占位规则：** 能占位的对象是已加载的 terrain、camera 和 character（具备 collision_layer、independent_occupy，且 requires 成立）。

- 同一格子上的两个这类对象都是 independent_occupy=true、且 Layer 按位与不为 0 时，拒绝该场景；任意一方没勾选或 Layer=0 时不占位。
- 四种地形预设都写入 independent_occupy=true。
- 隐藏、opacity、Mask 不影响这个判断。
- 加载或切换种类、修改 Layer、绘制、应用文本，都不能产生这种冲突。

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

- camera 没有 requires 属性。camera 和 character 的 position 参与实体占位。
- 检测帧中的格子从不参与占位；它们保存地图的绝对坐标，移动 camera 时不跟着平移。
- 缩小网格时在同一事务中裁剪所有帧；position 会越界时整次拒绝。
- 帧的校验定位到具体的嵌套路径和行号，例如 properties.detection_action[2].cells[3]。
- 帧选择、移动预览和待创建状态不进入 JSON。编辑时只显示选中 camera 的选中帧；仿真时循环显示所有未被摧毁的 camera 的当前帧。

### 行为树分类与数据

- 固定分类 behavior 是 map 下、signal 之后的 LogicLayer，id 保留。
- behaviorTree 只能位于 behavior 下，只有 name、root 两个属性：默认名称为 behaviorTree，默认 root 为「巡逻守卫」模板；没有显隐，也没有画布标记。name 与 root 都导出；被角色引用的树不能删除。
- root 的树结构、参数、模板以及路线的格式见[行为树格式](behavior_tree.md)。
- root / route 的全部嵌套容器都冻结，保存时使用规范的键顺序并保留路线顺序，第二次保存的字节不变；两者中的 cell 都受网格约束。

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

**控制方式与显示文本：**

- Controller 的显示文本依次为 directInput、FormatInput(resp)、行为树。behaviorTree 控制方式要求 behavior 非空，否则报 REQUIRED_REFERENCE（properties.behavior）；必须先选好树再切换控制方式。其他控制方式也保留并导出 behavior。
- 观测等级依次显示为「仅自身观测」「开局地图 + 自身观测」「全局（上帝视角）」，路线模式显示为「循环 / 往返」。
- 角色的全部模拟属性都导出，只省略 visible / opacity / color。角色没有 requires 属性。

**Priority 与数量：**

- action_priority 只在 character 之间唯一，每个场景最多 10 个角色（包括 NPC）。
- 重复时，在每个相关节点的 properties.action_priority 上报 UNIQUE_VALUE。Inspector 中选择被占用的值会在同一事务中交换两个角色的值；文本或文件中的重复则整体拒绝。
- 新建时只按范围分配最小的空闲值，无法分配时拒绝，不会夹取成已有的值。

**阵营：** camera / detection 也有 faction，默认 blue。不同阵营互为敌人；阵营与 Layer / Mask 和显示颜色无关。

**位置与视野显示：**

- 角色位置参与 Layer / IndependentOccupy 占位：默认不能与墙、门或另一个角色同格，可以与 ground、object、camera 同格。
- 编辑器的放置和移动只改 position，不执行方向动作，也不改变 facing；修改 facing 会改变人形图标的方向指示。
- vision 参数决定下文的可见格。选中且可见的 character 显示视野的填充与轮廓，使用角色颜色，填充 Alpha=0.16、轮廓 Alpha=0.65，与角色的 opacity 无关；隐藏或取消选择后不显示。这个高亮只是画布的派生数据，不是可编辑的选区，不参与点选，不保存也不导出。

#### 视野计算

外部程序可按以下规则得到与 CharacterVision 相同的结果：

1. 格子 (x, y) 的中心为 (x+0.5, y+0.5)，y 向下。角色所在格为 P，网格内目标格为 C，d=C−P。朝向向量 up=(0,−1)、down=(0,1)、left=(−1,0)、right=(1,0)。
2. 候选格是三者并集：P 本身；dx²+dy²≤vision_range² 且 d 与朝向夹角≤vision_angle/2 的格子（含边界，角度比较允许 1e-9 度误差，360° 为全向）；max(|dx|,|dy|)≤awareness_range 的格子。贴身感知包括斜角与身后，0 时关闭邻格感知，P 仍可见；它可超过扇形范围。结果只含当前网格内的格子。
3. 遮挡集合只含 kind 非空、independent_occupy=true、collision_layer 与角色 Layer 按位与非零的 terrain.cells。其他角色、camera、object、未加载地形、不同层地形都不遮挡；打开的门（independent_occupy=false）不遮挡。地形显隐、不透明度、Mask、阵营不改变此集合。
4. 候选 C 可见，当且仅当从 P 中心到 C 中心的线段不穿过 P、C 以外任一遮挡格的内部；线段若恰过整数格点，则格点四周不在线段上的两个格子不能同时属于遮挡集合。只擦过一个遮挡格的角允许通过，两个斜角相接的遮挡格阻断通路。P、C 本身即使属于遮挡集合也不阻断这条线段，所以墙格自身可见；贴身感知同样接受此检查。遮挡判断对 P / C 对称。

**实现要点：** 用整数的交叉乘积比较下一个 x / y 格边的相交时刻；两者相等时同时跨过两个轴，并检查两个旁格，以免出现格点误差。扇形角度用双精度标量比较，距离用整数平方。计算只读取有效模型，与缩放、绘制和当前选择无关。

**画布缓存：**

- 缓存依赖网格大小、角色的 position / facing / vision_range / vision_angle / awareness_range / collision_layer，以及实际的遮挡格集合；只有这些输入变化时才重新计算可见格和轮廓。
- 颜色变化只更新绘制，opacity 不影响视野的 Alpha；相机平移和缩放只变换缓存的几何。
- 修改地形、改变种类 / Layer / IndependentOccupy、缩放网格，以及撤销 / 重做，都按相同的输入重新求值。
- 切换地图或重新绑定时释放视图缓存；缓存不进入节点文本、项目、导出或 session.view。

#### 行动约定

编辑器内仿真和外部读取方共用以下确定性规则。character 不能被摧毁。动作只可从该角色登记的 actions 中选择；方向与 wait 不因目标被挡住而禁用。pick、destroy、jump 只在存在下述目标时可选，没有目标时按钮禁用并说明原因。

- 时间以 tick 计，从 0 开始。Quota **固定为 1–5**；Quota 为 q 的角色在第 k tick 的 k、k+1/q…k+(q−1)/q 各有一次行动机会。每 tick 最多 10 个行动时刻：0、1/5、1/4、1/3、2/5、1/2、3/5、2/3、3/4、4/5；间隔不均匀。时间精确表示，不能按浮点近似比较；每 tick 60 个整数单位是完整表示这些时刻的最小单位，内核直接跳至下一个时刻，不逐单位推进。
- 决策时只记录动作意图，不改变位置或朝向。动作耗时 c 在决策后的第 c 次机会完成，即 t+c/q；执行期间不请求新动作，不能取消、替换或排队。完成时先结算，再请求下一动作。
- up、down、left、right 在完成时转向该方向并尝试移动一格。目标越出网格，或与同 Layer 且双方 IndependentOccupy=true 的已加载地形、camera、character 冲突，则原地转向，失败原因进入该角色自己的事件记录。失败照样消耗全部耗时。object 不占位；ground、camera 默认与角色无共同 Layer，可同格。打开的门不占位。wait 完成时不改变位置与朝向。
- 同一时刻先结算全部到期动作，按 action_priority 从小到大，每个动作读取前一个动作完成后的状态；全部结算后才提出这一时刻的请求，所有决策基于同一份世界状态，提交意图不改变它。两人抢同一格时 Priority 小的先进入；两人互换位置都失败；尾随是否成功取决于前后角色的 Priority。
- 同一时刻的完整顺序是：整数时刻先切换全部 camera 帧并更新检测，再执行到期 every 规则，之后按 Priority 逐个结算动作并在每次结算后更新检测，最后请求全部到期角色的动作。分数时刻同样在每次动作结算后更新检测，不能等到整数 tick 才判断。动作触发的事件当下执行，随后才更新检测。
- 方向、wait、pick 的 c 来自动作行 quota；destroy 来自决策时目标的 destroy_quota_cost，jump 来自决策时所站 jump 的 quota_cost。destroy / jump 的动作行不能有本地 quota。
- 三种控制方式的输入：
  - directInput 在编辑器中按 Priority 逐个请求一个动作；在命令行中原地 wait，并给出提示。
  - formatInput 在编辑器和命令行中都由外部协议托管，同一时刻的角色合成一条请求，按 Priority 排列。编辑器中两种输入同时等待，全部提交后时间才继续。
  - behaviorTree 在所有宿主的请求阶段自动评估并提交动作，各角色都基于同一份已结算的世界；评估、复位、记忆和寻路规则见[行为树](behavior_tree.md#执行与复位)。
  - 观测、稳定的事件与原因代码、精确的 time / elapsed 和回合控制，见[仿真外部协议 v5](sim_protocol.md)。
- 运行视野使用上面的纯数值几何规则，位置和朝向取运行状态。编辑器的显隐只控制显示，隐藏的角色和地形照常参与调度、占位与视线判断。Mask 目前没有运行语义；area 只用于进出检测（见下文「检测与规则」）。

**编辑器中的运行：**

- **开始前：** 提交当前表单，只应用当前地图的草稿，要求当前地图没有损坏、没有 error 诊断。其他地图的草稿、冲突诊断和修改标记保持原样，它们的错误不阻止当前地图运行。
- **运行输入：** 当前内存文档经 SceneExport.encode 得到的独立数据，包含未保存的修改。
- **运行期间：** Inspector 和树显示只读的初始值，Script 只读；拒绝编辑、历史操作、增删节点、网格与地图的变更。保存和导出仍写编辑文档，不保存运行状态。切换地图或关闭项目时先停止。结束时丢弃运行数据，恢复编辑画布；模型、历史和磁盘都不会因动作而改变。
- **节奏：** 没有待输入的角色时以每秒 4 tick 推进；等待输入时时间冻结。暂停冻结时间并禁用动作输入，「运行」继续，「结束」恢复编辑。
- **「运行」页签：** 显示精确的 tick（整数加约分后的分数）、状态、所选角色（未选时为当前待输入的角色）、阵营、Quota、携带物品、上个动作的结果和动作耗时；fps 再显示实时的 health，出局者显示原因、对方和出局的 tick。只有当前 directInput 角色的按钮可以提交。开始运行和有新的输入请求时，页签切到前台并选中待输入的角色，结束后恢复之前的页签。运行按钮和 Run 菜单使用同一组动作，运行输入没有快捷键。
- **有 formatInput 角色时：** 编辑器接入本机监控面板的仿真端口（端口在本机设置的「运行」分类中，默认 5577），「运行」页签显示接入状态和面板地址。外部 reset 重建初始世界，end / close 结束编辑器的运行；编辑器结束、切换地图或关闭项目时先发送 ended 再断开。链路断开时结束运行并说明原因，不重连。端口、连接和待回复的请求都不属于场景数据。完整规则见[协议 · 编辑器宿主](sim_protocol.md#编辑器宿主)。

**同格的标记：** 画布上同一格的角色、camera、物品和 jump 标记，按类型及同类型的文档顺序缩小，依次放在左上、右下、右上、左下，角色在最上层。超过四个时只画前三个和剩余数量（五个时为 +2）；只有一个时仍居中、尺寸不变。点击和高亮使用小图标自身的区域，同格的 jump S / E 可以分别拖动；没显示的对象仍可以从树里选择。编辑、运行和预览共用这个派生的布局，中心偏移、尺寸和数量不保存也不导出。

#### 检测与规则

| 检测源 | 检测范围 | 检测谁 | 分派的时机 |
| --- | --- | --- | --- |
| camera | 循环读取 detection_action 的绝对格子 | 敌方角色 | enemy_enter / enemy_exit |
| detection | cells | 敌方角色 | enemy_enter / enemy_exit |
| area | cells | 所有在场角色，不按阵营或 Layer / Mask 过滤 | area_enter / area_exit |

- 停留在范围内不重复触发。
- 三类检测源共用同一次更新：来源按文档顺序，角色按 action_priority 升序。初始化时也更新一次：开局就在范围内的记为进入，出局的记为离开。
- camera 被摧毁时移除这个检测源，不产生离开事件。
- 完整的时机、条件、动作与执行顺序见[规则与通道](#规则与通道)。

#### pick、destroy 与 jump

- pick 在脚下存在 can_be_picked=true 且未移除的 object 时可选，按文档顺序取第一个，耗时取动作行 quota。决策时锁定该物品的稳定 id；完成时仍存在，则从地图移除、将 id 记入角色携带列表，并立即分派 picked_up 时机。物品已被其他角色拾取或摧毁时失败，不改取脚下另一个物品。
- destroy 在按决策时朝向的面前一格有可摧毁目标时可选，不区分阵营。先按 camera、object、已加载 terrain 格子的类型顺序，再按同类型文档顺序取第一个 can_be_destroyed=true 的目标。决策时锁定对象 id、地形格坐标与目标的 destroy_quota_cost。完成时对象 / 格子仍在，则移除并分派 destroyed 时机；terrain 只移除该格，群中其他格子保留。目标已消失时失败，不重新选目标。未加载地形和 character 不参与目标选择。
- jump 在角色位于某个 jump 的 start（S）时可选，同一 S 有多个 jump 时取文档顺序第一个。决策时锁定该 jump 的 id、end（E）与 quota_cost，E 当时被占也不禁用。完成时按移动相同的占位规则判断 E；可通行则直接移入，朝向不变，否则失败。S 与 E 相同时不与角色自身冲突。

**动作的共同规则：**

- 以上动作在完成前不改变世界；失败也消耗全部锁定的耗时，并保留失败原因。
- 被拾取或摧毁的对象不再参与显示、交互、占位和检测。内部可以保留它的 id 和名称，用来说明已锁定目标的失败和携带的物品；这些 id 不会被重新使用。
- 各角色分别保存动作结果和相关的检测与事件记录；「上一个动作」单独保存，之后的 signal 或检测不会覆盖动作结果。
- destroy_quota_cost 和 jump.quota_cost 为 1–100 quota，默认 5 / 1，Inspector 标签为 QuotaCost。整数输入拒绝非法文本、小数和越界值，恢复原值并提示属性标签。

**运行时的显示与日志：**

- 运行画布按编辑器的显隐，显示所有未移除的 camera 的当前帧，与是否选中无关；已移除的对象和格子不显示。
- 打开的地形群用较淡的填充和绿色轮廓，与关闭状态区分。颜色、opacity、visible 仍只取自编辑文档，不进入运行输入。
- Output 按实际执行顺序记录检测和区域进出、规则执行、开门 / 关门及失败原因、拾取、摧毁、jump 和对外信号，带精确的 tick，例如 `[tick 1/5] 规则「警报」→「目标」：text=发现敌人`；整数与约分分数的格式与「运行」页签一致。

**规则动作 attack：**

- 追加到 fps 场景可用动作的末尾，不写入角色的 actions。角色 Inspector 的 Action 列表末尾用一行只读的条目显示共享的耗时和伤害，随 Map 设置、规则切换和撤销 / 重做同步；非 fps 场景隐藏这一行。
- 出局者不再行动、占格、提供视野，也不再出现在 seen / global 中；world.state 保留它的身份和最后的位置；它未完成的动作作废。
- 抓捕、同刻攻击、出局、检测退出、掉落和自动结束的完整结算规则见[地图交互规则](interaction_rules.md)。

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

**object：**

- 没有 requires 和 independent_occupy，不参与占位，可以与墙、camera 或其他 object 同格。
- 画布上的单格物品图标使用自身的颜色和不透明度；放置完成后才创建节点。
- can_be_picked=false 时运行中不能拾取；规则是否引用它不影响这个开关。
- custom_properties 的所有文本值原样导出，空列表表示没有自定义属性。

**area：** 属性为 name、visible、cells、opacity、color、collision_mask。

- 与 detection 相比没有 faction；name 默认 area，color 默认 [0.35, 0.8, 0.45]，其余默认 visible=true、cells=[]、opacity=0.5、collision_mask=0。
- 只有 name、cells、collision_mask 参与模拟。
- Visibility / Collision 分组和六种选区工具与 detection 相同；不参与占位。
- 角色的进出分派 area_enter / area_exit；缩小网格时在同一事务中裁剪 area.cells。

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

- detection 没有 Layer 和 IndependentOccupy，选区不参与占位；Mask 只携带数据，没有运行语义。
- faction 在 cells 之后，默认 blue，选项 red / blue，标签为红方 / 蓝方，sim=true。camera 的 faction 在 position 之后，定义与 detection 相同。
- Visibility 分组显示 visible、opacity、color；Collision 分组显示 Mask。

| jump 属性 | kind / 范围 | 默认值 | sim |
| --- | --- | --- | --- |
| name | string | jump | true |
| visible | bool | true | false |
| start | cell | [0, 0] | true |
| end | cell | [0, 0] | true |
| quota_cost | int，1–100，quota | 1 | true |

- jump 不含实体或碰撞属性；起点和终点可以同格，必须在当前网格内。
- 放置时，创建节点和设置两个端点合成一个事务；待创建状态和移动预览不保存。

**缩小网格：** terrain、area、detection 和 camera 各帧的格子被裁剪；character / object / camera 的位置或 jump 的端点会越界时，整次拒绝，诊断定位到 position / start / end。

**其他：**

- 删除对象时，通过事务检查未应用的草稿和引用；失败时不改变模型、历史或草稿。
- layer / mask 按完整的 32 位保存；第 N 层对应 2^(N-1)。

### 规则与通道

- 固定分类 rule 位于 semantic 与 signal 之间，标题为 Rule。rule 是保留 id，规则只能建在这个分类下，自动 id 为 rule_1、rule_2……（类型名本身是保留 id 时，通用编号从 _1 开始）。
- signal 分类下只提供 signalFormatOut（对外信号）。
- 规则和通道都没有 visible，也不在画布上绘制。

| 类型 | 属性（按顺序） | 默认值 / 范围 |
| --- | --- | --- |
| rule | name、max_runs、when、conditions、actions | rule、0、[]、[]、[]；全部 sim=true |
| signalFormatOut | name、fields | 名称默认 signalFormatOut；字段为 key_values，默认 []；两项 sim=true，数量不限 |

- max_runs 是 0–2147483647 的整数，0 表示不限，1 表示只执行一次；start / reset 时重新计数。
- when、conditions、actions 都是 0–100 行的 logic_rows，可以为空。when 为空的规则永不执行，Inspector 会提示，但可以保存。
- 每行的字段恰好是 type 加上该类别登记的参数；未知的类型、缺少或未知的字段、错误的参数都拒绝。
- 引用使用稳定 id。除了 eliminated.character 可以为空，其余引用都必填，且必须存在、类型符合。
- 三个列表的类别由 PropertySpec.category 与 schema.logic 决定。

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

**执行顺序：**

- 条件全部成立才执行；没有触发者时，上述条件都不成立。
- 每发生一次时机，按规则的文档顺序检查；同一条规则即使有多行时机匹配，也只执行一次。多个 every 行在同一 tick 到期，同样只执行一次。
- 先检查 max_runs 和条件，通过后计数加一，记录 rule 世界事件，再按 actions 的顺序执行。
- 目前动作不会触发新的时机，规则之间没有连锁。

| actions.type | 参数 | 效果 |
| --- | --- | --- |
| open | terrain → 已加载 terrain | 仅当前 IndependentOccupy=true 时打开；否则无变化、无事件 |
| close | terrain → 已加载 terrain | 仅关闭曾由规则打开且当前仍打开的地形；恢复占位前检查剩余 cells 上共享 Layer 的在场占位 character / camera，有冲突则保持打开，记录 success=false 和文档顺序第一个 by；成功记录 success=true。没有打开则无变化、无事件 |
| signal | target → signalFormatOut、payload | payload 恰为 fields；字段 key 序列与目标通道实例一致，记录 signal |

**通道字段：**

- signalFormatOut 的 fields 是有序的声明：每行的 key 是字段名，value 是新动作的默认值。它沿用 key_values 的全部限制：0–100 行；key 为 1–64 码位、不重复的单行文本，首尾没有空白；value 为 0–256 码位的单行文本。
- 规则的 payload 恰好是 {"fields": [...]}，key 序列必须与目标通道的 fields 完全相同（包括顺序），值由每个动作各自填写。
- 信号事件的 name 取通道名称，动作本身没有单独的信号名。

**字段的同步：**

- Inspector 中编辑通道字段时，在一个事务内同步所有引用它的动作：新增字段按位置补默认值，删除字段移除对应的值，改名和排序保留相应行已填的值；只改默认值不影响已有动作。
- 在 Script 中编辑时，必须同时提供一致的规则；没同步时整体拒绝，SIGNAL_FIELDS 定位到第一个缺少、多出、名称错误或顺序错误的 key（如 properties.actions[1].payload.fields[0].key），消息里带通道名称。
- 发送行的字段名固定，只能改值。切换发送目标时，同名字段保留值，其他字段取新通道的默认值并按新通道排序，整个操作一步撤销。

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

**运行时：**

- 运行只修改私有副本。terrain.open 表示当前打开的格子；成功关门后列表缩小，占位、视线、全局观测、行为树的地图知识和画布同时恢复。
- 日志顺序例如 pick → rule → open / signal，以及 eliminated → rule → 动作 → drop → 检测离开。
- 对外信号和完整的字段进入世界事件，不进入角色观测；字段顺序见[协议 v5](sim_protocol.md)。

**编辑：**

- 删除被规则行引用的目标会被拒绝，提示 `不能删除「X」：规则「Y」仍引用它。`，诊断定位到参数，例如 properties.actions[1].terrain；重命名不改变引用。
- 名称、max_runs 和三个列表都可以在 Inspector 中编辑，也可以在 Script 中编辑完整的规则。登记表生成参数与通道字段的菜单，引用支持「转到」；实体末尾的「规则」组提供反向引用和预填的模板。
- 行排序、从模板创建和快速新建通道都走事务，非法输入恢复原值；展开状态不保存。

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
	"version": 10,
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
				"risk_cost": 10.0,
				"response_time": 0,
				"time_limit": null,
				"strength": "medium",
				"rules": []
			}
		}
	]
}
```

- 清单外层的字段集合固定；场景条目含必填的 uid、name、nodes 和可选的 analysis，其他字段拒绝。
- uid 为小写的 UUID v4，在项目内唯一；scenes 的顺序就是地图顺序，nodes 的顺序决定对象顺序。
- current_scene 指向列出的某个 uid，空项目为空字符串。
- name 是损坏场景的显示名称，正常场景读取 Map.name。
- revision 是合法的非空目录名，不能是 `.` / `..`；各节点路径中的 revision 可以不同，以便复用未变的文件。

### 每张地图的分析设置

`analysis` 只保存分析输入，按示例顺序固定写出以下字段；对象存在时全部字段必填，不接受未知字段。

| 字段 | 类型、范围与默认值 |
| --- | --- |
| `intruder` | 字符串，默认空；保存稳定节点 ID，空值在分析时按现有规则选择唯一红方 |
| `start` / `goal` | `null` 或 `[x, y]`；坐标为有符号 32 位整数；默认 `null`，表示未显式指定（起点在分析时取角色位置） |
| `waypoints` | 格坐标数组，每项同上但不允许 `null`；默认 `[]` |
| `risk_cost` | 大于 0 且不超过 100000 的有限数值，可带小数，默认 10.0；每单位风险 −ln(1−PD) 折合的 tick |
| `response_time` | 0–1000000 的整数 tick，默认 0 |
| `time_limit` | `null`（自动）或 1–100000 的整数 tick，默认 `null`；自动计算出的值不保存 |
| `strength` | `low` / `medium` / `high`，默认 `medium` |
| `rules` | PD 规则数组，默认 `[]`；每项固定按 `node_type`、`target`、`type`、`pd` 顺序写出，前三项为字符串，`pd` 为 0–1 的有限数值 |

例如一条规则为 `{"node_type":"area","target":"node:area_1","type":"enter","pd":0.4}`。这里的 PD 规则属于编辑器分析设置，与场景中的逻辑规则分开。

**读取：**

- 没有 `analysis` 的 v10 清单照常打开，每张地图使用默认的空设置：不报警告、不标记修改，打开时不写盘；明确保存时为每张地图写出 `analysis`。清单版本为 **v10**，v9 项目按版本拒绝，不迁移。
- 读取先经过 StrictJson，JSON 语法错误是整个清单的错误。
- JSON 有效、但分析设置的字段、类型或范围非法时，只有该地图退回默认设置；Validation 用 `ANALYSIS_SETTINGS` 警告报告地图 uid、清单文件、行号和 `scenes[i].analysis...` 字段路径，不阻止其他地图和模型加载，也不会让项目自动变成已修改。下次明确保存时写出回退后的设置。
- 读取时不检查引用是否存在、规则是否适用或地图几何：已删除的目标、未知的规则标识、格子越界或被占据等，留到开始分析时再报诊断，规则行保留失效的引用。

**保存：**

- 只保存输入；搜索结果、预演缓存、任务进度、自动算出的时间上限、选中行和断点都不写入清单、节点文件或导出。
- 当前设置与上次保存的值不同时，标记该地图已修改，但不进入撤销历史；改回已保存的值会清除这部分修改标记。
- 重新读取、外部的干净重载和关闭后重开，都从磁盘恢复设置并丢弃结果与缓存；有未保存的设置时，阻止外部自动重载并报告冲突。
- 保存失败时保留旧清单和未保存的输入。

### 节点与原子保存

**路径：**

- nodes 的键是节点 id，路径严格匹配 scenes/<uid>/<revision>/<id>.simnode.json，节点文本中声明的 id 与键相同。
- 路径不允许是绝对路径，也不允许含反斜杠、冒号、空段、`.` / `..`、非法文件名、符号链接或中间文件。
- 资产由 Basemap.path 推导，没有单独的资产列表。

**保存：**

- 创建地图时导入底图的副本。保存时复用未变的节点，其余节点写新版本，最后原子替换清单。
- 只改分析设置时不写节点文件；规范化后的清单和输入都没变时，保存是空操作（revision 也不变），第二次保存的整个清单逐字节相同。
- 指纹覆盖清单的字节和所引用节点的内容，资产另按内容哈希校验。
- 保存失败时保留旧清单；旧版本、失败的暂存文件和未使用的资产都不会被自动删除。
- 损坏的场景保留整个场景的磁盘原文，用草稿叠加原文整体解码来修复；损坏的清单需要修复后重新读取。

## 场景导出（对外格式）

外部模拟器、分析脚本和编辑器内仿真都使用这个文件，不读取私有的节点文件。每个场景一个 `.simscene.json`，当前 format=sim-scene、version=整数 8。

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

**顶层字段：** 七个顶层字段都必需，顺序为 format、version、uid、name、grid、rule、nodes。

- rule 先写 type（none / capture / fps），再按登记顺序只写所选规则的设置，并去掉规则前缀：capture 为 catcher，fps 为 health / attack_quota / attack_damage；类型和范围与 Map 的设置相同。无规则时为 {"type":"none"}；所选规则的必需设置不能缺。
- 当前导出版本为 8；同一版本只新增字段时，读取方可以忽略未知字段。
- uid 是小写的 UUID v4；name 遵守 string 的名称规则。
- grid 是 Grid 中 sim=true 的属性，目前为 columns / rows / cell_m，类型与限制见[固定结构](#固定结构)。
- nodes 是对象数组，顺序与文档一致，不含固定节点或 Basemap；每项必需 id、type、parent、properties。
- 导出中没有纹理、文件路径、视图相机、visible、opacity 或 color。

**对象：**

- 每个对象的 type / parent 按对象表或 schema 校验；id 遵守稳定 id、保留字和不区分大小写唯一的规则；所有对象名称按原字符串唯一。
- properties 只包含 sim=true 且 requires 条件成立的登记属性，按[属性 kind](#通用-json-与属性-kind)和 schema 的范围校验；缺少的必要模拟属性不能当作默认值。

**各类型导出的属性：**

| 类型 | 导出的属性 |
| --- | --- |
| 所有对象 | 至少有 name |
| terrain | name、kind、cells；kind 非空时还必须有 collision_layer、collision_mask、independent_occupy、can_be_destroyed、destroy_quota_cost |
| detection | name、cells、faction、collision_mask |
| jump | name、start、end、quota_cost |
| camera | name、position、faction、collision_layer、collision_mask、independent_occupy、can_be_destroyed、destroy_quota_cost、detection_action |
| rule | name、max_runs、when、conditions、actions |
| signalFormatOut | name、fields |
| object | name、position、collision_layer、collision_mask、can_be_destroyed、destroy_quota_cost、can_be_picked、custom_properties |
| area | name、cells、collision_mask |
| behaviorTree | name、root；root 必须按[行为树格式](behavior_tree.md#树节点)校验节点结构、参数、节点数和深度限制 |

visible、opacity、color 始终不导出。隐藏的对象照常导出，不能用编辑器的显隐判断模拟对象是否存在。

**坐标：**

- 坐标 [x, y] 从 0 开始，x 向右对应列，y 向下对应行；每个格子满足 0 ≤ x < columns、0 ≤ y < rows。
- cell_m 是格子边长（米）；格子 (x, y) 覆盖以 (x × cell_m, y × cell_m) 为左上角的正方形。
- cells 不重复、最多 10000 项，按 y、x 排序；读取和校验不把数组下标当作身份。
- character.route 的每个点，以及 behaviorTree.root 中 target=cell 的每个 cell 参数，也必须在当前网格内；越界时拒绝，不裁剪也不替换。

**引用与占位：** 先建立所有 id → 对象的索引，再验证引用。

- node_ref 的空字符串一般合法；但 character.controller 为 behaviorTree 时 behavior 必须非空，否则报 REQUIRED_REFERENCE（properties.behavior）。behavior 的非空引用必须指向 behaviorTree。
- 规则行的引用按 schema.logic 参数的 required / targets / loaded 验证；signal 的 payload 恰好符合目标通道的 signal_payload，fields 的 key 序列与通道实例的 fields 完全一致。
- character 不超过 10 个，同类型的 unique 属性值唯一。
- 非空引用必须精确指向当前导出文件中存在、且 type 属于 targets 的对象。
- 最后检查占位：对已加载的 terrain、camera 和 character 中 independent_occupy=true 的对象，检查同一格子上 collision_layer 的位交集（只计 cells / position，不计检测帧）；不能因为隐藏或颜色而豁免。
- 检测、事件和交互按上文的运行规则执行；Mask 目前没有运行语义，area 参与规则的进出检测。

**兼容：** 同一版本新增的字段，读取方可以忽略；已认识的字段仍严格校验，不支持的版本明确拒绝。新增的类型需要读取方明确决定支持、跳过还是报不支持，不能当成另一种已知类型来解释。版本演进规则见[格式演进](#格式演进)。

仓库里的 [pysim](python_sim.md) 实现了完整的导出校验，并采用更严格的策略：不认识的版本、类型或字段一律拒绝，提示「pysim 需要更新」，以免漏掉模拟语义。它与 Godot 的导出、schema 和协议，由默认验证逐字节比较（对拍）。

### Schema 与工具

```sh
godot --headless --no-header --path /absolute/editor -s res://tools/dump_schema.gd > schema.json
godot --headless --no-header --path /absolute/editor -s res://tools/export_scene.gd -- /absolute/project
godot --headless --no-header --path /absolute/editor -s res://tools/export_scene.gd -- /absolute/project scene-uid /absolute/output.simscene.json
```

**命令行导出（export_scene）：**

- 项目目录和输出文件必须是绝对路径；相对路径报错，以免 Godot 的 --path 切换工作目录后误写到编辑器仓库里。
- 列出地图时逐行输出 uid、名称和 exportable / broken，用 tab 分隔。
- 可以按 uid 或唯一名称导出。名称重复、找不到场景、场景损坏、清单错误或写入失败时，打印原因并以非零码退出。warning 写到标准错误，不阻止正常场景的导出；成功时打印输出文件的绝对路径。
- --no-header 去掉引擎横幅；不能用 --quiet 代替，它会把脚本的输出也一起抑制。

**编辑器导出：** 菜单或 Mod+E 导出内存中的有效场景，包括尚未保存的修改；先提交字段、应用当前场景的草稿，草稿失败时不写文件。命令行只读磁盘上的项目。编辑器第一次导出时定位到项目的上一级目录，之后记住所选的目录。导出先写同目录的临时文件再重命名，失败时不替换旧文件，也不把项目标记为已保存。

**schema 的结构：** format 为 sim-schema，含 node_version=9、export_version=8、fixed_nodes 数组和 types 对象。

- fixed_nodes 给出固定节点的 id / type / parent。types 包含全部固定节点类型和对象类型：固定类型的 parent 为空字符串，对象类型的 parent 是它唯一的分类。
- 每个类型的 properties 是有序数组，每项含 name、kind、default（JSON 编码后的值）、sim，以及有值时才出现的 min、max、exclusive_min、options、targets、requires、unique、rule。
  - rule 标出规则专属的设置（公共属性省略）。
  - unique=true 表示同类型的节点之间该属性值唯一，目前只有 character.action_priority；读取和 Script 都不会自动交换或修正。
  - int 的 min / max 是整数；exclusive_min 缺省为 false；即使没有 min / max，也仍受 kind 本身规则的约束。
  - requires 是同一节点的属性名，所指属性非空时本属性才启用和导出。
  - default 是新建节点时的默认值。导出的是完整的模拟数据，读取方不能用 default 补齐损坏的导出；加载 terrain 种类时还会用预设值覆盖。
- 有数量上限的类型另给出 max_count（character 为 10）。
- 信号目标类型给出 signal_payload 的有序字段数组，描述结构与 properties 相同。signalFormatOut 的描述是一个 name=fields、kind=key_values、default=[]、keys_from=fields 的字段；keys_from 指向目标通道实例的同名属性，读取方必须比较 payload 中对应数组的 key 序列与该属性，不能只验证类型。signal 动作的 target 参数自动收集这些类型，目前为 [signalFormatOut]。
- schema.logic 按 when / conditions / actions 列出 type、label、parameters；logic_rows 属性另含 category，参数中的引用含 required / loaded。

**用 schema 校验：** 校验 grid 时取 types.Grid 中 sim=true 的属性；校验对象时取对应类型中 sim=true 的属性，再按 requires 过滤。schema 不是通用的 JSON Schema，不含 kind 本身的规则和全部跨节点约束；读取方需要同时实现本文的 kind 范围、名称和 id 唯一、保留字、引用、格子边界与重复，以及占位规则。Basemap、visible 等非模拟属性会出现在 schema 中，但不出现在导出文件里。

## 格式演进

**新增属性：** 不增加节点版本。

- 读取磁盘文件时，缺少的属性取登记的默认值，每项生成一条 PROPERTY_DEFAULTED warning（含节点、字段、文件和行），文档标记为已修改；保存补齐后 warning 消失。
- 正常的 Script 草稿缺少属性时报 MISSING_PROPERTY；未知属性始终报 UNKNOWN_PROPERTY。
- 新增类型不影响同版本已有的节点。

**不兼容变更：** 当前处于开发阶段，没有必须保留的项目或导出文件。

- 不兼容变更包括改名、删除、改变含义、收紧范围、改变 parent、新增固定节点。这时增加对应的节点 / 项目 / 导出版本，旧版本明确拒绝，旧项目重建；不写迁移或兼容代码，也不保留过时格式的测试。
- 结构变化会让旧清单失效时，同时增加项目版本：项目管理页在进入项目之前就显示「仅支持 sim-project 格式版本 10」，不会把旧项目打开成一组损坏的场景。
- v8 及其他旧版本的节点文本报 VERSION。当前只支持 sim-node 9、sim-project 10、sim-scene 8。

**导出版本：** 独立于节点版本。只新增字段或属性时版本不变，外部读取方忽略未知字段；不兼容的变化增加导出版本，并拒绝旧版本。schema 中的两个版本号标明它描述的是哪一版节点和导出格式。

编辑器不会自动删除旧项目；单独运行的开发预览使用 `user://workspace_preview_v10`。

## 诊断与事务

**应用草稿：** StrictJson 提供从字段路径到行号的映射，NodeCodec 生成节点并调用 SceneRules；EditorContext 在 SceneTransaction 的候选副本上应用全部草稿，成功时形成一步撤销，失败时不修改有效模型。损坏的场景则把全部原文和草稿合在一起解码。

**Diagnostic** 只有 severity、code、message、scene_uid、node_id、file、line、field 这些字段：

- line 从 1 开始，field 形如 properties.cells[3]。
- 名称重复、引用和占位错误可以分别定位到受影响的每个节点。
- message 面向用户，code 是供程序使用的稳定标识。
- warning 不阻止保存；清空 Output 的活动日志不影响当前的诊断。

**验证：** `./tools/verify.sh strict_json scene_model node_codec project_storage editor_state scene_export`；涉及真实的编辑器流程时，再加上 scene_documents、document_edgecases、scene_export_ui 等相应的 UI 套件。
