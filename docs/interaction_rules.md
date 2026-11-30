# 地图交互规则

[文档导航](README.md) · [场景格式](scene_format.md) · [协议 v5](sim_protocol.md) · [行为树](behavior_tree.md)

每张地图选择一种交互规则：无（none，默认）、追逃碰撞抓捕（capture）或 fps。规则属于内核，与角色使用 directInput、formatInput 或行为树独立；同一场景的角色共用规则设置。规则模块来自仓库的可信登记表，不加载用户脚本。无规则时保留原有占位、移动、事件和行为树语义，角色之间不产生对抗。

## 设置、保存与导出

选中地图根节点，在 Inspector 的「交互规则」选择规则。只有所选规则的专属分组可见，切换时其他规则设置保留在节点文本中，切回恢复；导出只带所选规则设置。五项都为模拟属性，顺序固定如下：

| Map 属性 | 类型与范围 | 默认值 | 分组 / 标签 | 所属规则 |
| --- | --- | --- | --- | --- |
| interaction_rule | enum none / capture / fps | none | 交互规则 / 交互规则 | 公共 |
| capture_catcher | enum red / blue | red | 追逃 / 捕方（红方 / 蓝方） | capture |
| fps_health | int 1–100 | 4 | fps / health | fps |
| fps_attack_quota | int 1–100 | 1 | fps / attack 耗时（quota） | fps |
| fps_attack_damage | int 1–100 | 1 | fps / attack 伤害（health） | fps |

整数使用严格文本输入，小数、布尔值、缺失的 Script 属性或范围外值拒绝；失败恢复显示，模型与历史不变。节点为 v9、项目为 v10：当前磁盘 Map 缺少新属性时按登记默认值补齐，每项报 PROPERTY_DEFAULTED，场景视为已修改。Script 草稿必须包含全部属性。

sim-scene 为 v8，在 grid 后、nodes 前包含 rule，字段先 type，再按上表的设置顺序去掉规则前缀：

```json
{"type": "none"}
{"type": "capture", "catcher": "red"}
{"type": "fps", "health": 4, "attack_quota": 1, "attack_damage": 1}
```

rule 是公共信息，所有观测等级的策略都可以使用，与网格和自身静态属性同级；它通过 hello.scene 提供，无须每次观测重复。hello.scene 里的其他角色信息仍受策略的观测等级约定限制。

## 动作与结算顺序

角色的可用动作先是自身 actions 中的标准动作（up、down、left、right、wait、pick、destroy、jump，按登记顺序），再追加规则动作。fps 追加 attack；none、capture 不增加动作。角色 actions 数据始终只保存标准动作，共用 attack 不写入每个角色。协议、运行按钮、observation.actions 和行为树 act 使用同一份可用动作列表。

动作名仍是字符串，提交只锁定意图、目标和耗时，不立即改变世界。每 tick 60 单位，角色 Quota 为每 tick 1–5 次机会，耗时为 `动作 quota × 60 / 角色 Quota`，可产生分数 tick。每个时刻按如下顺序执行：

1. 整数时刻切全部 camera 帧并更新检测，再执行 every 规则。
2. 按角色 Priority 逐个完成到期动作；记录动作结果并执行原有交互触发。移动类动作随后判定 capture；attack 在动作结算时扣 health。每个动作后照常更新检测。
3. fps 按 Priority 统一移除 health 为 0 的角色，记录出局及掉落；全部移除后更新检测。
4. 如果所有原始 formatInput 角色都已出局，在该时刻结束回合；否则请求全部到期的在场角色。同刻的自动决策都读取同一份已结算世界，之后再统一提交。

Priority 决定动作结算和 fps 出局顺序；涉及最近目标、同格多个目标的平局时，使用初始节点文档顺序，与 Priority 区分。reset 重新建立全部规则状态、健康值、存在状态、行为树状态和游标。

## 追逃碰撞抓捕（capture）

阵营等于 catcher 的是捕方，另一阵营是逃方。每次方向移动或 jump 结算后判定，成功、被挡住或越界的动作都进入此判定：

- 方向移动的目标格为结算前位置加方向；jump 为决策时锁定的终点。目标格越出网格时不判定。
- 移动者为捕方：目标格里每个仍在场的逃方按文档顺序依次被抓，by 为移动者。
- 移动者为逃方：目标格有在场捕方时，移动者被抓，by 为其中文档顺序最前者。

碰撞按阵营和目标格判定，不依赖 IndependentOccupy 或 Layer；即使移动被地形、角色或 camera 挡住，仍可能抓到目标格中的逃方。同阵营不抓。只在移动结算时判定：开局重合、原地等待、拾取或攻击都不触发抓捕。

被抓立即出局并掉落物品，随后立即更新检测；同一时刻排在后面的动作会看到它已不在场，其尚未完成的动作不再结算。capture 不增加观测字段；策略由 rule.catcher 与角色 faction 判断双方身份。现有巡逻守卫的 chase 会沿寻路走向敌人，碰到逃方即可抓捕；逃方可用 flee。

## fps

所有角色开局 health 相同，取 rule.health。每个角色自动拥有 attack，独立于其 actions 中有哪些标准动作。

- **可用性**：决策时 visible_cells 中至少有一个在场敌方角色。只按真实视野判断，global 等级并不允许攻击视野外敌人。同阵营、墙后或已出局角色不算目标；不可用时仍报告 cost=attack_quota、enabled=false、reason=no_target。
- **目标**：在决策时锁定视野内曼哈顿距离最近的敌人；等距按文档顺序，也就是 seen.characters 的顺序。没有目标参数或指定目标接口。
- **完成**：目标仍在场时直接扣 attack_damage，health 最低为 0，动作成功；不重新检查距离、视野、遮挡或命中。目标已在更早时刻出局时动作失败，reason=target_missing，附 target。世界 action 事件无论成功失败都带 target，格式沿用 destroy。
- **同刻攻击**：health 降为 0 后，直到该时刻全部动作结算完仍在场，占格、可见且自己的到期动作照常完成。后面的攻击仍可成功打中它，health 保持 0；第一次把它降至 0 的攻击者记录为 by。
- **统一出局**：所有动作结束后按 Priority 移除 health=0 的角色，cause=health；随后统一更新检测。因而同刻互相攻击可以同时出局，结算顺序不会让后一方丢失攻击。

仅 fps 观测增加 health：self 在 quota 后，seen.characters 在 facing 后，global.characters 在 carried 后；world.state.characters 在 carried 后增加 health。health 是运行数据，不保存到节点或项目。不同角色不能单独配置 health、耗时或伤害。

## 出局、检测与物品掉落

出局角色 exists=false，仍保留稳定 id、最后位置、朝向与最后完成动作，供世界状态和已锁定动作引用；但不再占格、看见或被看见，不再请求动作，待完成动作作废且不产生完成事件。编辑器画布不再绘制它的标记、视野和路线。其他角色的 last_enemy 记忆保留原值，之后仍由各自行为树逻辑使用或 forget。

每次出局的世界事件顺序是：

```json
{"time": 60, "kind": "eliminated", "actor": "character_2", "by": "character", "cause": "capture"}
{"time": 60, "kind": "drop", "actor": "character_2", "source": "object"}
```

cause 为 capture 或 health。先 eliminated，执行匹配的出局规则及动作，再按原拾取顺序逐个 drop。物品重新在场，position 改为出局角色最后所在格，角色 carried 清空；物品其他属性、稳定 id 与规则引用保持不变。掉落物品不新增占位，仍可被拾取或摧毁；再次拾取照常分派 picked_up 时机。

检测把已出局角色视作离开全部 camera / detection 范围，产生原有 exit 与对应触发链。capture 的每次出局在掉落后立即检测；fps 的同刻全部出局和掉落之后统一检测。角色观测 events 始终只含自己的 action、enter、exit，不加入 eliminated、drop 或其他规则事件；完整规则事件进入 world.events 和 Output。

world.state.characters 的顺序为 id、exists、position、facing、carried，fps 再带 health。已出局角色保留在该列表，但从 seen.characters、global.characters、后续 request.agents 消失。出局者自己也没有视野；查询已出局角色的 observe 返回 eliminated 错误，附 character（回合状态限制仍适用）。

## 自动结束与外部程序

场景中原来有 formatInput 角色，且它们全部出局时，等最后一次出局的整个时刻结算完毕后发送：

```json
{"type": "ended", "episode": 1, "time": 60, "reason": "eliminated", "world": {"events": []}}
```

world 紧随 reason，events 包含自上一次 request 之后全部世界事件，start 指定 world_state=true 时再附 state。不会先生成终局的空 request，也不会漏掉同刻后面的动作、出局、掉落或检测事件。其他阵营的存活、是否还有 directInput / 行为树角色不影响这一条件。没有 formatInput 角色的编辑器运行不自动结束；不额外判断胜负或计算奖励。

命令行 ended 后保持连接，和手动 end 一样只接受 reset 或 close。编辑器发送 ended 后结束运行并断开，先把最后时刻的日志送到 Output，再恢复初始编辑数据。暂停、断线和手动 end / reset 沿用[协议](sim_protocol.md)规则。Python 示例支持自然出局结束、reset 和 close。

## 当前编辑器界面

fps 场景中，角色 Inspector 的 Action 栏末尾显示只读 attack 行，耗时和伤害直接读取 Map 的 fps 设置；修改设置、切换规则、撤销 / 重做后，已打开的角色 Inspector 立即同步。共享动作不进入角色 actions，也不提供单独添加、删除或编辑入口；提示在地图的 fps 设置中修改，非 fps 场景隐藏该行。

「运行」页签优先显示所选角色；未选中角色时显示当前待输入角色。fps 的 health 随攻击更新，出局后仍显示 0；所有规则的出局者都显示「已出局」、抓捕或击倒原因、造成出局的角色名称及精确 tick。出局者没有动作按钮，其他非当前输入角色的按钮禁用；选回当前 directInput 角色后提交动作。Output 记录攻击 / 抓捕 / 出局，画布隐藏出局角色，外部角色全部出局时自动结束。重新运行或外部 reset 重建初始 health 和在场状态。运行不会修改文档、撤销历史、草稿或磁盘，停止后恢复编辑初始值。

出局的规则时机在 eliminated 之后、掉落之前，actor_carries 仍可读取携带物；随后按物品顺序掉落，capture 立即检测、fps 同刻全部出局后统一检测，区域离开也遵守这一顺序。规则格式见[规则与通道](scene_format.md#规则与通道)。
