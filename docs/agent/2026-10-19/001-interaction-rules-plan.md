# interaction-rules：交互规则插件（追逃碰撞抓捕与 fps）

- 任务 ID：interaction-rules
- 日期：2026-10-19（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（用户 2026-10-19 确认全部范围，含 D1–D12、默认处理 P1–P13 和两个阶段）
- 依据：用户 2026-10-19 对话中的需求与答复，逐条记录在「需求与决策」；[behavior-tree 计划](../2026-10-16/013-behavior-tree-plan.md)的 D1（内核、交互规则、控制方式三层，每个场景选一种规则）与「不做」中交互规则另立任务的约定
- Git 基线：e7ef67293e799bbb62619500969d0ce19de60704
- 下一接手者：用户向 Codex 下达阶段 1 执行指令后由 Codex 执行

## 需求与决策

### 用户已确认

| ID | 决策 |
| --- | --- |
| D1 | 交互规则做成内核的规则插件：按登记表接入，不加载用户脚本；只在固定位置介入，即增加动作、动作结算后的判定、观测与世界状态字段、世界事件和地图上的规则设置。每个场景选一种规则，只显示和导出所选规则的设置。以后增加规则只加一个模块，内核和已有规则不动 |
| D2 | 先做两类：追逃碰撞抓捕、fps。默认为「无」，即角色之间不对抗（现有行为） |
| D3 | 追逃：规则设置选哪个阵营是捕方（红方或蓝方），另一阵营是逃方。碰撞即抓到，不分谁撞谁。碰撞指一次移动（含 jump）结算时，目标格里有对方，不论这次移动是否被挡住 |
| D4 | 出局（逃方被抓、health 降到 0）时立即从地图移除，不留作障碍：不再行动、不占格、不被看到，并产生出局事件；它还没完成的动作作废。fps 的出局时机见 D7 |
| D5 | 所有 formatInput 角色都出局时，回合自动结束；其余情况由外部程序根据事件自己决定 end / reset |
| D6 | fps 的 attack 在决策时锁定视野内最近的敌人（曼哈顿距离，相同时按观测顺序），动作格式不变 |
| D7 | 同一时刻完成的攻击都生效；health 降到 0 的角色在这一时刻全部结算完后才出局 |
| D8 | health 是 fps 规则的一项设置，所有角色开局相同，默认 4。fps 场景中所有角色自动拥有 attack：默认消耗 1 quota、造成 1 点 health 伤害；决策时视野内有敌人才可用；完成时直接扣目标的 health，不判定是否打中；目标已出局则失败。attack 同时显示在每个角色的 Action 栏和 fps 设置下，两处同步 |
| D9 | fps 场景的观测中，自己和看到的角色都带 health；世界状态带 health 和是否在场；世界事件新增攻击结果与出局。协议升为 v3 |
| D10 | 行为树的 act 可以选 attack；追逃直接用现有的 chase / flee |
| D11 | 编辑器运行时，画布隐藏出局角色，「运行」页签显示 health，Output 记录攻击、抓捕和出局 |
| D12 | 出局角色携带的物品掉落在它出局时所在的单元格 |

### 默认处理（随计划一并确认）

| ID | 处理 |
| --- | --- |
| P1 | 分两个阶段、逐阶段验收。阶段 1：格式、规则内核、协议 v3、行为树、命令行，以及编辑器运行所需的最少界面（attack 按钮、隐藏出局角色、Output 记录、自动结束）。阶段 2：编辑界面，即 Action 栏同步显示 attack、「运行」页签的 health 与出局状态 |
| P2 | 规则设置是地图根节点（id map，类型 Map）的属性，不新增固定节点，所以节点 / 项目版本不变；现有 v7 文件缺少新属性时，按现有规则补默认值并报 PROPERTY_DEFAULTED。属性见「格式变化」 |
| P3 | 规则专属的设置标明所属规则。没选中的规则，其设置仍保存在节点文本中（切回时恢复原值），但 Inspector 隐藏所在分组，导出省略 |
| P4 | 导出在 grid 之后增加顶层 rule 对象，只含所选规则的设置。只增字段，sim-scene 仍为 6；协议的 hello.scene 随之带上 rule |
| P5 | 地图上的规则设置是公共信息，所有观测等级的策略都可以使用，与网格大小、自身静态属性同级 |
| P6 | Action 栏中的 attack 行只读：耗时和伤害随 fps 设置同步显示，并提示在地图的 fps 设置中修改；所有角色共用一个 attack 定义。角色的 actions 数据不保存 attack，Action 栏仍只能添加原有八种动作 |
| P7 | 出局的附带影响：出局角色视为离开所有检测范围，按现有检测规则产生 exit 和对应触发；world.state 保留它最后的位置和朝向，carried 因掉落而为空；行为树记忆中的 last_enemy 不受影响。掉落的规则见「规则规格」 |
| P8 | 自动结束：最后一个 formatInput 角色出局的那一时刻结算完毕后，服务端发 ended，reason 为 eliminated，并在 reason 后附 world（自上次 request 以来的世界事件，start 要求时再附 state），供外部程序计算终局奖励。之后与 end 相同，只接受 reset 或 close。编辑器宿主同样发送，然后结束运行并断开；编辑器中没有 formatInput 角色时不自动结束 |
| P9 | observe 查询已出局的角色时返回 error，code 为 eliminated，附 character |
| P10 | 范围：health、attack 耗时、attack 伤害都是 1–100 的整数；捕方为 red / blue，默认 red |
| P11 | 规则模块集中在 core：一个登记表提供每个规则的 id、显示名、地图设置（PropertySpec）和运行行为。NodeTypes 从登记表取得 Map 的规则属性，SceneExport 按登记表输出 rule 对象，Simulation 按导出的 rule 创建规则实例。新增规则只加一个模块并登记，不改内核主流程 |
| P12 | 除 D5 外不做自动胜负判定，也不计算奖励；协议动作仍是动作名字符串；角色观测的 events 仍只有自己的 action、enter、exit |
| P13 | 协议升为 v3 后，测试、文档示例和 Python 示例客户端一律改用 v3，删除只为证明 v2 的断言，不保留兼容分支 |

## 格式变化（阶段 1）

### Map 属性

在 Map 现有的 name、visible 之后依次增加：

| 属性 | kind / 范围 | 默认值 | 分组 / 标签 | 所属规则 |
| --- | --- | --- | --- | --- |
| interaction_rule | enum none / capture / fps | none | 交互规则 / 交互规则（无 / 追逃碰撞抓捕 / fps） | — |
| capture_catcher | enum red / blue | red | 追逃 / 捕方（红方 / 蓝方） | capture |
| fps_health | int 1–100 | 4 | fps / health | fps |
| fps_attack_quota | int 1–100 | 1 | fps / attack 耗时（quota） | fps |
| fps_attack_damage | int 1–100 | 1 | fps / attack 伤害（health） | fps |

五项都是模拟属性（sim=true）。schema 输出每项的所属规则。

### 导出的 rule 对象

顶层顺序为 format、version、uid、name、grid、rule、nodes。rule 先 type，再按上表顺序列出所选规则的设置，键名去掉规则前缀：

```json
{"type": "none"}
{"type": "capture", "catcher": "red"}
{"type": "fps", "health": 4, "attack_quota": 1, "attack_damage": 1}
```

### 行为树

act 的 action 可以是 Action 栏的八种动作，或规则动作 attack。树可以共用，所以格式不检查场景规则；运行时 attack 不在该角色的可用动作中就失败。

## 规则规格（阶段 1）

### 通用

- **可用动作**：角色的可用动作是 Action 栏中的动作（按 Action 栏顺序），再加上规则动作（fps 为 attack，排在最后）。observation.actions、协议动作校验、编辑器动作按钮和行为树 act 都使用这个列表。
- **出局**：出局角色的 exists 为 false：
  - 已安排的动作作废，不产生完成事件；之后不再进入请求阶段。
  - 不占格，占位判断忽略它；不出现在任何角色的 seen / global 中；自己也不再有视野。
  - 携带的物品按拾取顺序掉落在它出局时所在的格子（D12）：物品重新在场（exists 为 true），position 为该格，它的 carried 清空。掉落的物品可以再被拾取或摧毁，再次拾取照常执行该物品的拾取触发。
  - 世界事件：先 `{"time", "kind": "eliminated", "actor": 出局者, "by": 造成出局的角色, "cause": "capture" 或 "health"}`，再按拾取顺序为每个掉落的物品产生 `{"time", "kind": "drop", "actor": 出局者, "source": 物品}`。Output 同时记录中文说明。
  - 随后立即更新检测，见 P7。
- **同一时刻的顺序**：
  1. 整数时刻先切 camera 帧并检测，再执行 timer（不变）。
  2. 按 Priority 逐个完成到期动作。规则判定属于该动作的结算：移动结算后立即判定碰撞，attack 结算时扣 health。随后照常更新检测。
  3. fps 统一出局，然后更新检测。
  4. 请求阶段（不变）：同一时刻的决策都基于这时的世界。

### 追逃碰撞抓捕（capture）

- 捕方是阵营等于 catcher 的角色，逃方是另一阵营的角色。
- 每次移动类动作（up、down、left、right、jump）结算时，不论成功、被挡住还是越界，都做碰撞判定：
  - 目标格：方向移动为结算前的位置加上方向；jump 为该 jump 的终点。目标格在网格外则不判定。
  - 移动者是捕方：目标格上每个在场的逃方都被抓，按文档顺序依次出局，by 为移动者。
  - 移动者是逃方：目标格上有在场的捕方时，移动者被抓，by 为其中文档顺序最前的捕方。
- 被抓立即出局：同一时刻排在后面的动作结算时，它已经不在场。
- 只在移动结算时判定。例如开局就在同一格（只有双方不互相占位时才可能）不算抓到，直到有一方向对方所在格移动。
- 不增加动作，也不增加观测字段。

### fps

- 每个角色开局的 health 为 health 设置。
- **attack**：
  - 耗时为 attack_quota 个 quota，与其他动作一样按角色 Quota 换算成时间。
  - 可用：决策时视野内（visible_cells）至少有一个在场的敌方角色。否则不可用，reason 为 no_target，cost 仍为 attack_quota。
  - 目标：决策时锁定视野内曼哈顿距离最近的敌人，相同时按文档顺序，即观测中 seen.characters 的顺序。
  - 完成：目标仍在场（包括本时刻已降到 0、尚未出局）时，health 减去 attack_damage，最低为 0，结果成功；目标已出局则失败，reason 为 target_missing，附 target。完成时不检查距离、视野或遮挡。世界 action 事件附 target，与 destroy 相同。
- **出局**：每个时刻全部动作结算完后，按 Priority 让 health 为 0 的在场角色出局，cause 为 health，by 为第一次把它打到 0 的攻击者。在此之前它仍在场：占格、可见，本时刻完成的动作照常结算，包括它自己的 attack。
- **观测**（仅 fps 场景）：self 在 quota 之后加 health；seen.characters 在 facing 之后加 health；global.characters 在 carried 之后加 health。

### 协议 v3

| 位置 | 变化 |
| --- | --- |
| hello | version 为 3；scene 带 rule |
| observation.actions | 按上文的可用动作列出；attack 不可用时 reason 为 no_target |
| observation | fps 场景中 self、seen.characters、global.characters 带 health，位置见上文 |
| world.state.characters | 每项 id、exists、position、facing、carried，fps 场景再加 health |
| world.events | action 事件可以是 attack，附 target；新增 eliminated（actor、by、cause）与 drop（actor、source） |
| request | 出局角色不再出现在 agents 中 |
| ended | reason 增加 eliminated（P8），此时在 reason 之后附 world |
| error | observe 查询出局角色返回 eliminated（P9）；invalid_action 的 not_listed 指不在角色的可用动作中 |

同样的场景和动作序列，服务端消息记录仍逐字节相同。

## 范围与行为

### 做

- 阶段 1：P11 的规则登记表与两个规则模块；Map 的规则属性、所属规则的显示与导出；出局；协议 v3 与自动结束；行为树 act 的 attack；编辑器运行的最少接入；新建 `docs/interaction_rules.md` 写全规则契约。
- 阶段 2：Action 栏的 attack 行；「运行」页签的 health 与出局状态；界面测试。

### 不做

- 自动胜负判定与奖励计算（D5 除外）。
- 其他规则或规则组合：射程、命中率、弹药、血包、复活、友伤、团队胜利等。
- 指定目标的攻击、范围伤害、角色各自不同的 health 或 attack。
- 画布上的血条与伤害动画。
- 观测中标出谁是捕方：由阵营和规则设置推出。
- Python 仿真环境（另立任务）。

### 用户流程（全部阶段完成后）

1. **设置规则**：选中地图根节点，在「交互规则」中选追逃碰撞抓捕或 fps，再设置捕方，或者设置 health、attack 耗时和伤害。
2. **查看角色**：fps 场景里，每个角色的 Action 栏末尾显示 attack，耗时和伤害与 fps 设置同步。
3. **运行**：
   - 追逃中，捕方与逃方碰撞即抓到，逃方从画布消失。
   - fps 中，视野里有敌人时可以 attack，health 降到 0 的角色消失。
   - 出局角色携带的物品掉在它出局的格子上，可以再被拾取。
   - 「运行」页签显示 health，Output 记录攻击、抓捕和出局。
4. **训练**：外部程序收到 v3 观测（health）和世界事件（攻击、出局）。它控制的角色全部出局时收到 ended（eliminated）和终局事件，然后 reset。

## 实现与阶段

### 阶段 1：规则内核、格式与协议 v3

- core：规则登记表与 capture、fps 两个模块（P11）；PropertySpec 的所属规则字段；NodeTypes 的 Map 属性；SceneExport 的 rule 对象与 schema。
- Inspector：通用逻辑按所属规则隐藏分组。
- Simulation：
  - 可用动作合并规则动作。
  - 移动、attack 结算后的规则判定。
  - 出局：移除、作废动作、更新检测、事件与日志。
  - fps 的 health 运行状态与时刻末统一出局。
- SimulationObservation：health 字段，world.state 的 exists / health，eliminated 事件。
- SimulationProtocol：VERSION 3；出局角色不进请求；自动结束（ended eliminated 附 world）；observe 出局错误。SimulationServer、run_sim 和编辑器宿主处理自动结束。
- 行为树：act 的格式校验与编辑器中 act 的动作列表加入 attack。
- 编辑器最少接入：「运行」页签增加 attack 按钮（静态布局）；画布不画出局角色；选中出局角色时不画视野；Output 显示内核日志。
- 文档：
  - 新建 `docs/interaction_rules.md`：通用规则、追逃、fps、出局、自动结束。
  - scene_format：Map 属性、所属规则的显示与导出、rule 对象、外部读取与校验。
  - sim_protocol：v3。
  - behavior_tree：act 的 attack。
  - README、architecture、development、roadmap、docs/README 导航；Python 示例客户端检查 v3。

### 阶段 2：编辑界面

- ActionListEditor：fps 场景在末尾显示只读的 attack 行，耗时和伤害随 Map 的 fps 设置同步。切换规则或修改 fps 设置后，已打开的角色 Inspector 立即刷新。
- SimulationPanel：fps 场景中显示所选或当前输入角色的 health；出局角色显示「已出局」和原因。
- README 补充 Action 栏与「运行」页签的用法。

## 验收标准

### 阶段 1

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1.1 | Map 的五项属性按本计划登记：顺序、默认值、范围、分组、标签、sim、所属规则。Script 与磁盘往返，第二次保存字节稳定；v7 磁盘文件缺少这些属性时补默认值并报 PROPERTY_DEFAULTED；非法值被拒绝并定位到属性；schema 带所属规则 | scene_model、node_codec、project_storage、scene_export |
| AC1.2 | Inspector 只显示所选规则的分组；切换规则后，没选中规则的设置仍在节点文本中，切回时恢复。导出的 rule 对象按三种情形输出，字段顺序固定，不含没选中规则的设置；sim-scene 仍为 6 | scene_export、Inspector 套件 |
| AC1.3 | 无规则场景的运行结果与 behavior-tree 阶段 2 一致，消息只在协议版本号、hello.scene 的 rule 和 world.state 的 exists 上不同 | 现有仿真与行为树套件；Claude Code 用参考模型比对 |
| AC1.4 | 追逃符合本计划：两种发起方向、成功与被挡住的移动、jump、越界、多个逃方同格、同阵营不判定、开局重叠不判定、被抓立即出局并作废后续动作 | 新的规则套件 |
| AC1.5 | fps 符合本计划：attack 的可用条件（视野、遮挡、阵营、出局者）、目标锁定与平局、完成时不判定命中、目标已出局时失败、自定义耗时与伤害、health 不低于 0、同一时刻互相攻击都生效、时刻末按 Priority 出局及其 by、health 为 0 的角色在本时刻的动作照常结算 | 规则套件 |
| AC1.6 | 出局的附带影响符合本计划：不占格、不被看到、检测 exit 与触发、物品按拾取顺序掉落在出局格（exists、position、drop 事件、可再拾取并照常触发）、world.state、不进入请求阶段 | 规则套件、sim_observation |
| AC1.7 | 协议 v3：版本、字段与顺序、attack 动作与 reason、eliminated 事件、ended eliminated 附 world、observe 出局错误；消息记录逐字节确定；文档示例与实现一致；Python 示例客户端检查 v3 并能完成回合 | sim_protocol、sim_runner |
| AC1.8 | 行为树：act 选 attack 时在 fps 场景能攻击，在其他场景失败；追逃场景中巡逻守卫追上逃方即抓到 | 行为树套件 |
| AC1.9 | 编辑器：directInput 角色可以用 attack 按钮；出局角色从画布消失；Output 记录攻击、抓捕与出局；有 formatInput 时其全部出局后自动结束运行；运行结束后模型、历史与磁盘不变 | 仿真界面套件 |
| AC1.10 | interaction_rules.md 写全本计划的规则，外部程序可以据此复现；其他文档同步，链接有效 | 文档审查；Claude Code 用独立参考模型逐字节比对 |
| AC1.11 | 新增或删除的测试同步 verify.sh；`./tools/verify.sh --native` 全部通过 | 汇报附检查数与日志位置 |

### 阶段 2

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC2.1 | fps 场景中每个角色的 Action 栏末尾显示只读的 attack 行（耗时、伤害）；修改 fps 设置或切换规则后立即同步，撤销一步即可恢复；非 fps 场景不显示 | native UI 真实输入 |
| AC2.2 | 「运行」页签：fps 场景显示所选或当前输入角色的 health，并随攻击变化；出局角色显示「已出局」和原因 | UI 套件 |
| AC2.3 | README 写明两种规则的设置与运行表现；新增套件登记 verify.sh；`./tools/verify.sh --native` 全部通过 | 文档审查；汇报附检查数 |

## 交接

- 用户已确认本计划的全部范围。交接前如需调整，PM 直接修改本文件；用户向 Codex 下达阶段 1 执行指令即为交接，交接后本文件冻结。
- 执行者：Codex；验收者：Claude Code。逐阶段验收，上一阶段通过后由用户下达下一阶段的执行指令。格式、协议字段、规则细节或用户可见行为需要变化时，写明问题交回 PM。
- 验证要求：每个阶段运行 `./tools/verify.sh --native`，新增或删除测试同步 verify.sh，`git diff --check`；执行汇报逐项对应 AC 编号。
- 风险：
  - 规则是对外契约：结算顺序、目标锁定、出局时机和自动结束的每个细节都要写进 interaction_rules.md，并与实现一致。验收时用独立参考模型逐字节比对。
  - 出局牵动内核多处：调度、占位、视野、检测、观测、请求和编辑器画布，漏掉一处就会留下「幽灵角色」。
  - fps 的时刻末统一出局与逐个结算交织，顺序最容易出错。
  - 协议升为 v3 影响全部消息记录与文档示例，需要整体重新生成并核对。
  - 没有 formatInput 角色时命令行运行器会空转，自动结束必须覆盖所有出局路径：被抓、被击倒、同一时刻多人出局。
