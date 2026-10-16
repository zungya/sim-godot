# 行为树与巡逻路线格式

[文档导航](README.md) · [场景格式](scene_format.md) · [协议 v2](sim_protocol.md)

当前完成阶段 1：格式、校验、观测等级、协议与四个模板。行为树执行和专用树形 / 路线编辑器由后续阶段实现；本阶段 behaviorTree 角色原地 wait，编辑器 Output 与 CLI stderr 各提示一次。root、route 在 Inspector 显示只读摘要，可在 Script 中编辑。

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
| chase | 动作 | 无 |
| flee | 动作 | 无 |
| wait | 动作 | ticks |
| act | 动作 | action |
| forget | 动作 | key |

ticks 严格为 1–10000 的整数；max_distance 为 0–10000 的整数（0 表示不限）。key 仅允许 last_enemy。target 为 cell、home、last_enemy；cell 恰为两个非负整数，必须在当前网格内。action 为 up、down、left、right、wait、pick、destroy、jump 之一；树可以共用，格式不要求每个引用者的 Action 栏都有该动作，执行阶段将按角色的可用动作判定。

参数错误定位完整路径，例如 properties.root.children[1].children[0].ticks；节点文本保留准确行号。网格缩小导致任意树中 cell 越界时拒绝整个事务，模型与历史不变。树的所有节点字典与 children 数组在提交后冻结；编码 / 解码与第二次保存保持规范字节稳定。

## 角色属性

character 的 observation_level 位于 awareness_range 后，默认 local，vision 组标签「观测」。controller 只有 directInput、formatInput、behaviorTree；之后依次为 behavior、route、route_mode。behavior 属 controller 组，标签「行为树」，targets 只允许 behaviorTree，模拟属性始终导出。

route 为 0–100 个点的有序数组，每项恰含 cell、wait，例如：

```json
[{"cell": [3, 4], "wait": 2}, {"cell": [8, 4], "wait": 0}]
```

cell 为两个整数且必须在网格内，wait 为 0–10000 的整数 tick。参数缺失、未知字段、小数 / 越界都拒绝，定位 properties.route[i].cell / .wait；缩小网格不裁剪路线，任一点越界拒绝整次操作。数组与每行字典冻结；规范键顺序为 cell、wait，点顺序保留。route_mode 为 loop（循环，默认）或 pingpong（往返），两项均在 patrol 组，标签「路线」「路线模式」，均导出。

三个观测等级对 formatInput 与行为树一致：local 只有自身每次视野；map 再允许使用开局地图、排除其他全部角色（敌我都排除）；global 每次增加完整 global 投影。hello.scene 始终完整，供奖励等集中式计算；策略须按角色权限使用。具体观测字段和阻挡语义见[协议 v2](sim_protocol.md)。

## 模板

模板由 core/scene/BehaviorTemplates 提供独立容器，模板替换菜单留待阶段 3。默认新建采用「巡逻守卫」。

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

格式版本为 sim-node 7、sim-project 7、sim-scene 6，协议为 sim-protocol 2。旧版本明确拒绝，不迁移；当前版本缺少登记属性的磁盘补默认值规则仍适用，正常 Script 草稿缺属性仍拒绝。执行、寻路、记忆与中断规则在阶段 2 交付时补全。
