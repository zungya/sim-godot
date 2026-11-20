# 行为树与巡逻路线格式

[文档导航](README.md) · [场景格式](scene_format.md) · [协议 v5](sim_protocol.md)

当前已实现格式、校验、观测等级、协议、六个模板及可复现的行为树执行。behaviorTree 角色在编辑器、编辑器外部协议与命令行中均由内核自动决策。Inspector 提供树形编辑器与路线点列表，画布提供「路线」工具；运行时显示进行中的节点路径、记忆和路线，编辑入口只读。Script 仍可编辑完整数据。

固定分类 behavior 是 map 下 signal 之后的 LogicLayer。behaviorTree 只允许 parent=behavior，无 visible；属性按 name（默认 behaviorTree）、root（默认巡逻守卫）排列，两者均导出。角色 behavior 引用树，多个角色可共用；controller=behaviorTree 时引用必须非空，否则 REQUIRED_REFERENCE 定位 properties.behavior。其他控制方式保留并导出引用，被引用的树不能删除。

## 树节点

每个节点恰含 type、下表参数；组合 / 装饰节点还必须含 children 数组。装饰节点允许 0–1 个子节点，组合允许空数组；叶子不允许 children。最多 200 个节点、根计第 1 层且最多 16 层。规范顺序为 type、表中参数、children，目标为 cell 时 cell 紧跟 target。未知类型 / 字段、缺字段、非法参数均拒绝，不补参数默认值或静默替换。

| type | 类别 | 参数（按顺序） |
| --- | --- | --- |
| selector | 组合 | children |
| sequence | 组合 | children |
| invert | 装饰 | children |
| force_success | 装饰 | children |
| timeout | 装饰 | ticks、children |
| cooldown | 装饰 | ticks、children |
| see_enemy | 条件 | max_distance |
| has_memory | 条件 | key |
| at | 条件 | target，只有 target=cell 时才有 cell |
| carrying | 条件 | 无 |
| move_to | 动作 | target，只有 target=cell 时才有 cell |
| patrol | 动作 | 无 |
| wander | 动作 | 无 |
| chase | 动作 | 无 |
| flee | 动作 | 无 |
| wait | 动作 | ticks |
| act | 动作 | action |
| forget | 动作 | key |

ticks 严格为 1–10000 的整数；max_distance 为 0–10000 的整数（0 表示不限）。key 仅允许 last_enemy。target 为 cell、home、last_enemy；cell 恰为两个非负整数，必须在当前网格内。action 为 up、down、left、right、wait、pick、destroy、jump 或规则动作 attack 之一；树可以共用，格式不要求每个引用者的可用动作里都有该动作，执行阶段将按角色的可用动作判定。

参数错误定位完整路径，例如 properties.root.children[1].children[0].ticks；节点文本保留准确行号。网格缩小导致任意树中 cell 越界时拒绝整个事务，模型与历史不变。树的所有节点字典与 children 数组在提交后冻结；编码 / 解码与第二次保存保持规范字节稳定。

## 角色属性

character 的 observation_level 位于 awareness_range 后，默认 local，vision 组标签「观测」。紧接其后的 faction_sharing 标签为「阵营共享感知」，默认关闭。controller 只有 directInput、formatInput、behaviorTree；之后依次为 behavior、route、route_mode、wander_area、wander_inertia。behavior 属 controller 组，标签「行为树」，targets 只允许 behaviorTree，模拟属性始终导出。

route 为 0–100 个点的有序数组，每项恰含 cell、wait，例如：

```json
[{"cell": [3, 4], "wait": 2}, {"cell": [8, 4], "wait": 0}]
```

cell 为两个整数且必须在网格内，wait 为 0–10000 的整数 tick。参数缺失、未知字段、小数 / 越界都拒绝，定位 properties.route[i].cell / .wait；缩小网格不裁剪路线，任一点越界拒绝整次操作。数组与每行字典冻结；规范键顺序为 cell、wait，点顺序保留。route_mode 为 loop（循环，默认）或 pingpong（往返），两项均在 patrol 组，标签「路线」「路线模式」，均导出。

patrol 组另有「游走区域」`wander_area` 和「游走惯性」`wander_inertia`。
区域引用 area 节点，默认空。惯性是 0–100 的整数百分比，默认 0，建议 50–80。
导出各自省略默认值，节点文本保存两项。

三个观测等级对 formatInput 与行为树一致：local 使用自身每次视野；map 再允许使用开局地图、排除其他全部角色（敌我都排除）；global 每次增加完整 global 投影。独立开启 faction_sharing 后，观测还包含当前的同阵营共享感知。hello.scene 始终完整，供奖励等集中式计算；策略须按角色权限使用。具体字段和阻挡语义见[协议 v5](sim_protocol.md#角色观测)。

## 编辑与运行查看

选中 behaviorTree 后，Inspector 的树形列表显示所有节点的中文名称和参数摘要。选中某节点可添加子节点（菜单分组合、装饰、条件、动作）、套一层父节点、删除整棵子树或调整同级顺序；根不能删除。更换组合 / 装饰类型保留子节点，装饰最多容纳一个子节点；有子节点时不能换成叶子，拒绝操作不会删除已有数据。更换类型的参数使用新类型默认值：max_distance=0、key=last_enemy、target=home、timeout / cooldown ticks=10、wait ticks=1、act action=wait。target 选指定格子时显示 x / y，初始为 (0, 0)。这些默认值只用于界面创建节点，文本解析仍要求参数齐全。

选中角色，用工具栏「路线」点击格子在末尾添加点（停留 0 tick），拖动已有编号点修改坐标，Esc 取消整个手势。Inspector 列出坐标与停留 tick，可修改、删除、上移 / 下移或清空。路线点重合时拖动最上方显示的编号，其他重合点可在列表中修改。每个完成的树或路线操作都是一次事务、一个撤销步骤；非法整数、数量 / 深度超限或格子越界会报告诊断、恢复显示，模型和历史不变。

画布为选中且可见的角色绘制编号点和连线；循环模式连回起点，往返模式只连相邻点。角色或其父层隐藏时不绘制路线，路线工具禁用。切入 Script 会取消画布手势，隐藏画布不响应编辑输入。运行期间继续绘制选中角色的路线，树形列表可选节点查看但参数、模板和结构操作均只读，路线列表也只读。

运行中选中行为树角色，「运行」页签显示行为树名称、进行中的中文节点路径（如「选择 › 顺序 › 追击」）和记忆（如 last_enemy = (14, 7)）；没有进行中节点或记忆时显示「无」。切换选择时显示对应角色自己的状态，结束运行恢复编辑。运行信息是内核快照，不进入场景、历史、保存或导出。

## 执行与复位

fps 的 act(attack) 使用与界面 / 协议相同的可用性与锁定目标；其他规则中 attack 不在可用动作列表，act 失败并可转入后续分支。capture 可直接组合 chase / flee；出局角色停止评估，其他角色的 last_enemy 记忆保留。规则见[地图交互规则](interaction_rules.md)。

每个角色在自己的每次行动机会评估一次树：整数时刻先切 camera 帧并检测、执行 every 规则，再按 Priority 完成全部到期动作并检测，最后在请求阶段评估所有到期角色。各行为树先读取同一个已结算世界，再提交意图；不因其他角色先提交而看到不同状态。动作仍使用角色的 Action / Quota、锁定目标和完成规则。树只能读取该角色的当前观测、自己的静态属性、获准使用的初始地图和自己的运行状态，不读取其他内核状态。行为树事件游标与外部协议游标独立，observe 不改变行为树或任何游标。

节点返回成功、失败或进行中。叶子返回进行中当且仅当选出了本次动作，之后本次评估立即结束，整棵树最多一条进行中的根到叶路径。根结束但没有动作时，从根立即再评估一次，沿用本次行动机会开始时得到的感知、地图知识和记忆（见下节）；仍没有动作则选 wait。只有 wander 需要读取角色的随机流。tick 参数以场景 tick 计，乘 60 后与观测 time 比较；只在行动机会评估，已提交动作仍按原耗时完成。

| type | 执行规则 |
| --- | --- |
| selector | 每次从第一个子节点开始；失败继续，成功 / 进行中立即返回；空列表或全部失败时失败 |
| sequence | 从进行中的子节点继续，未进行中时从第一个开始；成功继续，失败复位并失败，进行中立即返回；空列表或全部成功时成功 |
| invert | 交换成功 / 失败，保留进行中 |
| force_success | 子节点失败视为成功，保留进行中 |
| timeout | 从子节点首次进行中开始计时；评估时已持续 ticks 个 tick 或更久，中断子节点并失败 |
| cooldown | 子节点成功后 ticks 个 tick 内直接失败，否则执行子节点；子节点进行中不开始冷却 |
| see_enemy | 有感知到的敌人与自己的曼哈顿距离不超过 max_distance 时成功，0 表示不限 |
| has_memory | 记忆中存在 key 时成功 |
| at | 位于目标格时成功；目标记忆为空时失败 |
| carrying | 至少携带一个物品时成功 |
| move_to | 已在目标格时成功；否则走最短路径的一步，进行中；没有路径或目标记忆为空时失败 |
| patrol | 按角色路线选一步移动或 wait，进行中；空路线或一次扫描内没有选出动作时失败，见下节 |
| wander | 在指定区域内选择移动或等待，进行中。未指定区域时失败，见下节 |
| chase | 在感知到的敌人中选可达路径最短的，平局按观测顺序，走一步并进行中；没有敌人或都不可达时失败；与敌人同格时选 wait |
| flee | 在可走的相邻格与原地中选到最近敌人的地形路径距离最大的，进行中；没有敌人时失败；不可达视为无穷大，平局按 up、down、left、right、原地 |
| wait | 首次记下截止时刻，未到则选 wait 并进行中；到期成功，不选动作 |
| act | Action 栏中存在且当前可用则选 action，进行中；否则失败。下次继续评估该节点时，按自己的上个动作结果返回成功 / 失败，不再选动作 |
| forget | 立即删除 key 记忆，成功，不选动作 |

所有装饰节点无子节点时都失败。正在进行的节点被更高优先级分支抢先或被限时打断时，它及其正在进行的后代复位：sequence 进度归零，wait / timeout 计时作废，act 放弃等待的结果，patrol 放弃本点停留。节点结束时也复位这些临时状态。复位保留巡逻点索引 / 往返方向、冷却截止和角色记忆；回合 reset 重建全部状态。多个角色共用树文本，但不共用这些状态；每个 patrol / cooldown 节点也各持自己的持久状态。

## 感知、记忆与寻路

local / map 的常规感知来自 seen，global 使用 global 内的完整投影。敌人是阵营不同的角色，常规感知中的 camera 作为占位者参与避障。开启共享后，`see_enemy`、`chase`、`flee` 和 `last_enemy` 记忆还使用 `faction.characters` 中报告的敌人。合并按角色 id 去重，保留常规感知的顺序，再加入仅共享可见的敌人。global 已包含所有在场敌人。

每次行动机会开始时，先确定感知到的角色和 camera、更新地图知识，再把最近敌人的位置记入 last_enemy，按曼哈顿距离、平局按上述观测顺序。这一步每次行动机会只做一次，根结束后的再评估不重复，所以第一遍中被 forget 清除的记忆在再评估时仍为空。敌人消失后保留记忆，只有 forget 清除。home 是自己的初始位置；last_enemy 是记忆位置，cell 是树中的固定目标格。

地图知识按观察者的占位位交集计算是否挡住自己：local 开局全部未知，map 开局知道全部已加载地形，global 每次行动机会从初始地形加 global.terrain 的 destroyed / 当前 open 变化重建真实阻挡，成功关门后重新视为阻挡。local / map 每次行动机会用 visible_cells 更新：该格有任一 blocked=true 地形则阻挡，否则可通行，视野外保持旧知识。未知格与已知空地在寻路时都视为可通行；其他角色不进入初始地图知识。

寻路只走网格内、Action 栏中存在的四向移动，不使用 jump，按步数最短而非 quota 耗时；最短路径的第一步平局按 up、down、left、right。障碍为已知阻挡地形和本次感知到的 blocked=true 角色 / camera，目标格本身除外。没有路径时去掉角色 / camera 再找一次，仍无路径则失败。向占用的目标格移动会按内核规则失败并转向，下次根据新观测重新规划；chase 相邻敌人时也采用这条规则。

flee 的相邻候选必须在网格内、方向在 Action 栏内且不是上述障碍；原地始终参加候选，选原地即 wait。候选到敌人的路径距离只按地形计算，仍使用自己的可用方向和目标格例外；对所有敌人取最近距离，再在候选间取最大值。

## 巡逻

每个 patrol 节点开局 index=0、direction=1。当前目标为 route[index]，loop 到末尾回 0，pingpong 在两端反向；单点路线索引保持 0。

1. 已在当前点：若 wait>0 且尚未停留，记下截止时刻；未到则选 wait。到期或 wait=0 时前进到下一点，并在本次评估继续处理。
2. 不在当前点：有路径则走一步并进行中；没有路径就跳过该点，前进到下一点。
3. 一次评估最多按第 1、2 条处理 N 次（N 为路线点数），每次处理当时的 route[index]。往返模式的索引序列是 0、1、…、N−1、N−2、…、1、0、1、…，所以一次评估可能重复处理端点附近的点，而处理不到其他点。处理中到达过某点而仍没选出动作则 wait，例如单点驻守；否则失败，即使本次没处理到的点可达，甚至自己就站在那样的点上。例如 3 个点的往返路线从 index=1、direction=1 开始，依次处理点 1、2、1，三次都不可达就失败，即使点 0 可达。index 与 direction 保留处理结束时的值，下一次评估（包括根结束后的再评估）从那里继续。

被中断后保留当时的索引和方向，重新开始停留。空路线失败；等待、移动和巡逻状态只在运行内存中，不写项目、导出或历史。

## 随机游走与种子

wander 使用角色自己的地形知识和本次看到的阻挡角色及摄像头。区域外走向最近的可达区域格，复用四向 BFS，按 up、down、left、right 扩展节点以打破平局。该搜索也避开被挡的目标格。区域为空或不可达时等待。返回区域的移动不取随机数。

区域内只考虑 Action 栏已有的四向移动，保留目标格在区域内且已知可走的候选，顺序为 up、down、left、right。已有地形知识和感知的占位用于排除阻挡。视野外未知格沿用现有寻路规则。

- 无候选时等待，取 0 个随机数。
- 若上一个已结算动作的方向仍在候选中，先取一个随机数对 100 取模。余数小于惯性百分比时采用原方向。即使惯性为 0 或 100，也取这一项。
- 没有采用原方向时，取下一个随机数按候选数取模，选择对应位置。单候选也取一项。

每次取数使用一个 SplitMix64 输出字的高 32 位。两种内核都用整数按模 2⁶⁴ 运算和逻辑右移。回合开始时用 `(seed << 32) | action_priority`（seed × 2³² + 行动优先级）初始化各个行为树角色的私有状态。seed 与行动优先级分别占高、低 32 位，合法取值范围内每个组合的初始状态都不同，避免了相加时两组值互相抵消引起的碰撞。start / reset 可指定 seed，省略时使用新回合号。编辑器本地运行从回合 1 开始。随机流只在该角色的行为树评估中按上述规则推进，复位回合时重建，观察查询不消耗随机数。观测和事件均不暴露随机流。

## 模板

模板由 core/scene/BehaviorTemplates 提供独立容器；Inspector 顶部模板菜单用一个撤销步骤替换整棵树。默认新建采用「巡逻守卫」。

巡逻：

```json
{"type": "patrol"}
```

巡逻守卫：

```json
{"type": "selector", "children": [
  {"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 0}, {"type": "chase"}]},
  {"type": "sequence", "children": [{"type": "has_memory", "key": "last_enemy"}, {"type": "move_to", "target": "last_enemy"}, {"type": "forget", "key": "last_enemy"}]},
  {"type": "patrol"}
]}
```

定点守卫采用同样前两个分支，最后分支为：

```json
{"type": "sequence", "children": [{"type": "move_to", "target": "home"}, {"type": "wait", "ticks": 1}]}
```

逃跑者：

```json
{"type": "selector", "children": [
  {"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 0}, {"type": "flee"}]},
  {"type": "patrol"}
]}
```

格式版本为 sim-node 9、sim-project 9、sim-scene 8，协议为 sim-protocol 5。旧版本明确拒绝，不迁移；当前版本缺少登记属性的磁盘补默认值规则仍适用，正常 Script 草稿缺属性仍拒绝。

游走：

```json
{"type": "wander"}
```

游走守卫沿用巡逻守卫的追击和记忆分支，最后一支使用 wander。追击结束后可先走回游走区域。
