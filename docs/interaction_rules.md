# 地图交互规则

[文档导航](README.md) · [场景格式](scene_format.md) · [协议 v5](sim_protocol.md) · [行为树](behavior_tree.md)

这份文档定义地图级的交互规则——追逃抓捕和 fps 攻击——在数据格式、结算顺序、出局和外部协议上的全部细节，写给编写外部程序、在其他程序里复现仿真或修改内核的人。编辑器里的操作见[使用说明](instruction/usage.zh.md#46-地图交互规则)。

每张地图选一种交互规则：None（none，默认）、Collision capture（capture）或 fps。

- 规则属于仿真内核，与角色用 directInput、formatInput 还是行为树控制无关；同一场景的所有角色共用规则设置。
- 规则模块来自仓库里的可信登记表，不加载用户脚本。
- 选「None」时只有基本的占位、移动、事件和行为树，角色之间没有对抗。

## 设置、保存与导出

选中地图根节点，在 Inspector 的「Interaction rule」里选择。

- 只显示所选规则的专属分组。切换规则时，其他规则的设置仍保留在节点文本里，切回来就恢复；导出只带所选规则的设置。
- 下表五项都是模拟属性，顺序固定：

| Map 属性 | 类型与范围 | 默认值 | 分组 / 标签 | 所属规则 |
| --- | --- | --- | --- | --- |
| interaction_rule | enum none / capture / fps | none | Interaction rule / Interaction rule | 公共 |
| capture_catcher | enum red / blue | red | capture / Catcher（Red / Blue） | capture |
| fps_health | int 1–100 | 4 | fps / health | fps |
| fps_attack_quota | int 1–100 | 1 | fps / attack cost (quota) | fps |
| fps_attack_damage | int 1–100 | 1 | fps / attack damage (health) | fps |

**输入与版本：**

- 整数使用严格的文本输入：小数、布尔值、Script 中缺少的属性或超出范围的值都被拒绝；失败时恢复显示，模型与历史不变。
- 节点为 v9、项目为 v10。当前版本的磁盘文件中 Map 缺少这些属性时，按登记的默认值补齐，每项报 PROPERTY_DEFAULTED，场景视为已修改。Script 草稿必须包含全部属性。

**导出：** sim-scene v8 在 grid 之后、nodes 之前包含 rule。字段先是 type，再按上表的顺序列出所选规则的设置，去掉规则前缀：

```json
{"type": "none"}
{"type": "capture", "catcher": "red"}
{"type": "fps", "health": 4, "attack_quota": 1, "attack_damage": 1}
```

rule 是公共信息，所有观测等级的策略都可以使用，地位与网格和自身的静态属性相同；它通过 hello.scene 提供，不在每次观测里重复。hello.scene 中关于其他角色的信息，仍受策略的观测等级限制。

## 动作与结算顺序

**可用动作：** 先是角色自身 actions 中的标准动作（up、down、left、right、wait、pick、destroy、jump，按登记顺序），再追加规则动作。

- fps 追加 attack；none 和 capture 不增加动作。
- 角色的 actions 数据只保存标准动作，共用的 attack 不写进每个角色。
- 协议、运行页签的按钮、observation.actions 和行为树的 act 使用同一份可用动作列表。

**耗时：** 动作名是字符串。提交只锁定意图、目标和耗时，不立即改变世界。每 tick 分 60 个单位，角色的 Quota 是每 tick 1–5 次机会，耗时为 `动作 quota × 60 / 角色 Quota`，可能是分数 tick。

**每个时刻按以下顺序执行：**

1. 整数时刻切换全部 camera 帧并更新检测，再执行 every 规则。
2. 按角色的 Priority 逐个完成到期的动作：记录动作结果，并照常触发交互。移动类动作完成后判定 capture；attack 在动作结算时扣 health。每个动作之后照常更新检测。
3. fps 按 Priority 统一移除 health 为 0 的角色，记录出局和掉落；全部移除后更新检测。
4. 如果所有原来的 formatInput 角色都已出局，在这一时刻结束回合；否则请求全部到期且在场的角色。同一时刻的自动决策都读取同一份已结算的世界，之后再统一提交。

**平局：** Priority 决定动作结算和 fps 出局的顺序；选最近目标、同格有多个目标的平局，用的是初始节点的文档顺序，与 Priority 无关。

reset 重新建立全部规则状态、health、存在状态、行为树状态和游标。

## 追逃碰撞抓捕（capture）

阵营等于 catcher 的是捕方，另一阵营是逃方。每次方向移动或 jump 结算后判定，无论动作成功、被挡住还是越界：

- **目标格：** 方向移动为结算前的位置加上方向；jump 为决策时锁定的终点。目标格越出网格时不判定。
- **移动者是捕方：** 目标格里每个仍在场的逃方，按文档顺序依次被抓，by 为移动者。
- **移动者是逃方：** 目标格里有在场的捕方时，移动者被抓，by 为其中文档顺序最前的一个。

**判定范围：**

- 碰撞按阵营和目标格判定，不看 IndependentOccupy 或 Layer；即使移动被地形、角色或 camera 挡住，仍可能抓到目标格里的逃方。
- 同阵营之间不抓。
- 只在移动结算时判定：开局就重合、原地等待、拾取或攻击都不会触发抓捕。

**被抓之后：** 立即出局并掉落物品，随后立即更新检测；同一时刻排在后面的动作会看到它已不在场，它尚未完成的动作不再结算。

capture 不增加观测字段，策略由 rule.catcher 和角色的 faction 判断双方身份。巡逻守卫模板里的 chase 会沿寻路走向敌人，碰到逃方即可抓捕；逃方可以用 flee。

## fps

所有角色开局的 health 相同，取 rule.health。每个角色自动拥有 attack，与它 actions 中有哪些标准动作无关。

- **可用性：** 决策时 visible_cells 中至少有一个在场的敌方角色。只按真实视野判断，global 等级也不能攻击视野外的敌人。同阵营、墙后或已出局的角色不算目标。不可用时仍报告 cost=attack_quota、enabled=false、reason=no_target。
- **目标：** 决策时锁定视野内曼哈顿距离最近的敌人；距离相等按文档顺序，也就是 seen.characters 的顺序。不能用参数或接口指定目标。
- **完成：** 目标仍在场时直接扣 attack_damage，health 最低为 0，动作成功；不重新检查距离、视野、遮挡，也没有命中判定。目标已在更早的时刻出局时动作失败，reason=target_missing，附带 target。世界中的 action 事件无论成功失败都带 target，格式与 destroy 相同。
- **同刻攻击：** health 降到 0 的角色，直到该时刻全部动作结算完之前仍在场：照常占格、可见，自己到期的动作也照常完成。之后的攻击仍可以打中它，health 保持 0；第一个把它降到 0 的攻击者记为 by。
- **统一出局：** 所有动作结束后，按 Priority 移除 health=0 的角色，cause=health，随后统一更新检测。所以同一时刻互相攻击的两个角色可以同时出局，结算的先后不会让后一方丢掉攻击。

**观测中的 health**（仅 fps）：

| 位置 | 加在哪个字段之后 |
| --- | --- |
| self | quota |
| seen.characters | facing |
| global.characters | carried |
| world.state.characters | carried |

health 是运行数据，不保存到节点或项目。不能给不同的角色单独设置 health、耗时或伤害。

## 出局、检测与物品掉落

**出局的角色：** exists=false。

- 仍保留稳定的 id、最后的位置、朝向和最后完成的动作，供世界状态和已锁定的动作引用。
- 不再占格、看见或被看见，不再被请求动作；待完成的动作作废，不产生完成事件。
- 编辑器的画布不再绘制它的标记、视野和路线。
- 其他角色记忆中的 last_enemy 保持原值，之后仍由各自的行为树使用或 forget。

**事件顺序：** 每次出局的世界事件如下：

```json
{"time": 60, "kind": "eliminated", "actor": "character_2", "by": "character", "cause": "capture"}
{"time": 60, "kind": "drop", "actor": "character_2", "source": "object"}
```

1. 先记 eliminated，cause 为 capture 或 health。
2. 执行匹配的出局规则及其动作。出局时机在 eliminated 之后、掉落之前，所以 actor_carries 仍能读到携带物。规则格式见[规则与通道](scene_format.md#规则与通道)。
3. 按当初拾取的顺序逐个 drop：物品重新在场，position 改为出局角色最后所在的格，角色的 carried 清空；物品的其他属性、稳定 id 和规则引用不变。掉落的物品不新增占位，仍可以被拾取或摧毁；再次拾取照常触发 picked_up 时机。

**检测：** 已出局的角色视为离开全部 camera / detection / area 范围，产生普通的离开事件和对应的规则触发。capture 的每次出局在掉落后立即检测；fps 在同一时刻全部出局和掉落之后统一检测。

**观测与状态：**

- 角色观测的 events 始终只含自己的 action、enter、exit，不含 eliminated、drop 或其他规则事件；完整的规则事件进入 world.events 和 Output。
- world.state.characters 的字段顺序为 id、exists、position、facing、carried，fps 再加 health。已出局的角色仍在这个列表里，但从 seen.characters、global.characters 和之后的 request.agents 中消失。
- 出局者自己也没有视野。对已出局角色调用 observe 返回 eliminated 错误，附带 character（回合状态的限制照常适用）。

## 自动结束与外部程序

场景原来有 formatInput 角色、且它们全部出局时，等最后一次出局所在的整个时刻结算完，再发送：

```json
{"type": "ended", "episode": 1, "time": 60, "reason": "eliminated", "world": {"events": []}}
```

- world 紧跟在 reason 之后；events 包含自上一次 request 之后的全部世界事件，start 指定 world_state=true 时再附 state。
- 不会先生成一个终局的空 request，也不会漏掉同一时刻后面的动作、出局、掉落或检测事件。
- 其他阵营是否存活、是否还有 directInput 或行为树角色，都不影响这个条件。
- 没有 formatInput 角色的编辑器运行不会自动结束。仿真不判断胜负，也不计算奖励。

**结束之后：**

- 命令行发出 ended 后保持连接，和手动 end 一样只接受 reset 或 close。
- 编辑器发出 ended 后结束运行并断开：先把最后时刻的日志送到 Output，再恢复初始的编辑数据。
- 暂停、断线以及手动 end / reset 的规则见[协议](sim_protocol.md)。仓库的 Python 示例客户端支持自然出局结束、reset 和 close。

## 编辑器界面

**共享的 attack 行：** fps 场景中，角色 Inspector 的 Action 列表末尾显示一行只读的 attack，耗时和伤害直接读取 Map 的 fps 设置；修改设置、切换规则或撤销 / 重做后，已打开的角色 Inspector 立即同步。

- 共享动作不进入角色的 actions，也没有单独添加、删除或编辑的入口；提示到地图的 fps 设置里修改。
- 非 fps 场景隐藏这一行。

**「运行」页签：**

- 优先显示所选角色；没有选中角色时，显示当前待输入的角色。
- fps 的 health 随攻击更新，出局后仍显示 0。所有规则下的出局者都显示英文的抓捕或击倒原因、造成出局的角色名称和精确的 tick。
- 出局者没有动作按钮；其他不是当前输入角色的按钮禁用，选回当前的 directInput 角色后才能提交动作。
- Output 记录攻击、抓捕和出局；画布隐藏出局的角色；外部角色全部出局时自动结束。
- 重新运行或外部 reset 会重建初始的 health 和在场状态。运行不会修改文档、撤销历史、草稿或磁盘，停止后恢复编辑时的初始值。
