# 行为树与巡逻路线

[文档导航](README.md) · [场景格式](scene_format.md) · [协议 v5](sim_protocol.md)

这份文档定义行为树和巡逻路线的数据格式与执行规则，写给要编写或检查行为树、在其他程序里复现仿真、或修改内核的人。编辑器里的操作步骤见[使用说明](instruction/usage.zh.md#45-行为树与巡逻路线)。

Controller 为 behaviorTree 的角色由仿真内核自动决策，在编辑器、经面板的外部控制和命令行运行中都是如此。编辑器的 Inspector 提供树形编辑器和路线点列表，画布提供「路线」工具；运行时显示进行中的节点路径、记忆和路线，编辑入口变为只读。Script 可以编辑完整数据。

**树节点在场景中的位置：** 固定分类 behavior 是 map 下位于 signal 之后的 LogicLayer。

- behaviorTree 只允许 parent=behavior，没有 visible。属性依次为 name（默认 behaviorTree）和 root（默认「Patrol guard」模板），两者都导出。
- 角色的 behavior 属性引用一棵树，多个角色可以共用。controller=behaviorTree 时引用必须非空，否则报 REQUIRED_REFERENCE，定位到 properties.behavior。其他控制方式也保留并导出这个引用。
- 被引用的树不能删除。

## 树节点

**结构：** 每个节点恰好包含 type 和下表列出的参数；组合和装饰节点还必须有 children 数组。

- 装饰节点允许 0–1 个子节点，组合节点允许空数组，叶子节点不允许有 children。
- 整棵树最多 200 个节点；根算第 1 层，最多 16 层。
- 规范的键顺序为 type、表中参数、children；目标为 cell 时，cell 紧跟在 target 之后。
- 未知类型或字段、缺少字段、非法参数一律拒绝，不补参数默认值，也不静默替换。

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
| chase | 动作 | 无 |
| flee | 动作 | 无 |
| wait | 动作 | ticks |
| act | 动作 | action |
| forget | 动作 | key |

**参数取值：**

| 参数 | 取值 |
| --- | --- |
| ticks | 1–10000 的整数 |
| max_distance | 0–10000 的整数，0 表示不限 |
| key | 只能是 last_enemy |
| target | cell、home 或 last_enemy |
| cell | 恰好两个非负整数，必须在当前网格内 |
| action | up、down、left、right、wait、pick、destroy、jump，或规则动作 attack |

树可以被多个角色共用，所以格式不要求每个引用者的可用动作里都有 act 指定的动作；执行时按各角色自己的可用动作判断。

**校验与冻结：**

- 参数错误定位到完整路径，例如 properties.root.children[1].children[0].ticks；节点文本保留准确的行号。
- 缩小网格导致任意一棵树里的 cell 越界时，整个事务被拒绝，模型与历史不变。
- 提交后，树的所有节点字典和 children 数组都被冻结；编码、解码和第二次保存的字节保持不变。

## 角色属性

**观测与控制：**

- character 的 observation_level 位于 awareness_range 之后，默认 local，属于 vision 组，标签为「Observation」。
- controller 只有 directInput、formatInput、behaviorTree 三种取值，之后依次是 behavior、route、route_mode。
- behavior 属于 controller 组，标签为「Behavior tree」，targets 只允许 behaviorTree；它是模拟属性，始终导出。

**巡逻路线 route：** 0–100 个点的有序数组，每项恰好包含 cell 和 wait，例如：

```json
[{"cell": [3, 4], "wait": 2}, {"cell": [8, 4], "wait": 0}]
```

- cell 为两个整数，必须在网格内；wait 为 0–10000 的整数 tick。
- 缺少参数、未知字段、小数或越界都会被拒绝，定位到 properties.route[i].cell / .wait。
- 缩小网格不裁剪路线：任何一个点越界都拒绝整次操作。
- 数组和每行字典都被冻结；规范的键顺序为 cell、wait，点的顺序保持不变。
- route_mode 为 loop（循环，默认）或 pingpong（往返）。route 和 route_mode 都在 patrol 组，标签为「Route」「Route mode」，都导出。

**观测等级：** formatInput 角色和行为树遵守同一套规则。

| 等级 | 可用的信息 |
| --- | --- |
| local | 只有自己每次的视野 |
| map | 另外可以使用开局地图，但排除其他所有角色（敌我都排除） |
| global | 每次另外得到完整的 global 投影 |

hello.scene 始终是完整的，供奖励等集中式计算使用；策略必须按角色的权限使用信息。具体的观测字段和阻挡含义见[协议 v5](sim_protocol.md)。

## 编辑与运行查看

**编辑树：** 选中 behaviorTree 后，Inspector 的树形列表显示所有节点的固定英文名称和参数摘要。选中一个节点后可以：

- 添加子节点（菜单分为 Composites、Decorators、Conditions、Actions 四组）、套一层父节点、删除整棵子树，或调整同级的顺序；根节点不能删除。
- 更换类型：组合 / 装饰之间更换时保留子节点，装饰最多容纳一个子节点；有子节点时不能换成叶子，被拒绝的操作不会删除已有数据。
- 新类型的参数取以下默认值：max_distance=0、key=last_enemy、target=home、timeout / cooldown 的 ticks=10、wait 的 ticks=1、act 的 action=wait。target 选指定格子时显示 x / y，初始为 (0, 0)。这些默认值只用于在界面上创建节点，文本解析仍要求参数齐全。

**编辑路线：** 选中角色，用工具栏的「路线」点击格子，在末尾添加点（停留 0 tick）；拖动已有的编号点修改坐标，按 Esc 取消整个手势。

- Inspector 列出每个点的坐标和停留 tick，可以修改、删除、上移、下移或清空。
- 路线点重合时，拖动的是最上方显示的编号，其他重合的点可以在列表里修改。

每个完成的树或路线操作都是一个事务、一步撤销。非法的整数、数量或深度超限、格子越界会报告诊断并恢复显示，模型和历史不变。

**画布显示：**

- 为选中且可见的角色绘制编号点和连线；循环模式连回起点，往返模式只连相邻的点。
- 角色或其父层隐藏时不绘制路线，路线工具禁用。
- 切入 Script 会取消画布手势，隐藏的画布不响应编辑输入。

**运行中：**

- 继续绘制选中角色的路线。树形列表可以选节点查看，但参数、模板和结构操作都是只读的；路线列表也只读。
- 选中行为树角色时，「运行」页签显示行为树名称、进行中的英文节点路径（如「Selector › Sequence › Chase」）和记忆（如 last_enemy = (14, 7)）；没有进行中的节点或记忆时显示「无」。切换选择时显示对应角色自己的状态，结束运行后恢复编辑。
- 运行信息是内核的快照，不进入场景、历史、保存或导出。

## 执行与复位

**与交互规则的关系：** fps 中 act(attack) 使用与界面和协议相同的可用性判断和锁定目标；其他规则下 attack 不在可用动作里，act 失败，可以转入后续分支。capture 可以直接组合 chase / flee。出局的角色停止评估，其他角色记忆的 last_enemy 保留。规则见[地图交互规则](interaction_rules.md)。

**什么时候评估：** 每个角色在自己的每次行动机会评估一次树。

- 每个整数时刻先切换 camera 帧并检测、执行 every 规则，再按 Priority 完成全部到期的动作并检测，最后在请求阶段评估所有到期的角色。
- 各行为树先读取同一个已结算的世界，再提交意图，不会因为别的角色先提交而看到不同的状态。
- 动作仍使用角色的 Action / Quota、锁定目标和完成规则。
- 树只能读取该角色当前的观测、自己的静态属性、获准使用的初始地图和自己的运行状态，不读其他内核状态。
- 行为树的事件游标与外部协议的游标相互独立；observe 不改变行为树或任何游标。

**一次评估的过程：** 节点返回成功、失败或进行中。

- 叶子返回「进行中」当且仅当它选出了本次的动作，之后本次评估立即结束；整棵树最多有一条进行中的「根到叶」路径。
- 根结束了却没有选出动作时，从根立即再评估一次，沿用本次行动机会开始时得到的感知、地图知识和记忆（见下节）；仍没有动作则选 wait。
- 没有随机选择。
- tick 参数以场景 tick 计，乘 60 后与观测的 time 比较；只在行动机会时评估，已提交的动作仍按原耗时完成。

| type | 执行规则 |
| --- | --- |
| selector | 每次从第一个子节点开始；失败则继续，成功或进行中立即返回；空列表或全部失败时失败 |
| sequence | 从进行中的子节点继续，没有进行中的则从第一个开始；成功则继续，失败则复位并失败，进行中立即返回；空列表或全部成功时成功 |
| invert | 交换成功和失败，保留进行中 |
| force_success | 子节点失败视为成功，保留进行中 |
| timeout | 从子节点第一次进行中开始计时；评估时已持续 ticks 个 tick 或更久，就中断子节点并失败 |
| cooldown | 子节点成功后的 ticks 个 tick 内直接失败，否则执行子节点；子节点进行中时不开始冷却 |
| see_enemy | 有感知到的敌人与自己的曼哈顿距离不超过 max_distance 时成功；0 表示不限 |
| has_memory | 记忆中有 key 时成功 |
| at | 位于目标格时成功；目标记忆为空时失败 |
| carrying | 至少携带一个物品时成功 |
| move_to | 已在目标格时成功；否则沿最短路径走一步，进行中；没有路径或目标记忆为空时失败 |
| patrol | 按角色路线选一步移动或 wait，进行中；空路线，或一次扫描内没有选出动作时失败，见「巡逻」一节 |
| chase | 在感知到的敌人中选可达路径最短的一个（平局按观测顺序），走一步，进行中；没有敌人或都不可达时失败；与敌人同格时选 wait |
| flee | 在可走的相邻格与原地中，选到最近敌人的地形路径距离最大的一个，进行中；没有敌人时失败；不可达视为无穷大，平局按 up、down、left、right、原地 |
| wait | 第一次记下截止时刻，没到就选 wait 并进行中；到期则成功，不选动作 |
| act | Action 栏中有该动作且当前可用时选它，进行中；否则失败。下次继续评估这个节点时，按自己上一个动作的结果返回成功或失败，不再选动作 |
| forget | 立即删除记忆中的 key，成功，不选动作 |

**复位：**

- 所有装饰节点在没有子节点时都失败。
- 进行中的节点被更高优先级的分支抢先，或被限时打断时，它和它进行中的后代都复位：sequence 的进度归零，wait / timeout 的计时作废，act 放弃等待的结果，patrol 放弃当前点的停留。节点结束时也复位这些临时状态。
- 复位保留巡逻点的索引和往返方向、冷却截止时刻和角色记忆；回合 reset 重建全部状态。
- 多个角色共用树的文本，但不共用这些状态；每个 patrol / cooldown 节点也各自持有自己的持久状态。

## 感知、记忆与寻路

**感知：**

- local / map 只感知 seen 中的角色和 camera；global 使用 global 中的完整投影。
- 敌人只指阵营不同的角色；camera 作为感知到的占位者参与避障。

**记忆：**

- 每次行动机会开始时，先确定感知到的角色和 camera，并更新地图知识；如果有敌人，把最近的敌人位置记入 last_enemy（按曼哈顿距离，平局按观测顺序）。
- 这一步每次行动机会只做一次，根结束后的再评估不会重复。所以第一遍被 forget 清除的记忆，在再评估时仍是空的。
- 敌人消失后记忆保留，只有 forget 能清除。
- home 是自己的初始位置；last_enemy 是记忆中的位置；cell 是树里写定的目标格。

**地图知识：** 按观察者的占位位交集判断地形是否挡住自己。

| 等级 | 开局时 | 每次行动机会 |
| --- | --- | --- |
| local | 全部未知 | 用 visible_cells 更新：该格有任一 blocked=true 的地形则阻挡，否则可通行；视野外保持旧知识 |
| map | 知道全部已加载的地形 | 同 local |
| global | — | 从初始地形加上 global.terrain 的 destroyed / 当前 open 变化，重建真实的阻挡；成功关门后重新视为阻挡 |

寻路时，未知格和已知的空地都视为可通行。其他角色不进入初始的地图知识。

**寻路：**

- 只走网格内、Action 栏里有的四向移动，不使用 jump；按步数最短，而不是按 quota 耗时；最短路径的第一步平局时按 up、down、left、right 的顺序选。
- 障碍为已知会阻挡的地形，以及本次感知到的 blocked=true 的角色和 camera，目标格本身除外。没有路径时去掉角色和 camera 再找一次，仍没有路径就失败。
- 向被占用的目标格移动会按内核规则失败并转向，下次根据新的观测重新规划；chase 追到相邻的敌人时也是这样。

**flee 的候选：**

- 相邻候选格必须在网格内、方向在 Action 栏里，且不是上述障碍；原地始终是候选，选原地就是 wait。
- 候选格到敌人的路径距离只按地形计算，仍使用自己的可用方向和目标格例外；先对所有敌人取最近距离，再在候选之间取最大值。

## 巡逻

每个 patrol 节点开局时 index=0、direction=1。当前目标是 route[index]：loop 到末尾回到 0，pingpong 在两端反向；只有一个点时索引保持 0。

1. **已在当前点：** 若 wait>0 且还没停留，记下截止时刻，没到就选 wait。到期或 wait=0 时前进到下一个点，并在本次评估中继续处理。
2. **不在当前点：** 有路径就走一步，进行中；没有路径就跳过这个点，前进到下一个点。
3. **扫描上限：** 一次评估最多按第 1、2 条处理 N 次（N 为路线点数），每次处理当时的 route[index]。
   - 往返模式的索引序列是 0、1、…、N−1、N−2、…、1、0、1、…，所以一次评估可能重复处理端点附近的点，而处理不到其他点。
   - 处理过程中到达过某个点、却仍没选出动作时，选 wait（例如单点驻守）；否则失败——即使本次没处理到的点可达，甚至自己就站在那样的点上。例如 3 个点的往返路线从 index=1、direction=1 开始，依次处理点 1、2、1，三次都不可达就失败，即使点 0 可达。
   - index 和 direction 保留处理结束时的值，下一次评估（包括根结束后的再评估）从那里继续。

被中断后保留当时的索引和方向，重新开始停留。空路线失败。等待、移动和巡逻的状态只在运行内存中，不写入项目、导出或历史。

## 模板

模板由 core/scene/BehaviorTemplates 提供，每次都返回独立的容器；Inspector 顶部的模板菜单用一步撤销替换整棵树。新建的树默认使用「Patrol guard」。

Patrol：

```json
{"type": "patrol"}
```

Patrol guard：

```json
{"type": "selector", "children": [
  {"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 0}, {"type": "chase"}]},
  {"type": "sequence", "children": [{"type": "has_memory", "key": "last_enemy"}, {"type": "move_to", "target": "last_enemy"}, {"type": "forget", "key": "last_enemy"}]},
  {"type": "patrol"}
]}
```

Stationary guard 的前两个分支与 Patrol guard 相同，最后一个分支为：

```json
{"type": "sequence", "children": [{"type": "move_to", "target": "home"}, {"type": "wait", "ticks": 1}]}
```

Fleeing actor：

```json
{"type": "selector", "children": [
  {"type": "sequence", "children": [{"type": "see_enemy", "max_distance": 0}, {"type": "flee"}]},
  {"type": "patrol"}
]}
```

## 版本

格式版本为 sim-node 9、sim-project 10、sim-scene 8，协议为 sim-protocol 5。旧版本明确拒绝，不迁移。当前版本的磁盘文件缺少登记属性时补默认值；正常的 Script 草稿缺少属性仍拒绝。
